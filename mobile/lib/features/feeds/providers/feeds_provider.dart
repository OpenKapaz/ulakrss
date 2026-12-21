import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ulakrss/core/network/api_client.dart';
import 'package:ulakrss/features/auth/providers/auth_provider.dart';
import 'package:ulakrss/features/feeds/data/feeds_repository.dart';
import 'package:ulakrss/features/feeds/models/feed_models.dart';
import 'package:ulakrss/features/reader/models/reader_models.dart';
import 'package:ulakrss/features/reader/providers/reader_provider.dart';

class FeedsState {
  const FeedsState({
    this.subscriptions = const <SubscriptionItem>[],
    this.refreshingIds = const <String>{},
    this.isLoading = false,
    this.isSaving = false,
    this.errorMessage,
    this.noticeMessage,
  });

  final List<SubscriptionItem> subscriptions;
  final Set<String> refreshingIds;
  final bool isLoading;
  final bool isSaving;
  final String? errorMessage;
  final String? noticeMessage;

  static const Object _unset = Object();

  FeedsState copyWith({
    List<SubscriptionItem>? subscriptions,
    Set<String>? refreshingIds,
    bool? isLoading,
    bool? isSaving,
    Object? errorMessage = _unset,
    Object? noticeMessage = _unset,
  }) {
    return FeedsState(
      subscriptions: subscriptions ?? this.subscriptions,
      refreshingIds: refreshingIds ?? this.refreshingIds,
      isLoading: isLoading ?? this.isLoading,
      isSaving: isSaving ?? this.isSaving,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
      noticeMessage: identical(noticeMessage, _unset)
          ? this.noticeMessage
          : noticeMessage as String?,
    );
  }
}

final feedsRepositoryProvider = Provider<FeedsRepository>(
  (ref) => FeedsRepository(ref.read(apiDioProvider)),
);

class FeedsController extends Notifier<FeedsState> {
  @override
  FeedsState build() {
    Future<void>.microtask(loadSubscriptions);
    return const FeedsState(isLoading: true);
  }

  Future<void> loadSubscriptions() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final subs = await ref.read(feedsRepositoryProvider).listSubscriptions();
      if (!ref.mounted) return;
      state = state.copyWith(subscriptions: subs, isLoading: false);
    } on ApiException catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(isLoading: false, errorMessage: err.message);
    }
  }

  Future<bool> subscribe({
    required String url,
    String? customTitle,
    String? category,
    bool autoArchiveEnabled = false,
  }) async {
    state = state.copyWith(isSaving: true, errorMessage: null);
    try {
      final sub = await ref.read(feedsRepositoryProvider).subscribe(
        url: url,
        customTitle: customTitle,
        category: category,
        autoArchiveEnabled: autoArchiveEnabled,
      );
      if (!ref.mounted) return true;
      await loadSubscriptions();
      unawaited(ref.read(readerControllerProvider.notifier).refreshAll());
      if (!ref.mounted) return true;
      state = state.copyWith(
        isSaving: false,
        noticeMessage: 'Subscribed to "${sub.displayTitle}".',
      );
      return true;
    } on ApiException catch (err) {
      if (!ref.mounted) return false;
      state = state.copyWith(isSaving: false, errorMessage: err.message);
      return false;
    }
  }

  Future<bool> updateSubscription(
    String subscriptionId, {
    String? customTitle,
    String? category,
    bool? autoArchiveEnabled,
  }) async {
    state = state.copyWith(isSaving: true, errorMessage: null);
    try {
      await ref.read(feedsRepositoryProvider).updateSubscription(
        subscriptionId,
        customTitle: customTitle,
        category: category,
        autoArchiveEnabled: autoArchiveEnabled,
      );
      if (!ref.mounted) return true;
      await loadSubscriptions();
      unawaited(ref.read(readerControllerProvider.notifier).refreshAll());
      if (!ref.mounted) return true;
      state = state.copyWith(
        isSaving: false,
        noticeMessage: 'Subscription updated.',
      );
      return true;
    } on ApiException catch (err) {
      if (!ref.mounted) return false;
      state = state.copyWith(isSaving: false, errorMessage: err.message);
      return false;
    }
  }

  Future<void> unsubscribe(String subscriptionId) async {
    state = state.copyWith(isSaving: true, errorMessage: null);
    try {
      await ref.read(feedsRepositoryProvider).unsubscribe(subscriptionId);
      if (!ref.mounted) return;
      await loadSubscriptions();
      unawaited(ref.read(readerControllerProvider.notifier).refreshAll());
      if (!ref.mounted) return;
      state = state.copyWith(
        isSaving: false,
        noticeMessage: 'Unsubscribed from feed.',
      );
    } on ApiException catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(isSaving: false, errorMessage: err.message);
    }
  }

  Future<void> refreshFeed(String subscriptionId) async {
    if (state.refreshingIds.contains(subscriptionId)) return;
    state = state.copyWith(
      refreshingIds: <String>{...state.refreshingIds, subscriptionId},
      errorMessage: null,
    );
    try {
      final res = await ref
          .read(feedsRepositoryProvider)
          .refreshSubscription(subscriptionId);
      if (!ref.mounted) return;
      final nextIds = Set<String>.from(state.refreshingIds)
        ..remove(subscriptionId);
      state = state.copyWith(
        refreshingIds: nextIds,
        noticeMessage: res.error != null
            ? 'Refresh: ${res.error}'
            : 'Refreshed (${res.newEntries} new).',
      );
      await loadSubscriptions();
      unawaited(ref.read(readerControllerProvider.notifier).refreshAll());
    } on ApiException catch (err) {
      if (!ref.mounted) return;
      final nextIds = Set<String>.from(state.refreshingIds)
        ..remove(subscriptionId);
      state = state.copyWith(
        refreshingIds: nextIds,
        errorMessage: err.message,
      );
    }
  }

  Future<OpmlImportResult?> importOpml(String xml) async {
    state = state.copyWith(isSaving: true, errorMessage: null);
    try {
      final res = await ref.read(feedsRepositoryProvider).importOpml(xml);
      if (!ref.mounted) return res;
      await loadSubscriptions();
      unawaited(ref.read(readerControllerProvider.notifier).refreshAll());
      if (!ref.mounted) return res;
      state = state.copyWith(
        isSaving: false,
        noticeMessage:
            'OPML imported: ${res.imported} added, ${res.skippedExisting} existing, ${res.rejectedSsrf} blocked.',
      );
      return res;
    } on ApiException catch (err) {
      if (!ref.mounted) return null;
      state = state.copyWith(isSaving: false, errorMessage: err.message);
      return null;
    }
  }

  Future<File?> exportOpmlFile() async {
    try {
      return await ref.read(feedsRepositoryProvider).exportOpmlFile();
    } on ApiException catch (err) {
      if (ref.mounted) {
        state = state.copyWith(errorMessage: err.message);
      }
      return null;
    }
  }

  void clearMessages() {
    if (state.errorMessage != null || state.noticeMessage != null) {
      state = state.copyWith(errorMessage: null, noticeMessage: null);
    }
  }
}

final feedsControllerProvider = NotifierProvider<FeedsController, FeedsState>(
  FeedsController.new,
);
