/// Action queue models aligned with `src/ulakrss/schemas/queue.py`.
class QueueItem {
  const QueueItem({
    required this.id,
    required this.kind,
    required this.title,
    this.subtitle,
    required this.status,
    required this.targetId,
    this.modelUsed,
    this.error,
    required this.createdAt,
    required this.cancellable,
  });

  final String id;
  final String kind; // "dashboard_digest" | "pdf_archive"
  final String title;
  final String? subtitle;
  final String status;
  final String targetId;
  final String? modelUsed;
  final String? error;
  final DateTime createdAt;
  final bool cancellable;

  factory QueueItem.fromJson(Map<String, dynamic> json) {
    return QueueItem(
      id: json['id'] as String,
      kind: (json['kind'] as String?) ?? 'dashboard_digest',
      title: (json['title'] as String?) ?? 'Background task',
      subtitle: json['subtitle'] as String?,
      status: (json['status'] as String?) ?? 'pending',
      targetId: (json['target_id'] as String?) ?? '',
      modelUsed: json['model_used'] as String?,
      error: json['error'] as String?,
      createdAt: _parseDate(json['created_at']) ?? DateTime.now(),
      cancellable: (json['cancellable'] as bool?) ?? false,
    );
  }
}

class QueueListData {
  const QueueListData({
    this.activeCount = 0,
    this.items = const <QueueItem>[],
  });

  final int activeCount;
  final List<QueueItem> items;

  factory QueueListData.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List<dynamic>? ?? const <dynamic>[];
    return QueueListData(
      activeCount: (json['active_count'] as num?)?.toInt() ?? 0,
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map(QueueItem.fromJson)
          .toList(growable: false),
    );
  }
}

DateTime? _parseDate(Object? value) {
  if (value is String && value.isNotEmpty) {
    return DateTime.tryParse(value);
  }
  return null;
}
