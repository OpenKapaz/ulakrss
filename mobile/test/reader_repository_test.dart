import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ulakrss/features/reader/data/reader_repository.dart';

import 'helpers/fakes.dart';

void main() {
  Map<String, dynamic> fakeEntryJson({required String id}) => <String, dynamic>{
    'id': id,
    'feed_id': 'feed-1',
    'feed_title': 'Tech Feed',
    'guid': 'guid-$id',
    'title': 'Entry $id',
    'url': 'https://example.com/$id',
    'author': 'Ada',
    'content_html': '<p>Hello <strong>world</strong></p>',
    'content_text': 'Hello world',
    'tags': <String>['ai', 'flutter'],
    'published_at': '2026-12-20T09:00:00Z',
    'created_at': '2026-12-20T09:00:00Z',
    'is_read': false,
    'is_starred': false,
  };

  group('ReaderRepository', () {
    test('serializes multi-tag filters using ListFormat.multi', () async {
      final dio = Dio();
      Uri? capturedUri;

      dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        capturedUri = options.uri;
        return jsonResponse(<String, dynamic>{
          'items': <Map<String, dynamic>>[fakeEntryJson(id: 'e1')],
          'next_cursor': 'cursor-2',
          'has_more': true,
        });
      });

      final repo = ReaderRepository(dio);
      final page = await repo.listEntries(
        nicheId: 'niche-1',
        tags: <String>['ai', 'flutter'],
        unreadOnly: true,
        query: 'dart',
      );

      expect(page.items, hasLength(1));
      expect(page.nextCursor, 'cursor-2');
      expect(page.hasMore, isTrue);
      expect(capturedUri?.queryParametersAll['tags'], <String>['ai', 'flutter']);
      expect(capturedUri?.queryParameters['niche_id'], 'niche-1');
      expect(capturedUri?.queryParameters['unread_only'], 'true');
      expect(capturedUri?.queryParameters['q'], 'dart');
    });

    test('returns null on 404 archive status and downloads PDF bytes', () async {
      final dio = Dio();
      dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        if (options.path == '/api/v1/entries/e-none/archive') {
          return jsonResponse(<String, String>{'detail': 'Not found'}, statusCode: 404);
        }
        if (options.path == '/api/v1/entries/e-pdf/archive/download') {
          return ResponseBody.fromBytes(
            Uint8List.fromList('%PDF-1.4\n%test\n'.codeUnits),
            200,
            headers: <String, List<String>>{
              Headers.contentTypeHeader: <String>['application/pdf'],
            },
          );
        }
        return jsonResponse(<String, String>{'detail': 'Not found'}, statusCode: 404);
      });

      final repo = ReaderRepository(dio);
      expect(await repo.getArchiveStatus('e-none'), isNull);

      final tempDir = await Directory.systemTemp.createTemp('ulakrss_pdf_test');
      addTearDown(() => tempDir.delete(recursive: true));
      final pdfFile = await repo.downloadArchivePdf('e-pdf', targetDir: tempDir);
      expect(await pdfFile.exists(), isTrue);
      expect(await pdfFile.readAsString(), startsWith('%PDF-1.4'));
    });

    test('updates entry state and triggers bulk mark read', () async {
      final dio = Dio();
      Map<String, dynamic>? patchBody;
      Map<String, dynamic>? bulkBody;

      dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        if (options.method == 'PATCH' &&
            options.path == '/api/v1/entries/e1/state') {
          patchBody = options.data as Map<String, dynamic>;
          return jsonResponse(<String, dynamic>{
            'entry_id': 'e1',
            'is_read': true,
            'is_starred': true,
            'updated_at': '2026-12-20T10:00:00Z',
          });
        }
        if (options.method == 'POST' &&
            options.path == '/api/v1/entries/mark-read') {
          bulkBody = options.data as Map<String, dynamic>;
          return jsonResponse(<String, int>{'updated_count': 5});
        }
        return jsonResponse(<String, String>{'detail': 'Not found'}, statusCode: 404);
      });

      final repo = ReaderRepository(dio);
      await repo.updateEntryState('e1', isRead: true, isStarred: true);
      expect(patchBody, <String, dynamic>{'is_read': true, 'is_starred': true});

      final count = await repo.bulkMarkRead(nicheId: 'n1');
      expect(count, 5);
      expect(bulkBody, <String, dynamic>{'niche_id': 'n1'});
    });
  });
}
