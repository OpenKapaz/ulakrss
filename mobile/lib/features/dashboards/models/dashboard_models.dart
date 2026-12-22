/// Smart Dashboards and Snapshot models aligned with `src/ulakrss/schemas/ai.py`.
class DashboardItem {
  const DashboardItem({
    required this.id,
    required this.title,
    required this.prompt,
    this.feedIds = const <String>[],
    this.categories = const <String>[],
    this.tags = const <String>[],
    this.sourceDashboardIds = const <String>[],
    this.position = 0,
    this.isDefaultLanding = false,
    this.timeframeDays = 7,
    this.autoScheduleEnabled = false,
    this.scheduleCron,
    this.maxArchivedSnapshots,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String prompt;
  final List<String> feedIds;
  final List<String> categories;
  final List<String> tags;
  final List<String> sourceDashboardIds;
  final int position;
  final bool isDefaultLanding;
  final int timeframeDays;
  final bool autoScheduleEnabled;
  final String? scheduleCron;
  final int? maxArchivedSnapshots;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isMetaDigest => sourceDashboardIds.isNotEmpty;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'title': title,
      'prompt': prompt,
      'feed_ids': feedIds,
      'categories': categories,
      'tags': tags,
      'source_dashboard_ids': sourceDashboardIds,
      'position': position,
      'is_default_landing': isDefaultLanding,
      'timeframe_days': timeframeDays,
      'auto_schedule_enabled': autoScheduleEnabled,
      'schedule_cron': scheduleCron,
      'max_archived_snapshots': maxArchivedSnapshots,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  factory DashboardItem.fromJson(Map<String, dynamic> json) {
    return DashboardItem(
      id: json['id'] as String,
      title: (json['title'] as String?) ?? 'Untitled Dashboard',
      prompt: (json['prompt'] as String?) ?? '',
      feedIds: _stringList(json['feed_ids']),
      categories: _stringList(json['categories']),
      tags: _stringList(json['tags']),
      sourceDashboardIds: _stringList(json['source_dashboard_ids']),
      position: (json['position'] as num?)?.toInt() ?? 0,
      isDefaultLanding: (json['is_default_landing'] as bool?) ?? false,
      timeframeDays: (json['timeframe_days'] as num?)?.toInt() ?? 7,
      autoScheduleEnabled: (json['auto_schedule_enabled'] as bool?) ?? false,
      scheduleCron: json['schedule_cron'] as String?,
      maxArchivedSnapshots: (json['max_archived_snapshots'] as num?)?.toInt(),
      createdAt: _parseDate(json['created_at']) ?? DateTime.now(),
      updatedAt: _parseDate(json['updated_at']) ?? DateTime.now(),
    );
  }
}

class DashboardDraft {
  const DashboardDraft({
    required this.title,
    required this.prompt,
    this.feedIds,
    this.categories,
    this.tags,
    this.sourceDashboardIds,
    this.isDefaultLanding = false,
    this.timeframeDays = 7,
    this.autoScheduleEnabled = false,
    this.scheduleCron,
    this.maxArchivedSnapshots,
  });

  final String title;
  final String prompt;
  final List<String>? feedIds;
  final List<String>? categories;
  final List<String>? tags;
  final List<String>? sourceDashboardIds;
  final bool isDefaultLanding;
  final int timeframeDays;
  final bool autoScheduleEnabled;
  final String? scheduleCron;
  final int? maxArchivedSnapshots;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'title': title.trim(),
      'prompt': prompt.trim(),
      'feed_ids': (feedIds != null && feedIds!.isNotEmpty) ? feedIds : null,
      'categories': (categories != null && categories!.isNotEmpty)
          ? categories
          : null,
      'tags': (tags != null && tags!.isNotEmpty) ? tags : null,
      'source_dashboard_ids':
          (sourceDashboardIds != null && sourceDashboardIds!.isNotEmpty)
          ? sourceDashboardIds
          : null,
      'is_default_landing': isDefaultLanding,
      'timeframe_days': timeframeDays,
      'auto_schedule_enabled': autoScheduleEnabled,
      'schedule_cron': autoScheduleEnabled ? scheduleCron?.trim() : null,
      'max_archived_snapshots': autoScheduleEnabled
          ? maxArchivedSnapshots
          : null,
    };
  }
}

class DigestCitation {
  const DigestCitation({
    required this.entryId,
    required this.title,
    this.url,
  });

  final String entryId;
  final String title;
  final String? url;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'entry_id': entryId,
      'title': title,
      'url': url,
    };
  }

  factory DigestCitation.fromJson(Map<String, dynamic> json) {
    return DigestCitation(
      entryId: json['entry_id'] as String,
      title: (json['title'] as String?) ?? 'Source article',
      url: json['url'] as String?,
    );
  }
}

class DigestSection {
  const DigestSection({
    required this.heading,
    required this.summary,
    this.citationEntryIds = const <String>[],
  });

  final String heading;
  final String summary;
  final List<String> citationEntryIds;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'heading': heading,
      'summary': summary,
      'citation_entry_ids': citationEntryIds,
    };
  }

  factory DigestSection.fromJson(Map<String, dynamic> json) {
    return DigestSection(
      heading: (json['heading'] as String?) ?? 'Section',
      summary: (json['summary'] as String?) ?? '',
      citationEntryIds: _stringList(json['citation_entry_ids']),
    );
  }
}

class DashboardDigest {
  const DashboardDigest({
    required this.headline,
    this.sections = const <DigestSection>[],
    this.keyTakeaways = const <String>[],
    this.citations = const <DigestCitation>[],
  });

  final String headline;
  final List<DigestSection> sections;
  final List<String> keyTakeaways;
  final List<DigestCitation> citations;

  DigestCitation? citationForId(String entryId) {
    for (final c in citations) {
      if (c.entryId == entryId) {
        return c;
      }
    }
    return null;
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'headline': headline,
      'sections': sections.map((s) => s.toJson()).toList(growable: false),
      'key_takeaways': keyTakeaways,
      'citations': citations.map((c) => c.toJson()).toList(growable: false),
    };
  }

  factory DashboardDigest.fromJson(Map<String, dynamic> json) {
    final rawSections = json['sections'] as List<dynamic>? ?? const <dynamic>[];
    final rawCitations =
        json['citations'] as List<dynamic>? ?? const <dynamic>[];
    return DashboardDigest(
      headline: (json['headline'] as String?) ?? 'Digest',
      sections: rawSections
          .whereType<Map<String, dynamic>>()
          .map(DigestSection.fromJson)
          .toList(growable: false),
      keyTakeaways: _stringList(json['key_takeaways']),
      citations: rawCitations
          .whereType<Map<String, dynamic>>()
          .map(DigestCitation.fromJson)
          .toList(growable: false),
    );
  }
}

class DashboardSnapshotItem {
  const DashboardSnapshotItem({
    required this.id,
    required this.dashboardId,
    required this.periodStart,
    required this.periodEnd,
    required this.triggerType,
    required this.status,
    this.digest,
    this.errorDetail,
    this.sourceEntryIds = const <String>[],
    this.modelUsed,
    this.tokenUsage,
    required this.createdAt,
  });

  final String id;
  final String dashboardId;
  final DateTime periodStart;
  final DateTime periodEnd;
  final String triggerType;
  final String status;
  final DashboardDigest? digest;
  final String? errorDetail;
  final List<String> sourceEntryIds;
  final String? modelUsed;
  final Map<String, dynamic>? tokenUsage;
  final DateTime createdAt;

  bool get isTerminal =>
      status == 'completed' || status == 'failed' || status == 'cancelled';
  bool get isActive => status == 'pending' || status == 'generating';
  bool get isCompleted => status == 'completed';

  Map<String, dynamic> toJson() {
    Map<String, dynamic>? contentJson;
    if (digest != null) {
      contentJson = digest!.toJson();
    } else if (errorDetail != null) {
      contentJson = <String, dynamic>{'error': errorDetail};
    }
    return <String, dynamic>{
      'id': id,
      'dashboard_id': dashboardId,
      'period_start': periodStart.toIso8601String(),
      'period_end': periodEnd.toIso8601String(),
      'trigger_type': triggerType,
      'status': status,
      'content_json': contentJson,
      'source_entry_ids': sourceEntryIds,
      'model_used': modelUsed,
      'token_usage': tokenUsage,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory DashboardSnapshotItem.fromJson(Map<String, dynamic> json) {
    final content = json['content_json'];
    DashboardDigest? parsedDigest;
    String? errorDetail;
    if (content is Map<String, dynamic>) {
      if (content.containsKey('headline')) {
        parsedDigest = DashboardDigest.fromJson(content);
      } else if (content['error'] is String) {
        errorDetail = content['error'] as String;
      } else if (content['detail'] is String) {
        errorDetail = content['detail'] as String;
      }
    }

    return DashboardSnapshotItem(
      id: json['id'] as String,
      dashboardId: json['dashboard_id'] as String,
      periodStart: _parseDate(json['period_start']) ?? DateTime.now(),
      periodEnd: _parseDate(json['period_end']) ?? DateTime.now(),
      triggerType: (json['trigger_type'] as String?) ?? 'on_demand',
      status: (json['status'] as String?) ?? 'pending',
      digest: parsedDigest,
      errorDetail: errorDetail,
      sourceEntryIds: _stringList(json['source_entry_ids']),
      modelUsed: json['model_used'] as String?,
      tokenUsage: json['token_usage'] is Map<String, dynamic>
          ? json['token_usage'] as Map<String, dynamic>
          : null,
      createdAt: _parseDate(json['created_at']) ?? DateTime.now(),
    );
  }
}

class DashboardRefreshResult {
  const DashboardRefreshResult({
    required this.snapshotId,
    required this.status,
    required this.streamUrl,
  });

  final String snapshotId;
  final String status;
  final String streamUrl;

  factory DashboardRefreshResult.fromJson(Map<String, dynamic> json) {
    return DashboardRefreshResult(
      snapshotId: json['snapshot_id'] as String,
      status: (json['status'] as String?) ?? 'pending',
      streamUrl: (json['stream_url'] as String?) ?? '',
    );
  }
}

sealed class SnapshotStreamUpdate {
  const SnapshotStreamUpdate();
}

class SnapshotStatusUpdate extends SnapshotStreamUpdate {
  const SnapshotStatusUpdate({
    required this.snapshotId,
    required this.status,
  });

  final String snapshotId;
  final String status;
}

class SnapshotCompletedUpdate extends SnapshotStreamUpdate {
  const SnapshotCompletedUpdate(this.snapshot);

  final DashboardSnapshotItem snapshot;
}

class SnapshotTimeoutUpdate extends SnapshotStreamUpdate {
  const SnapshotTimeoutUpdate({
    required this.snapshotId,
    required this.status,
  });

  final String snapshotId;
  final String status;
}

class SnapshotErrorUpdate extends SnapshotStreamUpdate {
  const SnapshotErrorUpdate(this.message);

  final String message;
}

class ActiveDashboardJob {
  const ActiveDashboardJob({
    required this.snapshotId,
    required this.status,
    this.isCancelling = false,
  });

  final String snapshotId;
  final String status;
  final bool isCancelling;

  ActiveDashboardJob copyWith({String? status, bool? isCancelling}) {
    return ActiveDashboardJob(
      snapshotId: snapshotId,
      status: status ?? this.status,
      isCancelling: isCancelling ?? this.isCancelling,
    );
  }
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
