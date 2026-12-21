import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ulakrss/core/network/api_client.dart';
import 'package:ulakrss/features/auth/providers/auth_provider.dart';
import 'package:ulakrss/features/chat/data/chat_repository.dart';
import 'package:ulakrss/features/chat/models/chat_models.dart';

class ChatState {
  const ChatState({
    this.messages = const <ChatBubbleMessage>[],
    this.archives = const <ArchivedChatSummary>[],
    this.timeframeDays = 14,
    this.scopedFeedIds = const <String>[],
    this.scopedTags = const <String>[],
    this.isStreaming = false,
    this.isLoadingArchives = false,
    this.isSavingArchive = false,
    this.errorMessage,
    this.noticeMessage,
  });

  final List<ChatBubbleMessage> messages;
  final List<ArchivedChatSummary> archives;
  final int timeframeDays;
  final List<String> scopedFeedIds;
  final List<String> scopedTags;
  final bool isStreaming;
  final bool isLoadingArchives;
  final bool isSavingArchive;
  final String? errorMessage;
  final String? noticeMessage;

  static const Object _unset = Object();

  ChatState copyWith({
    List<ChatBubbleMessage>? messages,
    List<ArchivedChatSummary>? archives,
    int? timeframeDays,
    List<String>? scopedFeedIds,
    List<String>? scopedTags,
    bool? isStreaming,
    bool? isLoadingArchives,
    bool? isSavingArchive,
    Object? errorMessage = _unset,
    Object? noticeMessage = _unset,
  }) {
    return ChatState(
      messages: messages ?? this.messages,
      archives: archives ?? this.archives,
      timeframeDays: timeframeDays ?? this.timeframeDays,
      scopedFeedIds: scopedFeedIds ?? this.scopedFeedIds,
      scopedTags: scopedTags ?? this.scopedTags,
      isStreaming: isStreaming ?? this.isStreaming,
      isLoadingArchives: isLoadingArchives ?? this.isLoadingArchives,
      isSavingArchive: isSavingArchive ?? this.isSavingArchive,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
      noticeMessage: identical(noticeMessage, _unset)
          ? this.noticeMessage
          : noticeMessage as String?,
    );
  }
}

final chatRepositoryProvider = Provider<ChatRepository>(
  (ref) => ChatRepository(ref.read(apiDioProvider)),
);

class ChatController extends Notifier<ChatState> {
  CancelToken? _streamCancelToken;

  @override
  ChatState build() {
    ref.onDispose(() {
      _streamCancelToken?.cancel('disposed');
      _streamCancelToken = null;
    });
    return const ChatState();
  }

  void setScope({
    required int timeframeDays,
    required List<String> feedIds,
    required List<String> tags,
  }) {
    state = state.copyWith(
      timeframeDays: timeframeDays.clamp(1, 90),
      scopedFeedIds: feedIds,
      scopedTags: tags,
    );
  }

  void clearChat() {
    _streamCancelToken?.cancel('cleared');
    _streamCancelToken = null;
    state = state.copyWith(
      messages: const <ChatBubbleMessage>[],
      isStreaming: false,
      errorMessage: null,
    );
  }

  void stopStreaming() {
    _streamCancelToken?.cancel('stopped');
    _streamCancelToken = null;
    if (!state.isStreaming) return;
    final updated = List<ChatBubbleMessage>.from(state.messages);
    if (updated.isNotEmpty && updated.last.isStreaming) {
      updated[updated.length - 1] = updated.last.copyWith(isStreaming: false);
    }
    state = state.copyWith(messages: updated, isStreaming: false);
  }

  Future<void> sendMessage(String rawMessage) async {
    final text = rawMessage.trim();
    if (text.isEmpty || state.isStreaming) return;

    final history = List<ChatBubbleMessage>.from(state.messages);
    final nextMessages = <ChatBubbleMessage>[
      ...history,
      ChatBubbleMessage(role: 'user', content: text),
      const ChatBubbleMessage(
        role: 'assistant',
        content: '',
        isStreaming: true,
      ),
    ];

    final cancelToken = CancelToken();
    _streamCancelToken = cancelToken;

    state = state.copyWith(
      messages: nextMessages,
      isStreaming: true,
      errorMessage: null,
    );

    try {
      final stream = ref.read(chatRepositoryProvider).streamChat(
        message: text,
        history: history,
        feedIds: state.scopedFeedIds,
        tags: state.scopedTags,
        timeframeDays: state.timeframeDays,
        cancelToken: cancelToken,
      );

      await for (final update in stream) {
        if (!ref.mounted || cancelToken.isCancelled) break;
        final current = List<ChatBubbleMessage>.from(state.messages);
        if (current.isEmpty || current.last.isUser) continue;
        final last = current.last;

        switch (update) {
          case ChatSourcesUpdate(:final sources):
            current[current.length - 1] = last.copyWith(sources: sources);
            state = state.copyWith(messages: current);
          case ChatDeltaUpdate(:final content):
            current[current.length - 1] = last.copyWith(
              content: '${last.content}$content',
            );
            state = state.copyWith(messages: current);
          case ChatDoneUpdate(:final modelUsed):
            current[current.length - 1] = last.copyWith(
              modelUsed: modelUsed,
              isStreaming: false,
            );
            state = state.copyWith(messages: current, isStreaming: false);
          case ChatErrorUpdate(:final message):
            current[current.length - 1] = last.copyWith(
              content: last.content.isEmpty
                  ? 'Error: $message'
                  : '${last.content}\n\n[Error: $message]',
              isStreaming: false,
            );
            state = state.copyWith(
              messages: current,
              isStreaming: false,
              errorMessage: message,
            );
        }
      }

      if (ref.mounted && !cancelToken.isCancelled && state.isStreaming) {
        final current = List<ChatBubbleMessage>.from(state.messages);
        if (current.isNotEmpty && current.last.isStreaming) {
          current[current.length - 1] = current.last.copyWith(
            isStreaming: false,
          );
        }
        state = state.copyWith(messages: current, isStreaming: false);
      }
    } on ApiException catch (err) {
      if (!ref.mounted) return;
      final current = List<ChatBubbleMessage>.from(state.messages);
      if (current.isNotEmpty &&
          !current.last.isUser &&
          current.last.content.isEmpty) {
        current.removeLast();
      } else if (current.isNotEmpty && current.last.isStreaming) {
        current[current.length - 1] = current.last.copyWith(isStreaming: false);
      }
      state = state.copyWith(
        messages: current,
        isStreaming: false,
        errorMessage: err.message,
      );
    } finally {
      if (identical(_streamCancelToken, cancelToken)) {
        _streamCancelToken = null;
      }
    }
  }

  Future<void> loadArchives() async {
    state = state.copyWith(isLoadingArchives: true, errorMessage: null);
    try {
      final list = await ref.read(chatRepositoryProvider).listArchives();
      if (!ref.mounted) return;
      state = state.copyWith(archives: list, isLoadingArchives: false);
    } on ApiException catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoadingArchives: false,
        errorMessage: err.message,
      );
    }
  }

  Future<bool> archiveCurrentChat({String? title}) async {
    final savable = state.messages
        .where((m) => m.content.trim().isNotEmpty)
        .toList(growable: false);
    if (savable.isEmpty || state.isStreaming) return false;

    state = state.copyWith(isSavingArchive: true, errorMessage: null);
    try {
      await ref.read(chatRepositoryProvider).archiveChat(
        title: title,
        messages: savable,
        timeframeDays: state.timeframeDays,
        scopedFeedIds: state.scopedFeedIds,
        scopedTags: state.scopedTags,
      );
      if (!ref.mounted) return true;
      await loadArchives();
      if (!ref.mounted) return true;
      state = state.copyWith(
        isSavingArchive: false,
        noticeMessage: 'Saved read-only chat archive.',
      );
      return true;
    } on ApiException catch (err) {
      if (!ref.mounted) return false;
      state = state.copyWith(
        isSavingArchive: false,
        errorMessage: err.message,
      );
      return false;
    }
  }

  Future<void> deleteArchive(String archiveId) async {
    try {
      await ref.read(chatRepositoryProvider).deleteArchive(archiveId);
      if (!ref.mounted) return;
      state = state.copyWith(
        archives: state.archives
            .where((a) => a.id != archiveId)
            .toList(growable: false),
        noticeMessage: 'Chat archive deleted.',
      );
    } on ApiException catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(errorMessage: err.message);
    }
  }

  void clearMessages() {
    if (state.errorMessage != null || state.noticeMessage != null) {
      state = state.copyWith(errorMessage: null, noticeMessage: null);
    }
  }
}

final chatControllerProvider = NotifierProvider<ChatController, ChatState>(
  ChatController.new,
);
