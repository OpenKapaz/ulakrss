import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ulakrss/features/dashboards/data/dashboards_repository.dart';
import 'package:ulakrss/features/dashboards/models/dashboard_models.dart';
import 'package:ulakrss/features/dashboards/providers/dashboards_provider.dart';

import 'helpers/fakes.dart';

void main() {
  Map<String, dynamic> fakeDashboardJson({
    required String id,
    required String title,
    int position = 0,
    bool isDefault = false,
  }) => <String, dynamic>{
    'id': id,
    'title': title,
    'prompt': 'Summarize updates.',
    'feed_ids': null,
    'categories': <String>['Tech'],
    'tags': <String>['ai'],
    'source_dashboard_ids': null,
    'position': position,
    'is_default_landing': isDefault,
    'timeframe_days': 7,
    'auto_schedule_enabled': false,
    'schedule_cron': null,
    'max_archived_snapshots': null,
    'created_at': '2026-12-01T10:00:00Z',
    'updated_at': '2026-12-01T10:00:00Z',
  };

  Map<String, dynamic> fakeSnapshotJson({
    required String id,
    required String dashboardId,
    String status = 'completed',
  }) => <String, dynamic>{
    'id': id,
    'dashboard_id': dashboardId,
    'period_start': '2026-12-13T00:00:00Z',
    'period_end': '2026-12-20T00:00:00Z',
    'trigger_type': 'on_demand',
    'status': status,
    'content_json': <String, dynamic>{
      'headline': 'Weekly Tech Recap',
      'key_takeaways': <String>['Takeaway 1'],
      'sections': <Map<String, dynamic>>[
        <String, dynamic>{
          'heading': 'AI',
          'summary': 'New release highlights.',
          'citation_entry_ids': <String>['entry-1'],
        },
      ],
      'citations': <Map<String, dynamic>>[
        <String, dynamic>{
          'entry_id': 'entry-1',
          'title': 'Cited Article',
          'url': 'https://example.com/1',
        },
      ],
    },
    'source_entry_ids': <String>['entry-1'],
    'model_used': 'gpt-4o-mini',
    'token_usage': <String, int>{'total_tokens': 250},
    'created_at': '2026-12-20T10:00:00Z',
  };

  group('DashboardsRepository', () {
    test('lists, reorders, and refreshes dashboards', () async {
      final dio = Dio();
      dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        if (options.method == 'GET' && options.path == '/api/v1/dashboards') {
          return jsonResponse(<Map<String, dynamic>>[
            fakeDashboardJson(id: 'd1', title: 'Daily', isDefault: true),
            fakeDashboardJson(id: 'd2', title: 'Meta', position: 1),
          ]);
        }
        if (options.method == 'PUT' &&
            options.path == '/api/v1/dashboards/reorder') {
          final body = options.data as Map<String, dynamic>;
          expect(body['dashboard_ids'], <String>['d2', 'd1']);
          return jsonResponse(<Map<String, dynamic>>[
            fakeDashboardJson(id: 'd2', title: 'Meta', position: 0),
            fakeDashboardJson(
              id: 'd1',
              title: 'Daily',
              position: 1,
              isDefault: true,
            ),
          ]);
        }
        if (options.method == 'POST' &&
            options.path == '/api/v1/dashboards/d1/refresh') {
          return jsonResponse(<String, dynamic>{
            'snapshot_id': 'snap-9',
            'status': 'pending',
            'stream_url': '/api/v1/snapshots/snap-9/stream',
          }, statusCode: 202);
        }
        return jsonResponse(<String, String>{'detail': 'Not found'}, statusCode: 404);
      });

      final repo = DashboardsRepository(dio);
      final list = await repo.listDashboards();
      expect(list, hasLength(2));
      expect(list.first.isDefaultLanding, isTrue);

      final reordered = await repo.reorderDashboards(<String>['d2', 'd1']);
      expect(reordered.map((d) => d.id).toList(), <String>['d2', 'd1']);

      final refreshed = await repo.refreshDashboard('d1');
      expect(refreshed.snapshotId, 'snap-9');
      expect(refreshed.status, 'pending');
    });

    test('parses SSE snapshot progress stream events', () async {
      final dio = Dio();
      final payload =
          'event: status\n'
          'data: ${jsonEncode(<String, String>{'snapshot_id': 's1', 'status': 'generating'})}\n\n'
          'event: snapshot\n'
          'data: ${jsonEncode(fakeSnapshotJson(id: 's1', dashboardId: 'd1'))}\n\n';

      dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        expect(options.path, '/api/v1/snapshots/s1/stream');
        return ResponseBody(
          Stream<Uint8List>.value(Uint8List.fromList(utf8.encode(payload))),
          200,
          headers: <String, List<String>>{
            Headers.contentTypeHeader: <String>['text/event-stream'],
          },
        );
      });

      final repo = DashboardsRepository(dio);
      final updates = await repo.streamSnapshot('s1').toList();

      expect(updates, hasLength(2));
      expect(updates[0], isA<SnapshotStatusUpdate>());
      expect((updates[0] as SnapshotStatusUpdate).status, 'generating');
      expect(updates[1], isA<SnapshotCompletedUpdate>());
      final snap = (updates[1] as SnapshotCompletedUpdate).snapshot;
      expect(snap.digest?.headline, 'Weekly Tech Recap');
      expect(snap.digest?.citations.single.entryId, 'entry-1');
    });
  });

  group('DashboardsState.selectedSnapshotFor', () {
    test('prefers latest completed snapshot over newer failed snapshot', () {
      final failed = DashboardSnapshotItem.fromJson(
        fakeSnapshotJson(id: 'snap-failed', dashboardId: 'd1', status: 'failed'),
      );
      final completed = DashboardSnapshotItem.fromJson(
        fakeSnapshotJson(id: 'snap-ok', dashboardId: 'd1'),
      );

      final state = DashboardsState(
        snapshotsByDashboard: <String, List<DashboardSnapshotItem>>{
          'd1': <DashboardSnapshotItem>[failed, completed],
        },
      );

      expect(state.selectedSnapshotFor('d1')?.id, 'snap-ok');

      final onlyFailed = DashboardsState(
        snapshotsByDashboard: <String, List<DashboardSnapshotItem>>{
          'd1': <DashboardSnapshotItem>[failed],
        },
      );
      expect(onlyFailed.selectedSnapshotFor('d1')?.id, 'snap-failed');
    });
  });

  group('DashboardsRepository.fetchActiveDashboardJobs', () {
    test('uses status_filter=active and skips terminal queue items', () async {
      final dio = Dio();
      dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        expect(options.path, '/api/v1/queue');
        expect(options.queryParameters['status_filter'], 'active');
        return jsonResponse(<String, dynamic>{
          'items': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'snap-done',
              'kind': 'dashboard_digest',
              'target_id': 'd1',
              'status': 'completed',
            },
            <String, dynamic>{
              'id': 'snap-failed',
              'kind': 'dashboard_digest',
              'target_id': 'd2',
              'status': 'failed',
            },
            <String, dynamic>{
              'id': 'snap-live',
              'kind': 'dashboard_digest',
              'target_id': 'd3',
              'status': 'generating',
            },
          ],
        });
      });

      final repo = DashboardsRepository(dio);
      final jobs = await repo.fetchActiveDashboardJobs();
      expect(jobs.keys, <String>['d3']);
      expect(jobs['d3']?.snapshotId, 'snap-live');
      expect(jobs['d3']?.status, 'generating');
    });
  });
}
