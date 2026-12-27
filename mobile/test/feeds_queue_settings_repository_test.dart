import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ulakrss/features/feeds/data/feeds_repository.dart';
import 'package:ulakrss/features/queue/data/queue_repository.dart';
import 'package:ulakrss/features/settings/data/settings_repository.dart';

import 'helpers/fakes.dart';

void main() {
  group('FeedsRepository', () {
    test('discovers feeds, imports OPML, and exports OPML file', () async {
      final dio = Dio();
      dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        if (options.path == '/api/v1/subscriptions/discover') {
          return jsonResponse(<Map<String, dynamic>>[
            <String, dynamic>{
              'url': 'https://example.com/feed.xml',
              'title': 'Example Feed',
              'content_type': 'application/rss+xml',
            },
          ]);
        }
        if (options.path == '/api/v1/subscriptions/import/opml') {
          return jsonResponse(<String, dynamic>{
            'imported': 3,
            'skipped_existing': 1,
            'rejected_ssrf': 0,
            'errors': <String>[],
          });
        }
        if (options.path == '/api/v1/subscriptions/export/opml') {
          return ResponseBody.fromString(
            '<opml version="2.0"><body/></opml>',
            200,
            headers: <String, List<String>>{
              Headers.contentTypeHeader: <String>['application/xml'],
            },
          );
        }
        return jsonResponse(<String, String>{'detail': 'Not found'}, statusCode: 404);
      });

      final repo = FeedsRepository(dio);
      final found = await repo.discoverFeeds('https://example.com');
      expect(found.single.url, 'https://example.com/feed.xml');

      final imported = await repo.importOpml('<opml version="2.0"><body/></opml>');
      expect(imported.imported, 3);
      expect(imported.skippedExisting, 1);

      final tmp = await Directory.systemTemp.createTemp('ulakrss_opml_test');
      addTearDown(() => tmp.delete(recursive: true));
      final file = await repo.exportOpmlFile(targetDir: tmp);
      expect(await file.exists(), isTrue);
      expect(await file.readAsString(), contains('<opml'));
    });
  });

  group('QueueRepository', () {
    test('lists queue using status_filter and cancels active item', () async {
      final dio = Dio();
      dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        if (options.method == 'GET' && options.path == '/api/v1/queue') {
          expect(options.queryParameters['status_filter'], 'active');
          return jsonResponse(<String, dynamic>{
            'active_count': 1,
            'items': <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'q1',
                'kind': 'dashboard_digest',
                'title': 'Daily Tech',
                'status': 'generating',
                'target_id': 'd1',
                'created_at': '2026-12-20T10:00:00Z',
                'cancellable': true,
              },
            ],
          });
        }
        if (options.method == 'POST' &&
            options.path == '/api/v1/queue/dashboard_digest/q1/cancel') {
          return jsonResponse(<String, dynamic>{
            'id': 'q1',
            'kind': 'dashboard_digest',
            'title': 'Daily Tech',
            'status': 'cancelled',
            'target_id': 'd1',
            'created_at': '2026-12-20T10:00:00Z',
            'cancellable': false,
          });
        }
        return jsonResponse(<String, String>{'detail': 'Not found'}, statusCode: 404);
      });

      final repo = QueueRepository(dio);
      final data = await repo.listQueue(statusFilter: 'active');
      expect(data.activeCount, 1);
      expect(data.items.single.cancellable, isTrue);

      final cancelled = await repo.cancelItem('dashboard_digest', 'q1');
      expect(cancelled.status, 'cancelled');
    });
  });

  group('SettingsRepository', () {
    test('creates and tests AI config and creates PAT', () async {
      final dio = Dio();
      dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        if (options.method == 'POST' && options.path == '/api/v1/ai-configs') {
          return jsonResponse(<String, dynamic>{
            'id': 'ai-1',
            'provider': 'openai',
            'model_name': 'gpt-4o-mini',
            'has_api_key': true,
            'created_at': '2026-12-20T10:00:00Z',
            'updated_at': '2026-12-20T10:00:00Z',
          }, statusCode: 201);
        }
        if (options.method == 'POST' &&
            options.path == '/api/v1/ai-configs/ai-1/test') {
          return jsonResponse(<String, dynamic>{
            'ok': true,
            'model': 'openai/gpt-4o-mini',
            'latency_ms': 240,
          });
        }
        if (options.method == 'POST' && options.path == '/api/v1/auth/tokens') {
          return jsonResponse(<String, dynamic>{
            'id': 'tok-1',
            'name': 'Mobile',
            'scopes': <String>['feeds:read'],
            'created_at': '2026-12-20T10:00:00Z',
            'token': 'ulak_created_once',
          }, statusCode: 201);
        }
        return jsonResponse(<String, String>{'detail': 'Not found'}, statusCode: 404);
      });

      final repo = SettingsRepository(dio);
      final cfg = await repo.createAiConfig(
        provider: 'openai',
        modelName: 'gpt-4o-mini',
        apiKey: 'sk-test',
      );
      expect(cfg.hasApiKey, isTrue);

      final testRes = await repo.testAiConfig('ai-1');
      expect(testRes.ok, isTrue);
      expect(testRes.latencyMs, 240);

      final tok = await repo.createToken(
        name: 'Mobile',
        scopes: const <String>['feeds:read'],
      );
      expect(tok.token, 'ulak_created_once');
    });

    test('updates AI config label and rotates or clears API key', () async {
      final recorded = <Map<String, dynamic>>[];
      final dio = Dio();
      dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        if (options.method == 'PATCH' &&
            options.path == '/api/v1/ai-configs/ai-1') {
          final body = Map<String, dynamic>.from(
            options.data as Map<String, dynamic>,
          );
          recorded.add(body);
          return jsonResponse(<String, dynamic>{
            'id': 'ai-1',
            'name': body['name'] ?? 'Renamed',
            'provider': body['provider'],
            'model_name': body['model_name'],
            'has_api_key': body['api_key'] != null,
            'is_default': false,
            'created_at': '2026-12-20T10:00:00Z',
            'updated_at': '2026-12-20T10:05:00Z',
          });
        }
        return jsonResponse(
          <String, String>{'detail': 'Not found'},
          statusCode: 404,
        );
      });

      final repo = SettingsRepository(dio);

      final renamed = await repo.updateAiConfig(
        'ai-1',
        name: 'Renamed Label',
        provider: 'openai',
        modelName: 'gpt-4o-mini',
      );
      expect(renamed.displayLabel, 'Renamed Label');
      expect(recorded[0]['name'], 'Renamed Label');
      expect(recorded[0].containsKey('api_key'), isFalse);

      await repo.updateAiConfig(
        'ai-1',
        name: 'Renamed Label',
        provider: 'openai',
        modelName: 'gpt-4o-mini',
        apiKey: '  sk-rotated  ',
      );
      expect(recorded[1]['api_key'], 'sk-rotated');

      final cleared = await repo.updateAiConfig(
        'ai-1',
        name: 'Renamed Label',
        provider: 'openai',
        modelName: 'gpt-4o-mini',
        clearApiKey: true,
      );
      expect(cleared.hasApiKey, isFalse);
      expect(recorded[2].containsKey('api_key'), isTrue);
      expect(recorded[2]['api_key'], isNull);
    });
  });
}
