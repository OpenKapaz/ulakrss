import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'package:ulakrss/core/network/api_client.dart';

/// A single parsed Server-Sent Events (SSE) frame.
class SseEvent {
  const SseEvent({
    required this.event,
    required this.data,
  });

  final String event;
  final String data;

  /// Attempts to decode [data] as a JSON object; returns `null` if invalid.
  Map<String, dynamic>? tryDecodeJsonMap() {
    try {
      final decoded = jsonDecode(data);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      return null;
    } on FormatException {
      return null;
    }
  }
}

/// Parses a chunked UTF-8 byte stream into RFC-compliant [SseEvent] items.
///
/// Handles `\r\n` and `\n` line terminators, partial lines split across chunks,
/// comment lines (`:`), and multi-line `data:` concatenation.
Stream<SseEvent> parseSseByteStream(Stream<List<int>> byteStream) async* {
  final lineBuffer = StringBuffer();
  String? currentEvent;
  final dataLines = <String>[];

  SseEvent? flushEvent() {
    if (dataLines.isEmpty && currentEvent == null) {
      return null;
    }
    final event = SseEvent(
      event: (currentEvent == null || currentEvent!.isEmpty)
          ? 'message'
          : currentEvent!,
      data: dataLines.join('\n'),
    );
    currentEvent = null;
    dataLines.clear();
    return event;
  }

  SseEvent? handleLine(String line) {
    if (line.isEmpty) {
      return flushEvent();
    }
    if (line.startsWith(':')) {
      return null;
    }
    final colonIndex = line.indexOf(':');
    String field;
    String value;
    if (colonIndex == -1) {
      field = line;
      value = '';
    } else {
      field = line.substring(0, colonIndex);
      value = line.substring(colonIndex + 1);
      if (value.startsWith(' ')) {
        value = value.substring(1);
      }
    }
    switch (field) {
      case 'event':
        currentEvent = value;
      case 'data':
        dataLines.add(value);
      default:
        // Ignore id/retry/unknown fields for now.
        break;
    }
    return null;
  }

  var pendingCarriageReturn = false;

  await for (final chunk in const Utf8Decoder(
    allowMalformed: true,
  ).bind(byteStream)) {
    for (var i = 0; i < chunk.length; i++) {
      final char = chunk[i];
      if (pendingCarriageReturn) {
        pendingCarriageReturn = false;
        if (char == '\n') {
          continue;
        }
      }

      if (char == '\r') {
        pendingCarriageReturn = true;
        final event = handleLine(lineBuffer.toString());
        lineBuffer.clear();
        if (event != null) {
          yield event;
        }
      } else if (char == '\n') {
        final event = handleLine(lineBuffer.toString());
        lineBuffer.clear();
        if (event != null) {
          yield event;
        }
      } else {
        lineBuffer.write(char);
      }
    }
  }

  // Flush trailing buffered line/event when the server closes cleanly without
  // a final blank line.
  final trailingLine = lineBuffer.toString();
  if (trailingLine.isNotEmpty) {
    final event = handleLine(trailingLine);
    if (event != null) {
      yield event;
    }
  }
  final finalEvent = flushEvent();
  if (finalEvent != null) {
    yield finalEvent;
  }
}

/// Reusable SSE streaming client backed by the authenticated [Dio] instance.
class SseClient {
  SseClient(this._dio);

  final Dio _dio;

  /// Opens a `GET` SSE stream at [path] and yields decoded [SseEvent] frames.
  Stream<SseEvent> getStream(
    String path, {
    Map<String, dynamic>? queryParameters,
    CancelToken? cancelToken,
  }) async* {
    try {
      final response = await _dio.get<dynamic>(
        path,
        queryParameters: queryParameters,
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          receiveTimeout: const Duration(minutes: 5),
          headers: const <String, String>{
            'Accept': 'text/event-stream',
            'Cache-Control': 'no-cache',
            'Accept-Encoding': 'identity',
          },
        ),
      );

      final body = response.data;
      if (body is! ResponseBody) {
        return;
      }

      final byteStream = body.stream.map<List<int>>((Uint8List chunk) => chunk);
      yield* parseSseByteStream(byteStream);
    } on DioException catch (err) {
      if (CancelToken.isCancel(err)) return;
      throw await ApiException.fromDioExceptionAsync(err);
    }
  }

  /// Opens a `POST` SSE stream (for Agent Chat).
  Stream<SseEvent> postStream(
    String path, {
    Object? data,
    CancelToken? cancelToken,
  }) async* {
    try {
      final response = await _dio.post<dynamic>(
        path,
        data: data,
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          receiveTimeout: const Duration(minutes: 5),
          headers: const <String, String>{
            'Accept': 'text/event-stream',
            'Content-Type': 'application/json',
            'Cache-Control': 'no-cache',
            'Accept-Encoding': 'identity',
          },
        ),
      );

      final body = response.data;
      if (body is! ResponseBody) {
        return;
      }

      final byteStream = body.stream.map<List<int>>((Uint8List chunk) => chunk);
      yield* parseSseByteStream(byteStream);
    } on DioException catch (err) {
      if (CancelToken.isCancel(err)) return;
      throw await ApiException.fromDioExceptionAsync(err);
    }
  }
}
