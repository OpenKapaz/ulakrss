import 'package:ulakrss/features/reader/models/reader_models.dart';

/// Models for Niches and invite-based sharing aligned with
/// `src/ulakrss/schemas/niches.py`.
class NicheShareItem {
  const NicheShareItem({
    required this.id,
    required this.nicheId,
    required this.sharedWithUserId,
    this.sharedWithEmail,
    this.sharedWithDisplayName,
    required this.status,
    required this.createdAt,
    this.respondedAt,
  });

  final String id;
  final String nicheId;
  final String sharedWithUserId;
  final String? sharedWithEmail;
  final String? sharedWithDisplayName;
  final String status;
  final DateTime createdAt;
  final DateTime? respondedAt;

  String get displayLabel {
    final name = sharedWithDisplayName?.trim();
    if (name != null && name.isNotEmpty) return name;
    final mail = sharedWithEmail?.trim();
    if (mail != null && mail.isNotEmpty) return mail;
    return sharedWithUserId;
  }

  factory NicheShareItem.fromJson(Map<String, dynamic> json) {
    return NicheShareItem(
      id: json['id'] as String,
      nicheId: json['niche_id'] as String,
      sharedWithUserId: json['shared_with_user_id'] as String,
      sharedWithEmail: json['shared_with_email'] as String?,
      sharedWithDisplayName: json['shared_with_display_name'] as String?,
      status: (json['status'] as String?) ?? 'pending',
      createdAt: _parseDate(json['created_at']) ?? DateTime.now(),
      respondedAt: _parseDate(json['responded_at']),
    );
  }
}

class NicheInviteItem {
  const NicheInviteItem({
    required this.shareId,
    required this.nicheId,
    required this.nicheName,
    this.nicheDescription,
    required this.ownerId,
    this.ownerEmail,
    this.ownerDisplayName,
    this.feedCount = 0,
    required this.status,
    required this.createdAt,
    this.respondedAt,
  });

  final String shareId;
  final String nicheId;
  final String nicheName;
  final String? nicheDescription;
  final String ownerId;
  final String? ownerEmail;
  final String? ownerDisplayName;
  final int feedCount;
  final String status;
  final DateTime createdAt;
  final DateTime? respondedAt;

  String get ownerLabel {
    final name = ownerDisplayName?.trim();
    if (name != null && name.isNotEmpty) return name;
    final mail = ownerEmail?.trim();
    if (mail != null && mail.isNotEmpty) return mail;
    return 'Unknown owner';
  }

  factory NicheInviteItem.fromJson(Map<String, dynamic> json) {
    return NicheInviteItem(
      shareId: json['share_id'] as String,
      nicheId: json['niche_id'] as String,
      nicheName: (json['niche_name'] as String?) ?? 'Shared Niche',
      nicheDescription: json['niche_description'] as String?,
      ownerId: json['owner_id'] as String,
      ownerEmail: json['owner_email'] as String?,
      ownerDisplayName: json['owner_display_name'] as String?,
      feedCount: (json['feed_count'] as num?)?.toInt() ?? 0,
      status: (json['status'] as String?) ?? 'pending',
      createdAt: _parseDate(json['created_at']) ?? DateTime.now(),
      respondedAt: _parseDate(json['responded_at']),
    );
  }
}

class NicheDetail {
  const NicheDetail({
    required this.id,
    required this.ownerId,
    this.ownerEmail,
    this.ownerDisplayName,
    required this.isOwner,
    this.shareId,
    required this.name,
    this.description,
    this.feedIds = const <String>[],
    this.categories = const <String>[],
    this.tags = const <String>[],
    this.resolvedFeeds = const <FeedSummary>[],
    this.shares = const <NicheShareItem>[],
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String ownerId;
  final String? ownerEmail;
  final String? ownerDisplayName;
  final bool isOwner;
  final String? shareId;
  final String name;
  final String? description;
  final List<String> feedIds;
  final List<String> categories;
  final List<String> tags;
  final List<FeedSummary> resolvedFeeds;
  final List<NicheShareItem> shares;
  final DateTime createdAt;
  final DateTime updatedAt;

  String get ownerLabel {
    final name = ownerDisplayName?.trim();
    if (name != null && name.isNotEmpty) return name;
    final mail = ownerEmail?.trim();
    if (mail != null && mail.isNotEmpty) return mail;
    return 'Owner';
  }

  factory NicheDetail.fromJson(Map<String, dynamic> json) {
    final rawFeeds =
        json['resolved_feeds'] as List<dynamic>? ?? const <dynamic>[];
    final rawShares = json['shares'] as List<dynamic>? ?? const <dynamic>[];
    return NicheDetail(
      id: json['id'] as String,
      ownerId: json['owner_id'] as String,
      ownerEmail: json['owner_email'] as String?,
      ownerDisplayName: json['owner_display_name'] as String?,
      isOwner: (json['is_owner'] as bool?) ?? false,
      shareId: json['share_id'] as String?,
      name: (json['name'] as String?) ?? 'Niche',
      description: json['description'] as String?,
      feedIds: _stringList(json['feed_ids']),
      categories: _stringList(json['categories']),
      tags: _stringList(json['tags']),
      resolvedFeeds: rawFeeds
          .whereType<Map<String, dynamic>>()
          .map(FeedSummary.fromJson)
          .toList(growable: false),
      shares: rawShares
          .whereType<Map<String, dynamic>>()
          .map(NicheShareItem.fromJson)
          .toList(growable: false),
      createdAt: _parseDate(json['created_at']) ?? DateTime.now(),
      updatedAt: _parseDate(json['updated_at']) ?? DateTime.now(),
    );
  }
}

class NicheListData {
  const NicheListData({
    this.owned = const <NicheDetail>[],
    this.sharedWithMe = const <NicheDetail>[],
    this.pendingInvites = const <NicheInviteItem>[],
  });

  final List<NicheDetail> owned;
  final List<NicheDetail> sharedWithMe;
  final List<NicheInviteItem> pendingInvites;

  factory NicheListData.fromJson(Map<String, dynamic> json) {
    final rawOwned = json['owned'] as List<dynamic>? ?? const <dynamic>[];
    final rawShared =
        json['shared_with_me'] as List<dynamic>? ?? const <dynamic>[];
    final rawInvites =
        json['pending_invites'] as List<dynamic>? ?? const <dynamic>[];
    return NicheListData(
      owned: rawOwned
          .whereType<Map<String, dynamic>>()
          .map(NicheDetail.fromJson)
          .toList(growable: false),
      sharedWithMe: rawShared
          .whereType<Map<String, dynamic>>()
          .map(NicheDetail.fromJson)
          .toList(growable: false),
      pendingInvites: rawInvites
          .whereType<Map<String, dynamic>>()
          .map(NicheInviteItem.fromJson)
          .toList(growable: false),
    );
  }
}

class NicheDraft {
  const NicheDraft({
    required this.name,
    this.description,
    this.feedIds,
    this.categories,
    this.tags,
  });

  final String name;
  final String? description;
  final List<String>? feedIds;
  final List<String>? categories;
  final List<String>? tags;

  Map<String, dynamic> toJson() {
    final desc = description?.trim();
    return <String, dynamic>{
      'name': name.trim(),
      'description': (desc != null && desc.isNotEmpty) ? desc : null,
      'feed_ids': (feedIds != null && feedIds!.isNotEmpty) ? feedIds : null,
      'categories': (categories != null && categories!.isNotEmpty)
          ? categories
          : null,
      'tags': (tags != null && tags!.isNotEmpty) ? tags : null,
    };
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
