import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ulakrss/core/network/api_client.dart';
import 'package:ulakrss/features/auth/providers/auth_provider.dart';
import 'package:ulakrss/features/queue/data/queue_repository.dart';
import 'package:ulakrss/features/queue/models/queue_models.dart';

class QueueState {
  const QueueState({
    this.items = const <QueueItem>[],
    this.activeCount = 0,
    this.statusFilter = 'all',
    this.isLoading = false,
    this.cancellingIds = const <String>{},
    this.errorMessage,
    this.noticeMessage,
  });

  final List<QueueItem> items;
  final int activeCount;
  final String statusFilter;
  final bool isLoading;
  final Set<String> cancellingIds;
  final String? errorMessage;
  final String? noticeMessage;

  static const Object _unset = Object();

  QueueState copyWith({
    List<QueueItem>? items,
    int? activeCount,
    String? statusFilter,
    bool? isLoading,
    Set<String>? cancellingIds,
    Object? errorMessage = _unset,
    Object? noticeMessage = _unset,
  }) {
    return QueueState(
      items: items ?? this.items,
      activeCount: activeCount ?? this.activeCount,
      statusFilter: statusFilter ?? this.statusFilter,
      isLoading: isLoading ?? this.isLoading,
      cancellingIds: cancellingIds ?? this.cancellingIds,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
      noticeMessage: identical(noticeMessage, _unset)
          ? this.noticeMessage
          : noticeMessage as String?,
    );
  }
}

final queueRepositoryProvider = Provider<QueueRepository>(
  (ref) => QueueRepository(ref.read(apiDioProvider)),
);

class QueueController extends Notifier<QueueState> {
  @override
  QueueState build() {
    Future<void>.microtask(loadQueue);
    return const QueueState(isLoading: true);
  }

  Future<void> loadQueue() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final data = await ref
          .read(queueRepositoryProvider)
          .listQueue(statusFilter: state.statusFilter);
      if (!ref.mounted) return;
      state = state.copyWith(
        items: data.items,
        activeCount: data.activeCount,
        isLoading: false,
      );
    } on ApiException catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(isLoading: false, errorMessage: err.message);
    }
  }

  Future<void> setFilter(String statusFilter) async {
    if (statusFilter == state.statusFilter) return;
    state = state.copyWith(statusFilter: statusFilter);
    await loadQueue();
  }

  Future<void> cancelItem(QueueItem item) async {
    if (!item.cancellable || state.cancellingIds.contains(item.id)) return;
    state = state.copyWith(
      cancellingIds: <String>{...state.cancellingIds, item.id},
    );
    try {
      await ref.read(queueRepositoryProvider).cancelItem(item.kind, item.id);
      if (!ref.mounted) return;
      final nextIds = Set<String>.from(state.cancellingIds)..remove(item.id);
      state = state.copyWith(
        cancellingIds: nextIds,
        noticeMessage: 'Cancelled "${item.title}".',
      );
      await loadQueue();
    } on ApiException catch (err) {
      if (!ref.mounted) return;
      final nextIds = Set<String>.from(state.cancellingIds)..remove(item.id);
      state = state.copyWith(
        cancellingIds: nextIds,
        errorMessage: err.message,
      );
    }
  }

  void clearMessages() {
    if (state.errorMessage != null || state.noticeMessage != null) {
      state = state.copyWith(errorMessage: null, noticeMessage: null);
    }
  }
}

final queueControllerProvider = NotifierProvider<QueueController, QueueState>(
  QueueController.new,
);
