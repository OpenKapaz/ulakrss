import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'package:ulakrss/features/dashboards/models/dashboard_models.dart';
import 'package:ulakrss/features/reader/models/reader_models.dart';

/// Queued read/star mutation persisted locally when the device is offline.
class PendingEntryMutation {
  const PendingEntryMutation({
    required this.entryId,
    this.isRead,
    this.isStarred,
    required this.updatedAt,
  });

  final String entryId;
  final bool? isRead;
  final bool? isStarred;
  final DateTime updatedAt;

  PendingEntryMutation merge({bool? isRead, bool? isStarred}) {
    return PendingEntryMutation(
      entryId: entryId,
      isRead: isRead ?? this.isRead,
      isStarred: isStarred ?? this.isStarred,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'entry_id': entryId,
      if (isRead != null) 'is_read': isRead,
      if (isStarred != null) 'is_starred': isStarred,
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  factory PendingEntryMutation.fromJson(Map<String, dynamic> json) {
    return PendingEntryMutation(
      entryId: json['entry_id'] as String,
      isRead: json['is_read'] as bool?,
      isStarred: json['is_starred'] as bool?,
      updatedAt:
          DateTime.tryParse((json['updated_at'] as String?) ?? '') ??
          DateTime.now().toUtc(),
    );
  }
}

/// Cached Reader snapshot for offline browsing.
class CachedReaderSnapshot {
  const CachedReaderSnapshot({
    required this.entries,
    required this.subscriptions,
    required this.niches,
    required this.topTags,
    required this.stats,
    required this.cachedAt,
  });

  final List<EntryItem> entries;
  final List<SubscriptionItem> subscriptions;
  final List<NicheSummary> niches;
  final List<TagCountItem> topTags;
  final EntryStats stats;
  final DateTime cachedAt;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'cached_at': cachedAt.toIso8601String(),
      'entries': entries.map((e) => e.toJson()).toList(growable: false),
      'subscriptions': subscriptions
          .map((s) => s.toJson())
          .toList(growable: false),
      'niches': niches.map((n) => n.toJson()).toList(growable: false),
      'top_tags': topTags.map((t) => t.toJson()).toList(growable: false),
      'stats': stats.toJson(),
    };
  }

  factory CachedReaderSnapshot.fromJson(Map<String, dynamic> json) {
    return CachedReaderSnapshot(
      cachedAt:
          DateTime.tryParse((json['cached_at'] as String?) ?? '') ??
          DateTime.now().toUtc(),
      entries: _mapList(json['entries'], EntryItem.fromJson),
      subscriptions: _mapList(json['subscriptions'], SubscriptionItem.fromJson),
      niches: _mapList(json['niches'], NicheSummary.fromJson),
      topTags: _mapList(json['top_tags'], TagCountItem.fromJson),
      stats: json['stats'] is Map<String, dynamic>
          ? EntryStats.fromJson(json['stats'] as Map<String, dynamic>)
          : const EntryStats(),
    );
  }
}

/// Cached Smart Dashboards snapshot for offline viewing.
class CachedDashboardsSnapshot {
  const CachedDashboardsSnapshot({
    required this.dashboards,
    required this.snapshotsByDashboard,
    required this.cachedAt,
  });

  final List<DashboardItem> dashboards;
  final Map<String, List<DashboardSnapshotItem>> snapshotsByDashboard;
  final DateTime cachedAt;

  Map<String, dynamic> toJson() {
    final encodedSnapshots = <String, dynamic>{
      for (final entry in snapshotsByDashboard.entries)
        entry.key: entry.value.map((s) => s.toJson()).toList(growable: false),
    };
    return <String, dynamic>{
      'cached_at': cachedAt.toIso8601String(),
      'dashboards': dashboards.map((d) => d.toJson()).toList(growable: false),
      'snapshots_by_dashboard': encodedSnapshots,
    };
  }

  factory CachedDashboardsSnapshot.fromJson(Map<String, dynamic> json) {
    final rawSnaps = json['snapshots_by_dashboard'];
    final snapsMap = <String, List<DashboardSnapshotItem>>{};
    if (rawSnaps is Map<String, dynamic>) {
      for (final entry in rawSnaps.entries) {
        snapsMap[entry.key] = _mapList(
          entry.value,
          DashboardSnapshotItem.fromJson,
        );
      }
    }
    return CachedDashboardsSnapshot(
      cachedAt:
          DateTime.tryParse((json['cached_at'] as String?) ?? '') ??
          DateTime.now().toUtc(),
      dashboards: _mapList(json['dashboards'], DashboardItem.fromJson),
      snapshotsByDashboard: snapsMap,
    );
  }
}

/// Local offline cache store abstraction.
abstract interface class OfflineCacheStore {
  Future<CachedReaderSnapshot?> readReaderSnapshot();
  Future<void> saveReaderSnapshot(CachedReaderSnapshot snapshot);
  Future<EntryItem?> readCachedEntry(String entryId);

  Future<CachedDashboardsSnapshot?> readDashboardsSnapshot();
  Future<void> saveDashboardsSnapshot(CachedDashboardsSnapshot snapshot);

  Future<List<PendingEntryMutation>> readPendingMutations();
  Future<void> savePendingMutations(List<PendingEntryMutation> mutations);

  Future<void> clearAll();
}

/// Atomic JSON file-backed implementation of [OfflineCacheStore] stored under
/// the app's private application support directory.
class FileOfflineCacheStore implements OfflineCacheStore {
  FileOfflineCacheStore({Future<Directory> Function()? baseDirectoryProvider})
    : _baseDirectoryProvider =
          baseDirectoryProvider ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _baseDirectoryProvider;

  static const String _dirName = 'ulakrss_cache';
  static const String _readerFile = 'reader.json';
  static const String _dashboardsFile = 'dashboards.json';
  static const String _mutationsFile = 'pending_mutations.json';

  Future<Directory?> _cacheDir({bool create = false}) async {
    try {
      final base = await _baseDirectoryProvider();
      final dir = Directory('${base.path}/$_dirName');
      if (create && !await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir;
    } on MissingPluginException {
      return null;
    } on FileSystemException {
      return null;
    }
  }

  Future<Object?> _readJson(String fileName) async {
    final dir = await _cacheDir();
    if (dir == null) return null;
    try {
      final file = File('${dir.path}/$fileName');
      if (!await file.exists()) return null;
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return null;
      return jsonDecode(raw);
    } on MissingPluginException {
      return null;
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  Future<void> _writeJson(String fileName, Object payload) async {
    final dir = await _cacheDir(create: true);
    if (dir == null) return;
    try {
      final target = File('${dir.path}/$fileName');
      final temp = File('${dir.path}/$fileName.tmp');
      await temp.writeAsString(jsonEncode(payload), flush: true);
      await temp.rename(target.path);
    } on MissingPluginException {
      // Ignore in headless environments without path_provider.
    } on FileSystemException {
      // Ignore transient disk write errors.
    }
  }

  @override
  Future<CachedReaderSnapshot?> readReaderSnapshot() async {
    final decoded = await _readJson(_readerFile);
    if (decoded is! Map<String, dynamic>) return null;
    try {
      return CachedReaderSnapshot.fromJson(decoded);
    } on Object {
      return null;
    }
  }

  @override
  Future<void> saveReaderSnapshot(CachedReaderSnapshot snapshot) async {
    await _writeJson(_readerFile, snapshot.toJson());
  }

  @override
  Future<EntryItem?> readCachedEntry(String entryId) async {
    final snapshot = await readReaderSnapshot();
    if (snapshot == null) return null;
    for (final entry in snapshot.entries) {
      if (entry.id == entryId) return entry;
    }
    return null;
  }

  @override
  Future<CachedDashboardsSnapshot?> readDashboardsSnapshot() async {
    final decoded = await _readJson(_dashboardsFile);
    if (decoded is! Map<String, dynamic>) return null;
    try {
      return CachedDashboardsSnapshot.fromJson(decoded);
    } on Object {
      return null;
    }
  }

  @override
  Future<void> saveDashboardsSnapshot(CachedDashboardsSnapshot snapshot) async {
    await _writeJson(_dashboardsFile, snapshot.toJson());
  }

  @override
  Future<List<PendingEntryMutation>> readPendingMutations() async {
    final decoded = await _readJson(_mutationsFile);
    if (decoded is! List<dynamic>) return const <PendingEntryMutation>[];
    try {
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(PendingEntryMutation.fromJson)
          .toList(growable: false);
    } on Object {
      return const <PendingEntryMutation>[];
    }
  }

  @override
  Future<void> savePendingMutations(
    List<PendingEntryMutation> mutations,
  ) async {
    await _writeJson(
      _mutationsFile,
      mutations.map((m) => m.toJson()).toList(growable: false),
    );
  }

  @override
  Future<void> clearAll() async {
    final dir = await _cacheDir();
    if (dir == null) return;
    try {
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } on MissingPluginException {
      // Ignore in headless environments.
    } on FileSystemException {
      // Ignore cleanup errors.
    }
  }
}

/// Deterministic in-memory implementation of [OfflineCacheStore] for tests.
class InMemoryOfflineCacheStore implements OfflineCacheStore {
  InMemoryOfflineCacheStore({
    this.readerSnapshot,
    this.dashboardsSnapshot,
    List<PendingEntryMutation>? pendingMutations,
  }) : pendingMutations = List<PendingEntryMutation>.from(
         pendingMutations ?? const <PendingEntryMutation>[],
       );

  CachedReaderSnapshot? readerSnapshot;
  CachedDashboardsSnapshot? dashboardsSnapshot;
  List<PendingEntryMutation> pendingMutations;

  @override
  Future<CachedReaderSnapshot?> readReaderSnapshot() async => readerSnapshot;

  @override
  Future<void> saveReaderSnapshot(CachedReaderSnapshot snapshot) async {
    readerSnapshot = snapshot;
  }

  @override
  Future<EntryItem?> readCachedEntry(String entryId) async {
    final snap = readerSnapshot;
    if (snap == null) return null;
    for (final entry in snap.entries) {
      if (entry.id == entryId) return entry;
    }
    return null;
  }

  @override
  Future<CachedDashboardsSnapshot?> readDashboardsSnapshot() async =>
      dashboardsSnapshot;

  @override
  Future<void> saveDashboardsSnapshot(CachedDashboardsSnapshot snapshot) async {
    dashboardsSnapshot = snapshot;
  }

  @override
  Future<List<PendingEntryMutation>> readPendingMutations() async =>
      List<PendingEntryMutation>.unmodifiable(pendingMutations);

  @override
  Future<void> savePendingMutations(
    List<PendingEntryMutation> mutations,
  ) async {
    pendingMutations = List<PendingEntryMutation>.from(mutations);
  }

  @override
  Future<void> clearAll() async {
    readerSnapshot = null;
    dashboardsSnapshot = null;
    pendingMutations = <PendingEntryMutation>[];
  }
}

final offlineCacheStoreProvider = Provider<OfflineCacheStore>(
  (ref) => FileOfflineCacheStore(),
);

List<T> _mapList<T>(
  Object? raw,
  T Function(Map<String, dynamic> json) parser,
) {
  if (raw is! List<dynamic>) return <T>[];
  return raw.whereType<Map<String, dynamic>>().map(parser).toList();
}
