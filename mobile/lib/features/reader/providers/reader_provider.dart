import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ulakrss/core/network/api_client.dart';
import 'package:ulakrss/core/storage/offline_cache.dart';
import 'package:ulakrss/features/auth/providers/auth_provider.dart';
import 'package:ulakrss/features/reader/data/reader_repository.dart';
import 'package:ulakrss/features/reader/models/reader_models.dart';

class ReaderState {
  const ReaderState({
    this.entries = const <EntryItem>[],
    this.nextCursor,
    this.hasMore = false,
    this.subscriptions = const <SubscriptionItem>[],
    this.niches = const <NicheSummary>[],
    this.topTags = const <TagCountItem>[],
    this.stats = const EntryStats(),
    this.feedId,
    this.nicheId,
    this.category,
    this.selectedTags = const <String>[],
    this.unreadOnly = false,
    this.starredOnly = false,
    this.searchQuery = '',
    this.isLoading = false,
    this.isLoadingMore = false,
    this.isOffline = false,
    this.cachedAt,
    this.pendingSyncCount = 0,
    this.errorMessage,
    this.noticeMessage,
  });

  final List<EntryItem> entries;
  final String? nextCursor;
  final bool hasMore;
  final List<SubscriptionItem> subscriptions;
  final List<NicheSummary> niches;
  final List<TagCountItem> topTags;
  final EntryStats stats;
  final String? feedId;
  final String? nicheId;
  final String? category;
  final List<String> selectedTags;
  final bool unreadOnly;
  final bool starredOnly;
  final String searchQuery;
  final bool isLoading;
  final bool isLoadingMore;
  final bool isOffline;
  final DateTime? cachedAt;
  final int pendingSyncCount;
  final String? errorMessage;
  final String? noticeMessage;

  List<String> get availableCategories {
    final cats = <String>{};
    for (final s in subscriptions) {
      final c = s.category?.trim();
      if (c != null && c.isNotEmpty) {
        cats.add(c);
      }
    }
    final sorted = cats.toList()..sort((a, b) => a.compareTo(b));
    return sorted;
  }

  List<FeedSummary> get sharedNicheFeeds {
    final subFeedIds = subscriptions.map((s) => s.feedId).toSet();
    final map = <String, FeedSummary>{};
    for (final niche in niches) {
      if (niche.isOwner) continue;
      for (final f in niche.resolvedFeeds) {
        if (!subFeedIds.contains(f.id)) {
          map[f.id] = f;
        }
      }
    }
    return map.values.toList()
      ..sort((a, b) => a.displayTitle.compareTo(b.displayTitle));
  }

  String? feedLabel(String? id) {
    if (id == null) return null;
    for (final s in subscriptions) {
      if (s.feedId == id) return s.displayTitle;
    }
    for (final f in sharedNicheFeeds) {
      if (f.id == id) return f.displayTitle;
    }
    return null;
  }

  String? nicheLabel(String? id) {
    if (id == null) return null;
    for (final n in niches) {
      if (n.id == id) return n.name;
    }
    return null;
  }

  bool get hasActiveFilters =>
      feedId != null ||
      nicheId != null ||
      category != null ||
      selectedTags.isNotEmpty ||
      unreadOnly ||
      starredOnly ||
      searchQuery.trim().isNotEmpty;

  static const Object _unset = Object();

  ReaderState copyWith({
    List<EntryItem>? entries,
    Object? nextCursor = _unset,
    bool? hasMore,
    List<SubscriptionItem>? subscriptions,
    List<NicheSummary>? niches,
    List<TagCountItem>? topTags,
    EntryStats? stats,
    Object? feedId = _unset,
    Object? nicheId = _unset,
    Object? category = _unset,
    List<String>? selectedTags,
    bool? unreadOnly,
    bool? starredOnly,
    String? searchQuery,
    bool? isLoading,
    bool? isLoadingMore,
    bool? isOffline,
    Object? cachedAt = _unset,
    int? pendingSyncCount,
    Object? errorMessage = _unset,
    Object? noticeMessage = _unset,
  }) {
    return ReaderState(
      entries: entries ?? this.entries,
      nextCursor: identical(nextCursor, _unset)
          ? this.nextCursor
          : nextCursor as String?,
      hasMore: hasMore ?? this.hasMore,
      subscriptions: subscriptions ?? this.subscriptions,
      niches: niches ?? this.niches,
      topTags: topTags ?? this.topTags,
      stats: stats ?? this.stats,
      feedId: identical(feedId, _unset) ? this.feedId : feedId as String?,
      nicheId: identical(nicheId, _unset) ? this.nicheId : nicheId as String?,
      category: identical(category, _unset)
          ? this.category
          : category as String?,
      selectedTags: selectedTags ?? this.selectedTags,
      unreadOnly: unreadOnly ?? this.unreadOnly,
      starredOnly: starredOnly ?? this.starredOnly,
      searchQuery: searchQuery ?? this.searchQuery,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      isOffline: isOffline ?? this.isOffline,
      cachedAt: identical(cachedAt, _unset)
          ? this.cachedAt
          : cachedAt as DateTime?,
      pendingSyncCount: pendingSyncCount ?? this.pendingSyncCount,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
      noticeMessage: identical(noticeMessage, _unset)
          ? this.noticeMessage
          : noticeMessage as String?,
    );
  }
}

final readerRepositoryProvider = Provider<ReaderRepository>(
  (ref) => ReaderRepository(ref.read(apiDioProvider)),
);

class ReaderController extends Notifier<ReaderState> {
  @override
  ReaderState build() {
    Future<void>.microtask(refreshAll);
    return const ReaderState(isLoading: true);
  }

  static const int _maxCachedEntries = 100;

  Future<int> _flushPendingMutations() async {
    final cache = ref.read(offlineCacheStoreProvider);
    final pending = await cache.readPendingMutations();
    if (pending.isEmpty) return 0;

    final repo = ref.read(readerRepositoryProvider);
    final remaining = <PendingEntryMutation>[];
    var synced = 0;

    for (final mutation in pending) {
      try {
        await repo.updateEntryState(
          mutation.entryId,
          isRead: mutation.isRead,
          isStarred: mutation.isStarred,
        );
        synced += 1;
      } on ApiException catch (err) {
        if (err.isNetworkError) {
          remaining.add(mutation);
        }
        // Drop non-network failures (e.g. deleted entry / 404).
      }
    }

    await cache.savePendingMutations(remaining);
    if (synced > 0 && remaining.isEmpty && ref.mounted) {
      state = state.copyWith(
        noticeMessage:
            'Synced $synced offline ${synced == 1 ? "change" : "changes"}.',
      );
    }
    return remaining.length;
  }

  List<EntryItem> _overlayMutations(
    List<EntryItem> items,
    List<PendingEntryMutation> mutations,
  ) {
    if (mutations.isEmpty) return items;
    final byId = <String, PendingEntryMutation>{
      for (final m in mutations) m.entryId: m,
    };
    return items
        .map((entry) {
          final m = byId[entry.id];
          if (m == null) return entry;
          return entry.copyWith(
            isRead: m.isRead ?? entry.isRead,
            isStarred: m.isStarred ?? entry.isStarred,
          );
        })
        .toList(growable: false);
  }

  List<EntryItem> _filterOfflineEntries(CachedReaderSnapshot snapshot) {
    Set<String>? allowedFeedIds;
    if (state.feedId != null) {
      allowedFeedIds = <String>{state.feedId!};
    }
    if (state.nicheId != null) {
      final niche = snapshot.niches
          .where((n) => n.id == state.nicheId)
          .firstOrNull;
      final nicheFeedIds = niche == null
          ? <String>{}
          : niche.resolvedFeeds.map((f) => f.id).toSet();
      allowedFeedIds = allowedFeedIds == null
          ? nicheFeedIds
          : allowedFeedIds.intersection(nicheFeedIds);
    }
    if (state.category != null) {
      final catFeedIds = snapshot.subscriptions
          .where(
            (s) =>
                s.category?.trim().toLowerCase() ==
                state.category!.trim().toLowerCase(),
          )
          .map((s) => s.feedId)
          .toSet();
      allowedFeedIds = allowedFeedIds == null
          ? catFeedIds
          : allowedFeedIds.intersection(catFeedIds);
    }

    final query = state.searchQuery.trim().toLowerCase();
    final requiredTags = state.selectedTags
        .map((t) => t.trim().toLowerCase())
        .where((t) => t.isNotEmpty)
        .toSet();

    return snapshot.entries
        .where((entry) {
          if (allowedFeedIds != null && !allowedFeedIds.contains(entry.feedId)) {
            return false;
          }
          if (state.unreadOnly && entry.isRead) return false;
          if (state.starredOnly && !entry.isStarred) return false;
          if (requiredTags.isNotEmpty) {
            final entryTags = entry.tags.map((t) => t.toLowerCase()).toSet();
            if (!requiredTags.every(entryTags.contains)) return false;
          }
          if (query.isNotEmpty) {
            final haystack =
                '${entry.title} ${entry.contentText} ${entry.feedTitle ?? ''} ${entry.tags.join(' ')}'
                    .toLowerCase();
            if (!haystack.contains(query)) return false;
          }
          return true;
        })
        .toList(growable: false);
  }

  Future<bool> _applyOfflineFallback({String? fallbackError}) async {
    final cache = ref.read(offlineCacheStoreProvider);
    final snapshot = await cache.readReaderSnapshot();
    final pending = await cache.readPendingMutations();
    if (!ref.mounted) return false;

    if (snapshot == null) {
      state = state.copyWith(
        isLoading: false,
        isOffline: true,
        pendingSyncCount: pending.length,
        errorMessage: fallbackError,
      );
      return false;
    }

    final filtered = _overlayMutations(
      _filterOfflineEntries(snapshot),
      pending,
    );
    state = state.copyWith(
      subscriptions: snapshot.subscriptions,
      niches: snapshot.niches,
      topTags: snapshot.topTags,
      stats: snapshot.stats,
      entries: filtered,
      nextCursor: null,
      hasMore: false,
      isLoading: false,
      isOffline: true,
      cachedAt: snapshot.cachedAt,
      pendingSyncCount: pending.length,
      errorMessage: null,
    );
    return true;
  }

  Future<void> _queueOfflineMutation(
    String entryId, {
    bool? isRead,
    bool? isStarred,
  }) async {
    final cache = ref.read(offlineCacheStoreProvider);
    final current = List<PendingEntryMutation>.from(
      await cache.readPendingMutations(),
    );
    final idx = current.indexWhere((m) => m.entryId == entryId);
    if (idx >= 0) {
      current[idx] = current[idx].merge(isRead: isRead, isStarred: isStarred);
    } else {
      current.add(
        PendingEntryMutation(
          entryId: entryId,
          isRead: isRead,
          isStarred: isStarred,
          updatedAt: DateTime.now().toUtc(),
        ),
      );
    }
    await cache.savePendingMutations(current);

    final snapshot = await cache.readReaderSnapshot();
    if (snapshot != null) {
      final updatedEntries = snapshot.entries
          .map(
            (e) => e.id == entryId
                ? e.copyWith(
                    isRead: isRead ?? e.isRead,
                    isStarred: isStarred ?? e.isStarred,
                  )
                : e,
          )
          .toList(growable: false);
      await cache.saveReaderSnapshot(
        CachedReaderSnapshot(
          entries: updatedEntries,
          subscriptions: snapshot.subscriptions,
          niches: snapshot.niches,
          topTags: snapshot.topTags,
          stats: snapshot.stats,
          cachedAt: snapshot.cachedAt,
        ),
      );
    }

    if (ref.mounted) {
      state = state.copyWith(
        isOffline: true,
        pendingSyncCount: current.length,
        noticeMessage: 'Saved offline — will sync when online.',
      );
    }
  }

  Future<void> refreshAll() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    final repo = ref.read(readerRepositoryProvider);
    final pendingCount = await _flushPendingMutations();
    if (!ref.mounted) return;
    try {
      final results = await Future.wait<Object>(<Future<Object>>[
        repo.listSubscriptions(),
        repo.listNiches(),
        repo.listEntryTags(limit: 150),
        repo.getEntryStats(),
        repo.listEntries(
          limit: 25,
          feedId: state.feedId,
          nicheId: state.nicheId,
          category: state.category,
          tags: state.selectedTags,
          unreadOnly: state.unreadOnly,
          starredOnly: state.starredOnly,
          query: state.searchQuery,
        ),
      ]);
      if (!ref.mounted) return;

      final subscriptions = results[0] as List<SubscriptionItem>;
      final niches = results[1] as List<NicheSummary>;
      final topTags = results[2] as List<TagCountItem>;
      final stats = results[3] as EntryStats;
      final page = results[4] as CursorPageResult<EntryItem>;

      state = state.copyWith(
        subscriptions: subscriptions,
        niches: niches,
        topTags: topTags,
        stats: stats,
        entries: page.items,
        nextCursor: page.nextCursor,
        hasMore: page.hasMore,
        isLoading: false,
        isOffline: false,
        cachedAt: null,
        pendingSyncCount: pendingCount,
      );

      if (!state.hasActiveFilters) {
        await ref.read(offlineCacheStoreProvider).saveReaderSnapshot(
          CachedReaderSnapshot(
            entries: page.items.take(_maxCachedEntries).toList(growable: false),
            subscriptions: subscriptions,
            niches: niches,
            topTags: topTags,
            stats: stats,
            cachedAt: DateTime.now().toUtc(),
          ),
        );
      }
    } on ApiException catch (err) {
      if (!ref.mounted) return;
      if (err.isNetworkError) {
        await _applyOfflineFallback(fallbackError: err.message);
        return;
      }
      state = state.copyWith(
        isLoading: false,
        pendingSyncCount: pendingCount,
        errorMessage: err.message,
      );
    }
  }

  Future<void> reloadEntries() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    final repo = ref.read(readerRepositoryProvider);
    try {
      final page = await repo.listEntries(
        limit: 25,
        feedId: state.feedId,
        nicheId: state.nicheId,
        category: state.category,
        tags: state.selectedTags,
        unreadOnly: state.unreadOnly,
        starredOnly: state.starredOnly,
        query: state.searchQuery,
      );
      if (!ref.mounted) return;
      state = state.copyWith(
        entries: page.items,
        nextCursor: page.nextCursor,
        hasMore: page.hasMore,
        isLoading: false,
        isOffline: false,
        cachedAt: null,
      );
      // Refresh facets quietly.
      try {
        final tags = await repo.listEntryTags(limit: 150);
        if (ref.mounted) {
          state = state.copyWith(topTags: tags);
        }
      } on ApiException {
        // Non-critical tag count refresh.
      }
    } on ApiException catch (err) {
      if (!ref.mounted) return;
      if (err.isNetworkError) {
        await _applyOfflineFallback(fallbackError: err.message);
        return;
      }
      state = state.copyWith(isLoading: false, errorMessage: err.message);
    }
  }

  Future<void> loadMore() async {
    if (state.isLoading || state.isLoadingMore || !state.hasMore) return;
    final cursor = state.nextCursor;
    if (cursor == null || cursor.isEmpty) return;

    state = state.copyWith(isLoadingMore: true);
    try {
      final page = await ref.read(readerRepositoryProvider).listEntries(
        limit: 25,
        cursor: cursor,
        feedId: state.feedId,
        nicheId: state.nicheId,
        category: state.category,
        tags: state.selectedTags,
        unreadOnly: state.unreadOnly,
        starredOnly: state.starredOnly,
        query: state.searchQuery,
      );
      if (!ref.mounted) return;
      final existingIds = state.entries.map((e) => e.id).toSet();
      final appended = <EntryItem>[
        ...state.entries,
        ...page.items.where((item) => !existingIds.contains(item.id)),
      ];
      state = state.copyWith(
        entries: appended,
        nextCursor: page.nextCursor,
        hasMore: page.hasMore,
        isLoadingMore: false,
      );
    } on ApiException catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(isLoadingMore: false, errorMessage: err.message);
    }
  }

  Future<void> setSearchQuery(String query) async {
    final cleaned = query.trim();
    if (cleaned == state.searchQuery) return;
    state = state.copyWith(searchQuery: cleaned);
    await reloadEntries();
  }

  Future<void> toggleUnreadOnly() async {
    state = state.copyWith(unreadOnly: !state.unreadOnly);
    await reloadEntries();
  }

  Future<void> toggleStarredOnly() async {
    state = state.copyWith(starredOnly: !state.starredOnly);
    await reloadEntries();
  }

  Future<void> applyScope({
    String? feedId,
    String? nicheId,
    String? category,
  }) async {
    state = state.copyWith(
      feedId: feedId,
      nicheId: nicheId,
      category: category,
    );
    await reloadEntries();
  }

  Future<void> clearScopeField({
    bool feed = false,
    bool niche = false,
    bool category = false,
  }) async {
    state = state.copyWith(
      feedId: feed ? null : state.feedId,
      nicheId: niche ? null : state.nicheId,
      category: category ? null : state.category,
    );
    await reloadEntries();
  }

  Future<void> toggleTag(String tag) async {
    final normalized = tag.trim().toLowerCase();
    final next = List<String>.from(state.selectedTags);
    if (next.contains(normalized)) {
      next.remove(normalized);
    } else {
      next.add(normalized);
    }
    state = state.copyWith(selectedTags: next);
    await reloadEntries();
  }

  Future<void> setSelectedTags(List<String> tags) async {
    state = state.copyWith(
      selectedTags: tags.map((t) => t.trim().toLowerCase()).toList(),
    );
    await reloadEntries();
  }

  Future<void> clearAllFilters() async {
    state = state.copyWith(
      feedId: null,
      nicheId: null,
      category: null,
      selectedTags: const <String>[],
      unreadOnly: false,
      starredOnly: false,
      searchQuery: '',
    );
    await reloadEntries();
  }

  Future<void> toggleRead(String entryId, {bool? value}) async {
    final index = state.entries.indexWhere((e) => e.id == entryId);
    final current = index >= 0 ? state.entries[index] : null;
    final nextValue = value ?? !(current?.isRead ?? false);

    if (current != null && current.isRead == nextValue) {
      return;
    }

    final previousEntries = state.entries;
    if (index >= 0) {
      final updated = List<EntryItem>.from(state.entries);
      updated[index] = current!.copyWith(isRead: nextValue);
      state = state.copyWith(entries: updated);
    }

    try {
      await ref
          .read(readerRepositoryProvider)
          .updateEntryState(entryId, isRead: nextValue);
      await _refreshStatsQuietly();
    } on ApiException catch (err) {
      if (!ref.mounted) return;
      if (err.isNetworkError) {
        await _queueOfflineMutation(entryId, isRead: nextValue);
        return;
      }
      state = state.copyWith(entries: previousEntries, errorMessage: err.message);
    }
  }

  Future<void> toggleStar(String entryId, {bool? value}) async {
    final index = state.entries.indexWhere((e) => e.id == entryId);
    final current = index >= 0 ? state.entries[index] : null;
    final nextValue = value ?? !(current?.isStarred ?? false);

    if (current != null && current.isStarred == nextValue) {
      return;
    }

    final previousEntries = state.entries;
    if (index >= 0) {
      final updated = List<EntryItem>.from(state.entries);
      updated[index] = current!.copyWith(isStarred: nextValue);
      state = state.copyWith(entries: updated);
    }

    try {
      await ref
          .read(readerRepositoryProvider)
          .updateEntryState(entryId, isStarred: nextValue);
      await _refreshStatsQuietly();
    } on ApiException catch (err) {
      if (!ref.mounted) return;
      if (err.isNetworkError) {
        await _queueOfflineMutation(entryId, isStarred: nextValue);
        return;
      }
      state = state.copyWith(entries: previousEntries, errorMessage: err.message);
    }
  }

  Future<void> markAllRead() async {
    try {
      final count = await ref.read(readerRepositoryProvider).bulkMarkRead(
        feedId: state.feedId,
        nicheId: state.nicheId,
        category: state.category,
      );
      if (!ref.mounted) return;
      state = state.copyWith(
        noticeMessage: count == 0
            ? 'All matching entries are already read.'
            : 'Marked $count ${count == 1 ? "entry" : "entries"} as read.',
      );
      await reloadEntries();
      await _refreshStatsQuietly();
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

  Future<void> _refreshStatsQuietly() async {
    try {
      final stats = await ref.read(readerRepositoryProvider).getEntryStats();
      if (ref.mounted) {
        state = state.copyWith(stats: stats);
      }
    } on ApiException {
      // Non-critical stat sync.
    }
  }
}

final readerControllerProvider =
    NotifierProvider<ReaderController, ReaderState>(ReaderController.new);
