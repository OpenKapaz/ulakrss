/// Models for feed discovery, manual refresh, and OPML import aligned with
/// `src/ulakrss/schemas/feeds.py`.
class DiscoveredFeedItem {
  const DiscoveredFeedItem({
    required this.url,
    this.title,
    this.contentType,
  });

  final String url;
  final String? title;
  final String? contentType;

  factory DiscoveredFeedItem.fromJson(Map<String, dynamic> json) {
    return DiscoveredFeedItem(
      url: json['url'] as String,
      title: json['title'] as String?,
      contentType: json['content_type'] as String?,
    );
  }
}

class FeedRefreshResult {
  const FeedRefreshResult({
    required this.feedId,
    required this.status,
    this.newEntries = 0,
    this.httpStatus,
    this.error,
  });

  final String feedId;
  final String status;
  final int newEntries;
  final int? httpStatus;
  final String? error;

  factory FeedRefreshResult.fromJson(Map<String, dynamic> json) {
    return FeedRefreshResult(
      feedId: json['feed_id'] as String,
      status: (json['status'] as String?) ?? 'ok',
      newEntries: (json['new_entries'] as num?)?.toInt() ?? 0,
      httpStatus: (json['http_status'] as num?)?.toInt(),
      error: json['error'] as String?,
    );
  }
}

class OpmlImportResult {
  const OpmlImportResult({
    required this.imported,
    required this.skippedExisting,
    required this.rejectedSsrf,
    this.errors = const <String>[],
  });

  final int imported;
  final int skippedExisting;
  final int rejectedSsrf;
  final List<String> errors;

  factory OpmlImportResult.fromJson(Map<String, dynamic> json) {
    final rawErrors = json['errors'] as List<dynamic>? ?? const <dynamic>[];
    return OpmlImportResult(
      imported: (json['imported'] as num?)?.toInt() ?? 0,
      skippedExisting: (json['skipped_existing'] as num?)?.toInt() ?? 0,
      rejectedSsrf: (json['rejected_ssrf'] as num?)?.toInt() ?? 0,
      errors: rawErrors.whereType<String>().toList(growable: false),
    );
  }
}
