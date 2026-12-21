import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:ulakrss/core/network/sse_client.dart';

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
  });
}
