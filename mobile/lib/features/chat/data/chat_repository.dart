import 'package:dio/dio.dart';

import 'package:ulakrss/core/config/app_constants.dart';
import 'package:ulakrss/core/network/api_client.dart';
import 'package:ulakrss/core/network/sse_client.dart';
import 'package:ulakrss/features/chat/models/chat_models.dart';

/// Data layer for Agent Chat SSE streaming and read-only archived chats.
class ChatRepository {
  ChatRepository(this._apiDio) : _sseClient = SseClient(_apiDio);

  final Dio _apiDio;
  final SseClient _sseClient;

  Stream<ChatStreamUpdate> streamChat({
    required String message,
    required List<ChatBubbleMessage> history,
    List<String> feedIds = const <String>[],
    List<String> tags = const <String>[],
    int timeframeDays = 14,
    String? aiConfigId,
    CancelToken? cancelToken,
  }) async* {
    final sanitizedHistory = <ChatBubbleMessage>[];
    for (final msg in history) {
      if (msg.isError || msg.content.trim().isEmpty) continue;
      if (sanitizedHistory.isNotEmpty && sanitizedHistory.last.role == msg.role) {
        if (msg.isUser) {
          // Avoid consecutive user turns that strict llama.cpp/OpenAI templates reject.
          sanitizedHistory.removeLast();
        } else {
          continue;
        }
      }
      sanitizedHistory.add(msg);
    }
    if (sanitizedHistory.isNotEmpty && sanitizedHistory.last.isUser) {
      sanitizedHistory.removeLast();
    }
    final trimmedHistory = sanitizedHistory.length > 20
        ? sanitizedHistory.sublist(sanitizedHistory.length - 20)
        : sanitizedHistory;

    final payload = <String, dynamic>{
      'message': message.trim(),
      'history': trimmedHistory
          .map(
            (m) => <String, dynamic>{
              'role': m.role,
              'content': m.content.length > 8000
                  ? m.content.substring(0, 8000)
                  : m.content,
            },
          )
          .toList(growable: false),
      if (feedIds.isNotEmpty) 'feed_ids': feedIds,
      if (tags.isNotEmpty) 'tags': tags,
      'timeframe_days': timeframeDays,
      if (aiConfigId != null && aiConfigId.isNotEmpty)
        'ai_config_id': aiConfigId,
    };

    try {
      final stream = _sseClient.postStream(
        AppConstants.chatStreamPath,
        data: payload,
        cancelToken: cancelToken,
      );

      await for (final event in stream) {
        final data = event.tryDecodeJsonMap();
        if (data == null) continue;

        switch (event.event) {
          case 'sources':
            final rawSources =
                data['sources'] as List<dynamic>? ?? const <dynamic>[];
            yield ChatSourcesUpdate(
              sources: rawSources
                  .whereType<Map<String, dynamic>>()
                  .map(ChatSource.fromJson)
                  .toList(growable: false),
              effectiveTimeframeDays:
                  (data['effective_timeframe_days'] as num?)?.toInt(),
              retrievalMode: data['retrieval_mode'] as String?,
            );
          case 'delta':
            final content = data['content'] as String?;
            if (content != null && content.isNotEmpty) {
              yield ChatDeltaUpdate(content);
            }
          case 'done':
            yield ChatDoneUpdate(modelUsed: data['model_used'] as String?);
          case 'error':
            yield ChatErrorUpdate(
              (data['detail'] as String?) ?? 'Chat generation failed.',
            );
        }
      }
    } on ApiException {
      rethrow;
    } on DioException catch (err) {
      if (CancelToken.isCancel(err)) return;
      throw await ApiException.fromDioExceptionAsync(err);
    } on Object catch (err) {
      if (cancelToken?.isCancelled == true) return;
      throw ApiException('Chat stream interrupted: $err');
    }
  }

  Future<List<ArchivedChatSummary>> listArchives({int limit = 50}) async {
    try {
      final resp = await _apiDio.get<List<dynamic>>(
        AppConstants.chatArchivesPath,
        queryParameters: <String, dynamic>{'limit': limit},
      );
      final list = resp.data ?? const <dynamic>[];
      return list
          .whereType<Map<String, dynamic>>()
          .map(ArchivedChatSummary.fromJson)
          .toList(growable: false);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<ArchivedChatDetail> getArchive(String archiveId) async {
    try {
      final resp = await _apiDio.get<Map<String, dynamic>>(
        '${AppConstants.chatArchivesPath}/$archiveId',
      );
      final data = resp.data;
      if (data == null) {
        throw const ApiException('Server returned an empty chat archive.');
      }
      return ArchivedChatDetail.fromJson(data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<ArchivedChatDetail> archiveChat({
    String? title,
    required List<ChatBubbleMessage> messages,
    int? timeframeDays,
    List<String> scopedFeedIds = const <String>[],
    List<String> scopedTags = const <String>[],
  }) async {
    try {
      final resp = await _apiDio.post<Map<String, dynamic>>(
        AppConstants.chatArchivesPath,
        data: <String, dynamic>{
          if (title != null && title.trim().isNotEmpty) 'title': title.trim(),
          'messages': messages
              .where((m) => m.content.trim().isNotEmpty)
              .map((m) => m.toArchiveJson())
              .toList(growable: false),
          'timeframe_days': ?timeframeDays,
          if (scopedFeedIds.isNotEmpty) 'scoped_feed_ids': scopedFeedIds,
          if (scopedTags.isNotEmpty) 'scoped_tags': scopedTags,
        },
      );
      final data = resp.data;
      if (data == null) {
        throw const ApiException('Server returned an empty chat archive.');
      }
      return ArchivedChatDetail.fromJson(data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<void> deleteArchive(String archiveId) async {
    try {
      await _apiDio.delete<void>('${AppConstants.chatArchivesPath}/$archiveId');
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }
}
