/// Models for Interactive Agent Chat & opt-in read-only archives aligned
/// with `src/ulakrss/schemas/ai.py` and `src/ulakrss/api/v1/chat.py`.
class ChatSource {
  const ChatSource({
    required this.entryId,
    this.feedId,
    required this.title,
    this.url,
    this.tags = const <String>[],
    this.publishedAt,
  });

  final String entryId;
  final String? feedId;
  final String title;
  final String? url;
  final List<String> tags;
  final DateTime? publishedAt;

  Map<String, dynamic> toArchiveJson() => <String, dynamic>{
    'entry_id': entryId,
    'title': title,
    'url': url,
  };

  factory ChatSource.fromJson(Map<String, dynamic> json) {
    final rawTags = json['tags'] as List<dynamic>? ?? const <dynamic>[];
    return ChatSource(
      entryId: json['entry_id'] as String,
      feedId: json['feed_id'] as String?,
      title: (json['title'] as String?) ?? 'Source article',
      url: json['url'] as String?,
      tags: rawTags.whereType<String>().toList(growable: false),
      publishedAt: _parseDate(json['published_at']),
    );
  }
}

class ChatBubbleMessage {
  const ChatBubbleMessage({
    required this.role,
    required this.content,
    this.sources = const <ChatSource>[],
    this.modelUsed,
    this.isStreaming = false,
    this.isError = false,
  });

  final String role; // "user" | "assistant"
  final String content;
  final List<ChatSource> sources;
  final String? modelUsed;
  final bool isStreaming;
  final bool isError;

  bool get isUser => role == 'user';

  ChatBubbleMessage copyWith({
    String? content,
    List<ChatSource>? sources,
    String? modelUsed,
    bool? isStreaming,
    bool? isError,
  }) {
    return ChatBubbleMessage(
      role: role,
      content: content ?? this.content,
      sources: sources ?? this.sources,
      modelUsed: modelUsed ?? this.modelUsed,
      isStreaming: isStreaming ?? this.isStreaming,
      isError: isError ?? this.isError,
    );
  }

  Map<String, dynamic> toHistoryJson() => <String, dynamic>{
    'role': role,
    'content': content,
  };

  Map<String, dynamic> toArchiveJson() => <String, dynamic>{
    'role': role,
    'content': content,
    'sources': sources.map((s) => s.toArchiveJson()).toList(growable: false),
    'model_used': modelUsed,
  };

  factory ChatBubbleMessage.fromArchiveJson(Map<String, dynamic> json) {
    final rawSources = json['sources'] as List<dynamic>? ?? const <dynamic>[];
    return ChatBubbleMessage(
      role: (json['role'] as String?) ?? 'assistant',
      content: (json['content'] as String?) ?? '',
      sources: rawSources
          .whereType<Map<String, dynamic>>()
          .map(ChatSource.fromJson)
          .toList(growable: false),
      modelUsed: json['model_used'] as String?,
    );
  }
}

class ArchivedChatSummary {
  const ArchivedChatSummary({
    required this.id,
    required this.title,
    required this.messageCount,
    this.timeframeDays,
    this.scopedFeedIds = const <String>[],
    this.scopedTags = const <String>[],
    required this.createdAt,
  });

  final String id;
  final String title;
  final int messageCount;
  final int? timeframeDays;
  final List<String> scopedFeedIds;
  final List<String> scopedTags;
  final DateTime createdAt;

  factory ArchivedChatSummary.fromJson(Map<String, dynamic> json) {
    return ArchivedChatSummary(
      id: json['id'] as String,
      title: (json['title'] as String?) ?? 'Archived Chat',
      messageCount: (json['message_count'] as num?)?.toInt() ?? 0,
      timeframeDays: (json['timeframe_days'] as num?)?.toInt(),
      scopedFeedIds: _stringList(json['scoped_feed_ids']),
      scopedTags: _stringList(json['scoped_tags']),
      createdAt: _parseDate(json['created_at']) ?? DateTime.now(),
    );
  }
}

class ArchivedChatDetail extends ArchivedChatSummary {
  const ArchivedChatDetail({
    required super.id,
    required super.title,
    required super.messageCount,
    super.timeframeDays,
    super.scopedFeedIds,
    super.scopedTags,
    required super.createdAt,
    this.messages = const <ChatBubbleMessage>[],
  });

  final List<ChatBubbleMessage> messages;

  factory ArchivedChatDetail.fromJson(Map<String, dynamic> json) {
    final rawMsgs = json['messages'] as List<dynamic>? ?? const <dynamic>[];
    return ArchivedChatDetail(
      id: json['id'] as String,
      title: (json['title'] as String?) ?? 'Archived Chat',
      messageCount: (json['message_count'] as num?)?.toInt() ?? rawMsgs.length,
      timeframeDays: (json['timeframe_days'] as num?)?.toInt(),
      scopedFeedIds: _stringList(json['scoped_feed_ids']),
      scopedTags: _stringList(json['scoped_tags']),
      createdAt: _parseDate(json['created_at']) ?? DateTime.now(),
      messages: rawMsgs
          .whereType<Map<String, dynamic>>()
          .map(ChatBubbleMessage.fromArchiveJson)
          .toList(growable: false),
    );
  }
}

sealed class ChatStreamUpdate {
  const ChatStreamUpdate();
}

class ChatSourcesUpdate extends ChatStreamUpdate {
  const ChatSourcesUpdate({
    required this.sources,
    this.effectiveTimeframeDays,
    this.retrievalMode,
  });

  final List<ChatSource> sources;
  final int? effectiveTimeframeDays;
  final String? retrievalMode;
}

class ChatDeltaUpdate extends ChatStreamUpdate {
  const ChatDeltaUpdate(this.content);

  final String content;
}

class ChatDoneUpdate extends ChatStreamUpdate {
  const ChatDoneUpdate({this.modelUsed});

  final String? modelUsed;
}

class ChatErrorUpdate extends ChatStreamUpdate {
  const ChatErrorUpdate(this.message);

  final String message;
}

List<String> _stringList(Object? value) {
  if (value is List) {
    return value.whereType<String>().toList(growable: false);
  }
  return const <String>[];
}

DateTime? _parseDate(Object? value) {
  if (value is String && value.isNotEmpty) {
    return DateTime.tryParse(value);
  }
  return null;
}
