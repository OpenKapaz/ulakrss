import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ulakrss/features/chat/data/chat_repository.dart';
import 'package:ulakrss/features/chat/models/chat_models.dart';
import 'package:ulakrss/features/chat/providers/chat_provider.dart';

import 'helpers/fakes.dart';

void main() {
  group('ChatRepository', () {
    test('streams sources, delta chunks, and done events over SSE', () async {
      final dio = Dio();
      final payload =
          'event: sources\n'
          'data: ${jsonEncode(<String, dynamic>{
            'sources': <Map<String, dynamic>>[
              <String, dynamic>{
                'entry_id': 'e1',
                'title': 'Cited Entry',
                'url': 'https://example.com/1',
                'tags': <String>['linux'],
              },
            ],
            'effective_timeframe_days': 14,
            'retrieval_mode': 'fts',
          })}\n\n'
          'event: delta\n'
          'data: ${jsonEncode(<String, String>{'content': 'Hello '})}\n\n'
          'event: delta\n'
          'data: ${jsonEncode(<String, String>{'content': 'world'})}\n\n'
          'event: done\n'
          'data: ${jsonEncode(<String, String>{'model_used': 'gpt-4o-mini'})}\n\n';

      dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        expect(options.method, 'POST');
        expect(options.path, '/api/v1/chat/stream');
        final body = options.data as Map<String, dynamic>;
        expect(body['timeframe_days'], 7);
        expect(body['tags'], <String>['linux']);
        return ResponseBody(
          Stream<Uint8List>.value(Uint8List.fromList(utf8.encode(payload))),
          200,
          headers: <String, List<String>>{
            Headers.contentTypeHeader: <String>['text/event-stream'],
          },
        );
      });

      final repo = ChatRepository(dio);
      final updates = await repo
          .streamChat(
            message: 'What happened?',
            history: const <ChatBubbleMessage>[],
            tags: const <String>['linux'],
            timeframeDays: 7,
          )
          .toList();

      expect(updates, hasLength(4));
      expect((updates[0] as ChatSourcesUpdate).sources.single.entryId, 'e1');
      expect((updates[1] as ChatDeltaUpdate).content, 'Hello ');
      expect((updates[2] as ChatDeltaUpdate).content, 'world');
      expect((updates[3] as ChatDoneUpdate).modelUsed, 'gpt-4o-mini');
    });

    test('archives and fetches read-only chat transcripts', () async {
      final dio = Dio();
      dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        if (options.method == 'POST' &&
            options.path == '/api/v1/chat/archives') {
          return jsonResponse(<String, dynamic>{
            'id': 'arch-1',
            'title': 'Kernel Q&A',
            'message_count': 2,
            'timeframe_days': 14,
            'scoped_tags': <String>['linux'],
            'created_at': '2026-12-20T10:00:00Z',
            'messages': <Map<String, dynamic>>[
              <String, dynamic>{
                'role': 'user',
                'content': 'Any kernel news?',
                'sources': <dynamic>[],
              },
              <String, dynamic>{
                'role': 'assistant',
                'content': 'Kernel 7.4 shipped.',
                'sources': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'entry_id': 'e1',
                    'title': 'Kernel 7.4',
                  },
                ],
                'model_used': 'gpt-4o-mini',
              },
            ],
          }, statusCode: 201);
        }
        return jsonResponse(<String, String>{'detail': 'Not found'}, statusCode: 404);
      });

      final repo = ChatRepository(dio);
      final archived = await repo.archiveChat(
        title: 'Kernel Q&A',
        messages: const <ChatBubbleMessage>[
          ChatBubbleMessage(role: 'user', content: 'Any kernel news?'),
          ChatBubbleMessage(role: 'assistant', content: 'Kernel 7.4 shipped.'),
        ],
        timeframeDays: 14,
        scopedTags: const <String>['linux'],
      );
      expect(archived.id, 'arch-1');
      expect(archived.messages, hasLength(2));
      expect(archived.messages.last.sources.single.entryId, 'e1');
    });

    test('filters error and unpaired user history turns and sends ai_config_id', () async {
      final dio = Dio();
      Map<String, dynamic>? capturedBody;
      dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        capturedBody = options.data as Map<String, dynamic>;
        return ResponseBody(
          Stream<Uint8List>.value(
            Uint8List.fromList(utf8.encode('event: done\ndata: {"model_used":"llama"}\n\n')),
          ),
          200,
          headers: <String, List<String>>{
            Headers.contentTypeHeader: <String>['text/event-stream'],
          },
        );
      });

      final repo = ChatRepository(dio);
      await repo
          .streamChat(
            message: 'Current question',
            history: const <ChatBubbleMessage>[
              ChatBubbleMessage(role: 'user', content: 'Failed first prompt'),
              ChatBubbleMessage(
                role: 'assistant',
                content: '403 error',
                isError: true,
              ),
              ChatBubbleMessage(role: 'user', content: 'Good prompt'),
              ChatBubbleMessage(role: 'assistant', content: 'Good answer'),
            ],
            aiConfigId: 'cfg-llama-1',
          )
          .toList();

      expect(capturedBody?['ai_config_id'], 'cfg-llama-1');
      final sentHistory = capturedBody?['history'] as List<dynamic>;
      expect(sentHistory, hasLength(2));
      expect((sentHistory[0] as Map<String, dynamic>)['content'], 'Good prompt');
      expect((sentHistory[1] as Map<String, dynamic>)['content'], 'Good answer');
    });
  });

  test('ChatController stops spinning and shows inline error bubble on unexpected stream errors', () async {
    final dio = Dio();
    dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
      return ResponseBody(
        Stream<Uint8List>.error(StateError('Simulated unexpected stream crash')),
        200,
        headers: <String, List<String>>{
          Headers.contentTypeHeader: <String>['text/event-stream'],
        },
      );
    });

    final container = ProviderContainer(
      overrides: [
        chatRepositoryProvider.overrideWithValue(ChatRepository(dio)),
      ],
    );
    addTearDown(container.dispose);

    await container
        .read(chatControllerProvider.notifier)
        .sendMessage('Test prompt');

    final state = container.read(chatControllerProvider);
    expect(state.isStreaming, isFalse);
    expect(state.messages, hasLength(2));
    expect(state.messages.last.isError, isTrue);
    expect(state.messages.last.isStreaming, isFalse);
    expect(state.messages.last.content, contains('Simulated unexpected stream crash'));
  });
}
