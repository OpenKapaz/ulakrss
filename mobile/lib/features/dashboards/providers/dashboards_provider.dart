import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ulakrss/core/network/api_client.dart';
import 'package:ulakrss/core/storage/offline_cache.dart';
import 'package:ulakrss/features/auth/providers/auth_provider.dart';
import 'package:ulakrss/features/dashboards/data/dashboards_repository.dart';
import 'package:ulakrss/features/dashboards/models/dashboard_models.dart';

class DashboardsState {
  const DashboardsState({
    this.dashboards = const <DashboardItem>[],
    this.selectedDashboardId,
    this.snapshotsByDashboard = const <String, List<DashboardSnapshotItem>>{},
    this.selectedSnapshotIdByDashboard = const <String, String>{},
    this.activeJobsByDashboard = const <String, ActiveDashboardJob>{},
    this.isLoading = false,
    this.isLoadingSnapshots = false,
    this.isSaving = false,
    this.isOffline = false,
    this.cachedAt,
    this.errorMessage,
    this.noticeMessage,
  });

  final List<DashboardItem> dashboards;
  final String? selectedDashboardId;
  final Map<String, List<DashboardSnapshotItem>> snapshotsByDashboard;
  final Map<String, String> selectedSnapshotIdByDashboard;
  final Map<String, ActiveDashboardJob> activeJobsByDashboard;
  final bool isLoading;
  final bool isLoadingSnapshots;
  final bool isSaving;
  final bool isOffline;
  final DateTime? cachedAt;
  final String? errorMessage;
  final String? noticeMessage;

  DashboardItem? get selectedDashboard {
    if (dashboards.isEmpty) return null;
    if (selectedDashboardId != null) {
      for (final d in dashboards) {
        if (d.id == selectedDashboardId) return d;
      }
    }
    for (final d in dashboards) {
      if (d.isDefaultLanding) return d;
    }
    return dashboards.first;
  }

  List<DashboardSnapshotItem> snapshotsFor(String dashboardId) =>
      snapshotsByDashboard[dashboardId] ?? const <DashboardSnapshotItem>[];

  DashboardSnapshotItem? selectedSnapshotFor(String dashboardId) {
    final snaps = snapshotsFor(dashboardId);
    if (snaps.isEmpty) return null;
    final selectedId = selectedSnapshotIdByDashboard[dashboardId];
    if (selectedId != null) {
      for (final s in snaps) {
        if (s.id == selectedId) return s;
      }
    }
    return preferredSnapshot(snaps);
  }

  /// Prefers the latest completed snapshot so failed/cancelled refreshes do
  /// not hide a valid historical digest by default.
  static DashboardSnapshotItem? preferredSnapshot(
    List<DashboardSnapshotItem> snaps,
  ) {
    if (snaps.isEmpty) return null;
    for (final s in snaps) {
      if (s.isCompleted) return s;
    }
    return snaps.first;
  }

  static const Object _unset = Object();

  DashboardsState copyWith({
    List<DashboardItem>? dashboards,
    Object? selectedDashboardId = _unset,
    Map<String, List<DashboardSnapshotItem>>? snapshotsByDashboard,
    Map<String, String>? selectedSnapshotIdByDashboard,
    Map<String, ActiveDashboardJob>? activeJobsByDashboard,
    bool? isLoading,
    bool? isLoadingSnapshots,
    bool? isSaving,
    bool? isOffline,
    Object? cachedAt = _unset,
    Object? errorMessage = _unset,
    Object? noticeMessage = _unset,
  }) {
    return DashboardsState(
      dashboards: dashboards ?? this.dashboards,
      selectedDashboardId: identical(selectedDashboardId, _unset)
          ? this.selectedDashboardId
          : selectedDashboardId as String?,
      snapshotsByDashboard: snapshotsByDashboard ?? this.snapshotsByDashboard,
      selectedSnapshotIdByDashboard:
          selectedSnapshotIdByDashboard ?? this.selectedSnapshotIdByDashboard,
      activeJobsByDashboard:
          activeJobsByDashboard ?? this.activeJobsByDashboard,
      isLoading: isLoading ?? this.isLoading,
      isLoadingSnapshots: isLoadingSnapshots ?? this.isLoadingSnapshots,
      isSaving: isSaving ?? this.isSaving,
      isOffline: isOffline ?? this.isOffline,
      cachedAt: identical(cachedAt, _unset)
          ? this.cachedAt
          : cachedAt as DateTime?,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
      noticeMessage: identical(noticeMessage, _unset)
          ? this.noticeMessage
          : noticeMessage as String?,
    );
  }
}

final dashboardsRepositoryProvider = Provider<DashboardsRepository>(
  (ref) => DashboardsRepository(ref.read(apiDioProvider)),
);

class DashboardsController extends Notifier<DashboardsState> {
  final Map<String, CancelToken> _streamTokens = <String, CancelToken>{};

  @override
  DashboardsState build() {
    ref.onDispose(() {
      for (final token in _streamTokens.values) {
        token.cancel('disposed');
      }
      _streamTokens.clear();
    });
    Future<void>.microtask(loadDashboards);
    return const DashboardsState(isLoading: true);
  }

  Future<void> _persistDashboardsCache() async {
    await ref.read(offlineCacheStoreProvider).saveDashboardsSnapshot(
      CachedDashboardsSnapshot(
        dashboards: state.dashboards,
        snapshotsByDashboard: state.snapshotsByDashboard,
        cachedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> _applyDashboardsOfflineFallback({String? fallbackError}) async {
    final cached = await ref
        .read(offlineCacheStoreProvider)
        .readDashboardsSnapshot();
    if (!ref.mounted) return;
    if (cached == null || cached.dashboards.isEmpty) {
      state = state.copyWith(
        isLoading: false,
        isLoadingSnapshots: false,
        isOffline: true,
        errorMessage: fallbackError,
      );
      return;
    }

    String? selectedId = state.selectedDashboardId;
    if (selectedId == null ||
        !cached.dashboards.any((d) => d.id == selectedId)) {
      final defaultDash = cached.dashboards
          .where((d) => d.isDefaultLanding)
          .firstOrNull;
      selectedId = defaultDash?.id ?? cached.dashboards.first.id;
    }

    final nextSelected = Map<String, String>.from(
      state.selectedSnapshotIdByDashboard,
    );
    for (final entry in cached.snapshotsByDashboard.entries) {
      if (entry.value.isNotEmpty && !nextSelected.containsKey(entry.key)) {
        final preferred = DashboardsState.preferredSnapshot(entry.value);
        if (preferred != null) {
          nextSelected[entry.key] = preferred.id;
        }
      }
    }

    state = state.copyWith(
      dashboards: cached.dashboards,
      selectedDashboardId: selectedId,
      snapshotsByDashboard: cached.snapshotsByDashboard,
      selectedSnapshotIdByDashboard: nextSelected,
      isLoading: false,
      isLoadingSnapshots: false,
      isOffline: true,
      cachedAt: cached.cachedAt,
      errorMessage: null,
    );
  }

  Future<void> loadDashboards() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    final repo = ref.read(dashboardsRepositoryProvider);

    try {
      final results = await Future.wait<Object>(<Future<Object>>[
        repo.listDashboards(),
        repo.fetchActiveDashboardJobs(),
      ]);
      if (!ref.mounted) return;

      final dashboards = results[0] as List<DashboardItem>;
      final hydratedJobs = results[1] as Map<String, ActiveDashboardJob>;

      String? selectedId = state.selectedDashboardId;
      if (selectedId == null || !dashboards.any((d) => d.id == selectedId)) {
        final defaultDash = dashboards
            .where((d) => d.isDefaultLanding)
            .firstOrNull;
        selectedId = defaultDash?.id ?? dashboards.firstOrNull?.id;
      }

      final mergedJobs = <String, ActiveDashboardJob>{
        ...hydratedJobs,
        ...state.activeJobsByDashboard,
      };

      state = state.copyWith(
        dashboards: dashboards,
        selectedDashboardId: selectedId,
        activeJobsByDashboard: mergedJobs,
        isLoading: false,
        isOffline: false,
        cachedAt: null,
      );
      await _persistDashboardsCache();

      // Re-attach SSE streams for any active jobs discovered on boot.
      for (final entry in hydratedJobs.entries) {
        if (!_streamTokens.containsKey(entry.key)) {
          unawaited(_watchSnapshotStream(entry.key, entry.value.snapshotId));
        }
      }

      if (selectedId != null) {
        await loadSnapshots(selectedId);
      }
    } on ApiException catch (err) {
      if (!ref.mounted) return;
      if (err.isNetworkError) {
        await _applyDashboardsOfflineFallback(fallbackError: err.message);
        return;
      }
      state = state.copyWith(isLoading: false, errorMessage: err.message);
    }
  }

  Future<void> selectDashboard(String dashboardId) async {
    if (state.selectedDashboardId == dashboardId) return;
    state = state.copyWith(selectedDashboardId: dashboardId, errorMessage: null);
    await loadSnapshots(dashboardId);
  }

  void selectSnapshot(String dashboardId, String snapshotId) {
    final next = Map<String, String>.from(state.selectedSnapshotIdByDashboard)
      ..[dashboardId] = snapshotId;
    state = state.copyWith(selectedSnapshotIdByDashboard: next);
  }

  Future<void> loadSnapshots(String dashboardId) async {
    state = state.copyWith(isLoadingSnapshots: true);
    try {
      final snaps = await ref
          .read(dashboardsRepositoryProvider)
          .listSnapshots(dashboardId);
      if (!ref.mounted) return;

      final nextMap = Map<String, List<DashboardSnapshotItem>>.from(
        state.snapshotsByDashboard,
      )..[dashboardId] = snaps;

      final nextSelected = Map<String, String>.from(
        state.selectedSnapshotIdByDashboard,
      );
      final currentSelected = nextSelected[dashboardId];
      if (snaps.isNotEmpty &&
          (currentSelected == null ||
              !snaps.any((s) => s.id == currentSelected))) {
        final preferred = DashboardsState.preferredSnapshot(snaps);
        if (preferred != null) {
          nextSelected[dashboardId] = preferred.id;
        }
      }

      state = state.copyWith(
        snapshotsByDashboard: nextMap,
        selectedSnapshotIdByDashboard: nextSelected,
        isLoadingSnapshots: false,
        isOffline: false,
        cachedAt: null,
      );
      await _persistDashboardsCache();
    } on ApiException catch (err) {
      if (!ref.mounted) return;
      if (err.isNetworkError) {
        await _applyDashboardsOfflineFallback(fallbackError: err.message);
        return;
      }
      state = state.copyWith(
        isLoadingSnapshots: false,
        errorMessage: err.message,
      );
    }
  }

  Future<bool> createDashboard(DashboardDraft draft) async {
    state = state.copyWith(isSaving: true, errorMessage: null);
    try {
      final created = await ref
          .read(dashboardsRepositoryProvider)
          .createDashboard(draft);
      if (!ref.mounted) return true;
      await loadDashboards();
      if (!ref.mounted) return true;
      state = state.copyWith(
        selectedDashboardId: created.id,
        isSaving: false,
        noticeMessage: 'Created "${created.title}".',
      );
      return true;
    } on ApiException catch (err) {
      if (!ref.mounted) return false;
      state = state.copyWith(isSaving: false, errorMessage: err.message);
      return false;
    }
  }

  Future<bool> updateDashboard(String dashboardId, DashboardDraft draft) async {
    state = state.copyWith(isSaving: true, errorMessage: null);
    try {
      final updated = await ref
          .read(dashboardsRepositoryProvider)
          .updateDashboard(dashboardId, draft);
      if (!ref.mounted) return true;
      await loadDashboards();
      if (!ref.mounted) return true;
      state = state.copyWith(
        selectedDashboardId: updated.id,
        isSaving: false,
        noticeMessage: 'Updated "${updated.title}".',
      );
      return true;
    } on ApiException catch (err) {
      if (!ref.mounted) return false;
      state = state.copyWith(isSaving: false, errorMessage: err.message);
      return false;
    }
  }

  Future<void> deleteDashboard(String dashboardId) async {
    state = state.copyWith(isSaving: true, errorMessage: null);
    try {
      await ref
          .read(dashboardsRepositoryProvider)
          .deleteDashboard(dashboardId);
      _streamTokens.remove(dashboardId)?.cancel('deleted');
      if (!ref.mounted) return;

      final remaining = state.dashboards
          .where((d) => d.id != dashboardId)
          .toList(growable: false);
      final nextSelected = state.selectedDashboardId == dashboardId
          ? remaining.where((d) => d.isDefaultLanding).firstOrNull?.id ??
                remaining.firstOrNull?.id
          : state.selectedDashboardId;

      final nextJobs = Map<String, ActiveDashboardJob>.from(
        state.activeJobsByDashboard,
      )..remove(dashboardId);

      state = state.copyWith(
        dashboards: remaining,
        selectedDashboardId: nextSelected,
        activeJobsByDashboard: nextJobs,
        isSaving: false,
        noticeMessage: 'Dashboard deleted.',
      );
      if (nextSelected != null) {
        await loadSnapshots(nextSelected);
      }
    } on ApiException catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(isSaving: false, errorMessage: err.message);
    }
  }

  Future<bool> reorderDashboards(List<String> dashboardIds) async {
    final previous = state.dashboards;
    // Optimistically apply ordering locally.
    final byId = <String, DashboardItem>{for (final d in previous) d.id: d};
    final optimistic = <DashboardItem>[
      for (final id in dashboardIds)
        if (byId[id] != null) byId[id]!,
    ];
    state = state.copyWith(dashboards: optimistic, isSaving: true);

    try {
      final persisted = await ref
          .read(dashboardsRepositoryProvider)
          .reorderDashboards(dashboardIds);
      if (!ref.mounted) return true;
      state = state.copyWith(
        dashboards: persisted,
        isSaving: false,
        noticeMessage: 'Dashboard order saved.',
      );
      return true;
    } on ApiException catch (err) {
      if (!ref.mounted) return false;
      state = state.copyWith(
        dashboards: previous,
        isSaving: false,
        errorMessage: err.message,
      );
      return false;
    }
  }

  Future<void> refreshDashboard(String dashboardId) async {
    if (state.activeJobsByDashboard.containsKey(dashboardId)) {
      return;
    }

    state = state.copyWith(errorMessage: null);
    try {
      final res = await ref
          .read(dashboardsRepositoryProvider)
          .refreshDashboard(dashboardId);
      if (!ref.mounted) return;

      final nextJobs = Map<String, ActiveDashboardJob>.from(
        state.activeJobsByDashboard,
      )..[dashboardId] = ActiveDashboardJob(
        snapshotId: res.snapshotId,
        status: res.status,
      );
      state = state.copyWith(
        activeJobsByDashboard: nextJobs,
        noticeMessage: 'Digest queued for generation.',
      );

      unawaited(_watchSnapshotStream(dashboardId, res.snapshotId));
    } on ApiException catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(errorMessage: err.message);
    }
  }

  Future<void> cancelRefresh(String dashboardId) async {
    final job = state.activeJobsByDashboard[dashboardId];
    if (job == null || job.isCancelling) return;

    final nextJobs = Map<String, ActiveDashboardJob>.from(
      state.activeJobsByDashboard,
    )..[dashboardId] = job.copyWith(isCancelling: true);
    state = state.copyWith(activeJobsByDashboard: nextJobs);

    try {
      final cancelled = await ref
          .read(dashboardsRepositoryProvider)
          .cancelSnapshot(job.snapshotId);
      _streamTokens.remove(dashboardId)?.cancel('cancelled');
      if (!ref.mounted) return;
      _finalizeJob(dashboardId, cancelled);
      state = state.copyWith(noticeMessage: 'Digest generation cancelled.');
    } on ApiException catch (err) {
      if (!ref.mounted) return;
      final resetJobs = Map<String, ActiveDashboardJob>.from(
        state.activeJobsByDashboard,
      )..remove(dashboardId);
      state = state.copyWith(
        activeJobsByDashboard: resetJobs,
        errorMessage: err.message,
      );
    }
  }

  Future<void> deleteSnapshot(String dashboardId, String snapshotId) async {
    try {
      await ref
          .read(dashboardsRepositoryProvider)
          .deleteSnapshot(snapshotId);
      if (!ref.mounted) return;
      await loadSnapshots(dashboardId);
      if (!ref.mounted) return;
      state = state.copyWith(noticeMessage: 'Snapshot deleted.');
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

  Future<void> _watchSnapshotStream(
    String dashboardId,
    String snapshotId,
  ) async {
    _streamTokens.remove(dashboardId)?.cancel('replaced');
    final cancelToken = CancelToken();
    _streamTokens[dashboardId] = cancelToken;

    try {
      final stream = ref
          .read(dashboardsRepositoryProvider)
          .streamSnapshot(snapshotId, cancelToken: cancelToken);

      await for (final update in stream) {
        if (!ref.mounted || cancelToken.isCancelled) break;

        switch (update) {
          case SnapshotStatusUpdate(:final status):
            final current = state.activeJobsByDashboard[dashboardId];
            if (current != null) {
              final nextJobs = Map<String, ActiveDashboardJob>.from(
                state.activeJobsByDashboard,
              )..[dashboardId] = current.copyWith(status: status);
              state = state.copyWith(activeJobsByDashboard: nextJobs);
            }
          case SnapshotCompletedUpdate(:final snapshot):
            _finalizeJob(dashboardId, snapshot);
          case SnapshotTimeoutUpdate():
            final nextJobs = Map<String, ActiveDashboardJob>.from(
              state.activeJobsByDashboard,
            )..remove(dashboardId);
            state = state.copyWith(
              activeJobsByDashboard: nextJobs,
              noticeMessage:
                  'Still generating in the background. Pull to refresh shortly.',
            );
          case SnapshotErrorUpdate(:final message):
            final nextJobs = Map<String, ActiveDashboardJob>.from(
              state.activeJobsByDashboard,
            )..remove(dashboardId);
            state = state.copyWith(
              activeJobsByDashboard: nextJobs,
              errorMessage: message,
            );
        }
      }
    } on DioException catch (err) {
      if (CancelToken.isCancel(err)) return;
      if (!ref.mounted) return;
      final nextJobs = Map<String, ActiveDashboardJob>.from(
        state.activeJobsByDashboard,
      )..remove(dashboardId);
      state = state.copyWith(
        activeJobsByDashboard: nextJobs,
        errorMessage: ApiException.fromDioException(err).message,
      );
    } finally {
      if (identical(_streamTokens[dashboardId], cancelToken)) {
        _streamTokens.remove(dashboardId);
      }
    }
  }

  void _finalizeJob(String dashboardId, DashboardSnapshotItem snapshot) {
    final nextJobs = Map<String, ActiveDashboardJob>.from(
      state.activeJobsByDashboard,
    )..remove(dashboardId);

    final existing = List<DashboardSnapshotItem>.from(
      state.snapshotsFor(dashboardId),
    )..removeWhere((s) => s.id == snapshot.id);
    existing.insert(0, snapshot);

    final nextSnapshots = Map<String, List<DashboardSnapshotItem>>.from(
      state.snapshotsByDashboard,
    )..[dashboardId] = existing;

    final nextSelected = Map<String, String>.from(
      state.selectedSnapshotIdByDashboard,
    );
    final hasCompleted = existing.any((s) => s.isCompleted);
    if (snapshot.isCompleted || !hasCompleted) {
      nextSelected[dashboardId] = snapshot.id;
    } else if (!nextSelected.containsKey(dashboardId)) {
      final preferred = DashboardsState.preferredSnapshot(existing);
      if (preferred != null) {
        nextSelected[dashboardId] = preferred.id;
      }
    }

    state = state.copyWith(
      activeJobsByDashboard: nextJobs,
      snapshotsByDashboard: nextSnapshots,
      selectedSnapshotIdByDashboard: nextSelected,
      errorMessage: snapshot.status == 'failed'
          ? (snapshot.errorDetail ?? 'Digest generation failed.')
          : null,
      noticeMessage: snapshot.status == 'completed'
          ? 'Digest updated.'
          : null,
    );
  }
}

final dashboardsControllerProvider =
    NotifierProvider<DashboardsController, DashboardsState>(
      DashboardsController.new,
    );
