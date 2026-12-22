/// Reader, subscription, niche, tag, and PDF archive models aligned with
/// `src/ulakrss/schemas/feeds.py` and `src/ulakrss/schemas/niches.py`.
class CursorPageResult<T> {
  const CursorPageResult({
    required this.items,
    this.nextCursor,
    this.hasMore = false,
  });

  final List<T> items;
  final String? nextCursor;
  final bool hasMore;
}

class FeedSummary {
  const FeedSummary({
    required this.id,
    required this.url,
    this.title,
    this.siteUrl,
    this.lastFetchedAt,
    this.failureCount = 0,
  });

  final String id;
  final String url;
  final String? title;
  final String? siteUrl;
  final DateTime? lastFetchedAt;
  final int failureCount;

  String get displayTitle {
    final t = title?.trim();
    return (t != null && t.isNotEmpty) ? t : url;
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'url': url,
      'title': title,
      'site_url': siteUrl,
      'last_fetched_at': lastFetchedAt?.toIso8601String(),
      'failure_count': failureCount,
    };
  }

  factory FeedSummary.fromJson(Map<String, dynamic> json) {
    return FeedSummary(
      id: json['id'] as String,
      url: (json['url'] as String?) ?? '',
      title: json['title'] as String?,
      siteUrl: json['site_url'] as String?,
      lastFetchedAt: _parseDate(json['last_fetched_at']),
      failureCount: (json['failure_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class SubscriptionItem {
  const SubscriptionItem({
    required this.id,
    required this.feedId,
    this.customTitle,
    this.category,
    this.autoArchiveEnabled = false,
    required this.createdAt,
    required this.feed,
  });

  final String id;
  final String feedId;
  final String? customTitle;
  final String? category;
  final bool autoArchiveEnabled;
  final DateTime createdAt;
  final FeedSummary feed;

  String get displayTitle {
    final custom = customTitle?.trim();
    if (custom != null && custom.isNotEmpty) return custom;
    return feed.displayTitle;
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'feed_id': feedId,
      'custom_title': customTitle,
      'category': category,
      'auto_archive_enabled': autoArchiveEnabled,
      'created_at': createdAt.toIso8601String(),
      'feed': feed.toJson(),
    };
  }

  factory SubscriptionItem.fromJson(Map<String, dynamic> json) {
    return SubscriptionItem(
      id: json['id'] as String,
      feedId: json['feed_id'] as String,
      customTitle: json['custom_title'] as String?,
      category: json['category'] as String?,
      autoArchiveEnabled: (json['auto_archive_enabled'] as bool?) ?? false,
      createdAt: _parseDate(json['created_at']) ?? DateTime.now(),
      feed: FeedSummary.fromJson(json['feed'] as Map<String, dynamic>),
    );
  }
}

class NicheSummary {
  const NicheSummary({
    required this.id,
    required this.name,
    this.description,
    required this.isOwner,
    this.ownerDisplayName,
    this.resolvedFeeds = const <FeedSummary>[],
  });

  final String id;
  final String name;
  final String? description;
  final bool isOwner;
  final String? ownerDisplayName;
  final List<FeedSummary> resolvedFeeds;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'description': description,
      'is_owner': isOwner,
      'owner_display_name': ownerDisplayName,
      'resolved_feeds': resolvedFeeds
          .map((f) => f.toJson())
          .toList(growable: false),
    };
  }

  factory NicheSummary.fromJson(Map<String, dynamic> json) {
    final rawFeeds =
        json['resolved_feeds'] as List<dynamic>? ?? const <dynamic>[];
    return NicheSummary(
      id: json['id'] as String,
      name: (json['name'] as String?) ?? 'Niche',
      description: json['description'] as String?,
      isOwner: (json['is_owner'] as bool?) ?? false,
      ownerDisplayName:
          (json['owner_display_name'] as String?) ??
          (json['owner_email'] as String?),
      resolvedFeeds: rawFeeds
          .whereType<Map<String, dynamic>>()
          .map(FeedSummary.fromJson)
          .toList(growable: false),
    );
  }
}

class EntryItem {
  const EntryItem({
    required this.id,
    required this.feedId,
    this.feedTitle,
    required this.guid,
    required this.title,
    this.url,
    this.author,
    this.contentHtml = '',
    this.contentText = '',
    this.tags = const <String>[],
    required this.publishedAt,
    required this.createdAt,
    this.isRead = false,
    this.isStarred = false,
  });

  final String id;
  final String feedId;
  final String? feedTitle;
  final String guid;
  final String title;
  final String? url;
  final String? author;
  final String contentHtml;
  final String contentText;
  final List<String> tags;
  final DateTime publishedAt;
  final DateTime createdAt;
  final bool isRead;
  final bool isStarred;

  EntryItem copyWith({bool? isRead, bool? isStarred}) {
    return EntryItem(
      id: id,
      feedId: feedId,
      feedTitle: feedTitle,
      guid: guid,
      title: title,
      url: url,
      author: author,
      contentHtml: contentHtml,
      contentText: contentText,
      tags: tags,
      publishedAt: publishedAt,
      createdAt: createdAt,
      isRead: isRead ?? this.isRead,
      isStarred: isStarred ?? this.isStarred,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'feed_id': feedId,
      'feed_title': feedTitle,
      'guid': guid,
      'title': title,
      'url': url,
      'author': author,
      'content_html': contentHtml,
      'content_text': contentText,
      'tags': tags,
      'published_at': publishedAt.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
      'is_read': isRead,
      'is_starred': isStarred,
    };
  }

  factory EntryItem.fromJson(Map<String, dynamic> json) {
    final rawTags = json['tags'] as List<dynamic>? ?? const <dynamic>[];
    return EntryItem(
      id: json['id'] as String,
      feedId: json['feed_id'] as String,
      feedTitle: json['feed_title'] as String?,
      guid: (json['guid'] as String?) ?? '',
      title: (json['title'] as String?) ?? 'Untitled',
      url: json['url'] as String?,
      author: json['author'] as String?,
      contentHtml: (json['content_html'] as String?) ?? '',
      contentText: (json['content_text'] as String?) ?? '',
      tags: rawTags.whereType<String>().toList(growable: false),
      publishedAt: _parseDate(json['published_at']) ?? DateTime.now(),
      createdAt: _parseDate(json['created_at']) ?? DateTime.now(),
      isRead: (json['is_read'] as bool?) ?? false,
      isStarred: (json['is_starred'] as bool?) ?? false,
    );
  }
}

class TagCountItem {
  const TagCountItem({required this.tag, required this.count});

  final String tag;
  final int count;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{'tag': tag, 'count': count};
  }

  factory TagCountItem.fromJson(Map<String, dynamic> json) {
    return TagCountItem(
      tag: json['tag'] as String,
      count: (json['count'] as num?)?.toInt() ?? 0,
    );
  }
}

class EntryStats {
  const EntryStats({
    this.totalUnread = 0,
    this.totalStarred = 0,
    this.unreadByFeed = const <String, int>{},
    this.unreadByCategory = const <String, int>{},
  });

  final int totalUnread;
  final int totalStarred;
  final Map<String, int> unreadByFeed;
  final Map<String, int> unreadByCategory;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'total_unread': totalUnread,
      'total_starred': totalStarred,
      'unread_by_feed': unreadByFeed,
      'unread_by_category': unreadByCategory,
    };
  }

  factory EntryStats.fromJson(Map<String, dynamic> json) {
    return EntryStats(
      totalUnread: (json['total_unread'] as num?)?.toInt() ?? 0,
      totalStarred: (json['total_starred'] as num?)?.toInt() ?? 0,
      unreadByFeed: _intMap(json['unread_by_feed']),
      unreadByCategory: _intMap(json['unread_by_category']),
    );
  }
}

class EntryArchiveItem {
  const EntryArchiveItem({
    required this.id,
    required this.entryId,
    required this.format,
    required this.storageBackend,
    this.storageKey,
    this.fileSizeBytes,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final String entryId;
  final String format;
  final String storageBackend;
  final String? storageKey;
  final int? fileSizeBytes;
  final String status;
  final DateTime createdAt;

  bool get isCompleted => status == 'completed';
  bool get isActive => status == 'pending' || status == 'generating';
  bool get isFailed => status == 'failed';

  factory EntryArchiveItem.fromJson(Map<String, dynamic> json) {
    return EntryArchiveItem(
      id: json['id'] as String,
      entryId: json['entry_id'] as String,
      format: (json['format'] as String?) ?? 'pdf',
      storageBackend: (json['storage_backend'] as String?) ?? 'filesystem',
      storageKey: json['storage_key'] as String?,
      fileSizeBytes: (json['file_size_bytes'] as num?)?.toInt(),
      status: (json['status'] as String?) ?? 'pending',
      createdAt: _parseDate(json['created_at']) ?? DateTime.now(),
    );
  }
}

Map<String, int> _intMap(Object? raw) {
  if (raw is Map<String, dynamic>) {
    return raw.map(
      (key, value) => MapEntry(key, (value as num?)?.toInt() ?? 0),
    );
  }
  return const <String, int>{};
}

DateTime? _parseDate(Object? value) {
  if (value is String && value.isNotEmpty) {
    return DateTime.tryParse(value);
  }
  return null;
}
