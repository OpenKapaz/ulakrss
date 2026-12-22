import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ulakrss/core/network/api_client.dart';
import 'package:ulakrss/core/network/sse_client.dart';

import 'helpers/fakes.dart';

void main() {
  group('parseSseByteStream', () {
    test('parses chunked frames, CRLF, comments, and multi-line data', () async {
      final controller = StreamController<List<int>>();
      final futureEvents = parseSseByteStream(controller.stream).toList();

      controller
        ..add(utf8.encode(': keepalive comment\r\n'))
        ..add(utf8.encode('event: stat'))
        ..add(utf8.encode('us\r\ndata: {"status":"pending"}\r\n\r\n'))
        ..add(utf8.encode('event: snapshot\n'))
        ..add(utf8.encode('data: {"id":"1",\n'))
        ..add(utf8.encode('data: "status":"completed"}\n\n'));
      await controller.close();

      final events = await futureEvents;
      expect(events, hasLength(2));
      expect(events[0].event, 'status');
      expect(events[0].tryDecodeJsonMap()?['status'], 'pending');
      expect(events[1].event, 'snapshot');
      expect(events[1].data, '{"id":"1",\n"status":"completed"}');
      expect(events[1].tryDecodeJsonMap()?['status'], 'completed');
    });

    test('flushes trailing event without closing blank line', () async {
      final stream = Stream<List<int>>.value(
        utf8.encode('event: done\ndata: {"ok":true}\n'),
      );
      final events = await parseSseByteStream(stream).toList();
      expect(events, hasLength(1));
      expect(events.single.event, 'done');
      expect(events.single.tryDecodeJsonMap()?['ok'], isTrue);
    });

    test('tolerates malformed UTF-8 bytes without throwing', () async {
      final stream = Stream<List<int>>.value(<int>[
        ...utf8.encode('event: delta\ndata: {"content":"hi '),
        0xFF,
        0xFE,
        ...utf8.encode('"}\n\n'),
      ]);
      final events = await parseSseByteStream(stream).toList();
      expect(events, hasLength(1));
      expect(events.single.event, 'delta');
      expect(events.single.tryDecodeJsonMap()?['content'], contains('hi'));
    });
  });

  group('SseClient', () {
    test('sends Accept-Encoding identity and extracts streamed 403 JSON detail', () async {
      final dio = Dio();
      Map<String, dynamic>? capturedHeaders;
      dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        capturedHeaders = options.headers;
        return ResponseBody(
          Stream<Uint8List>.value(
            Uint8List.fromList(
              utf8.encode(
                jsonEncode(<String, String>{
                  'detail': "Token is missing required scope: 'ai:write'.",
                }),
              ),
            ),
          ),
          403,
          headers: <String, List<String>>{
            Headers.contentTypeHeader: <String>['application/json'],
          },
        );
      });

      final client = SseClient(dio);
      await expectLater(
        () => client.postStream('/api/v1/chat/stream', data: <String, dynamic>{}).toList(),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 403)
              .having(
                (e) => e.message,
                'message',
                "Token is missing required scope: 'ai:write'.",
              ),
        ),
      );
      expect(capturedHeaders?['Accept'], 'text/event-stream');
      expect(capturedHeaders?['Accept-Encoding'], 'identity');
      expect(capturedHeaders?['Content-Type'], 'application/json');
    });
  });
}
