import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ulakrss/core/network/api_client.dart';
import 'package:ulakrss/features/auth/providers/auth_provider.dart';
import 'package:ulakrss/features/niches/data/niches_repository.dart';
import 'package:ulakrss/features/niches/models/niche_models.dart';
import 'package:ulakrss/features/reader/providers/reader_provider.dart';

class NichesState {
  const NichesState({
    this.owned = const <NicheDetail>[],
    this.sharedWithMe = const <NicheDetail>[],
    this.pendingInvites = const <NicheInviteItem>[],
    this.isLoading = false,
    this.isSaving = false,
    this.errorMessage,
    this.noticeMessage,
  });

  final List<NicheDetail> owned;
  final List<NicheDetail> sharedWithMe;
  final List<NicheInviteItem> pendingInvites;
  final bool isLoading;
  final bool isSaving;
  final String? errorMessage;
  final String? noticeMessage;

  static const Object _unset = Object();

  NichesState copyWith({
    List<NicheDetail>? owned,
    List<NicheDetail>? sharedWithMe,
    List<NicheInviteItem>? pendingInvites,
    bool? isLoading,
    bool? isSaving,
    Object? errorMessage = _unset,
    Object? noticeMessage = _unset,
  }) {
    return NichesState(
      owned: owned ?? this.owned,
      sharedWithMe: sharedWithMe ?? this.sharedWithMe,
      pendingInvites: pendingInvites ?? this.pendingInvites,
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

final nichesRepositoryProvider = Provider<NichesRepository>(
  (ref) => NichesRepository(ref.read(apiDioProvider)),
);

class NichesController extends Notifier<NichesState> {
  @override
  NichesState build() {
    Future<void>.microtask(loadNiches);
    return const NichesState(isLoading: true);
  }

  Future<void> loadNiches() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final data = await ref.read(nichesRepositoryProvider).listNiches();
      if (!ref.mounted) return;
      state = state.copyWith(
        owned: data.owned,
        sharedWithMe: data.sharedWithMe,
        pendingInvites: data.pendingInvites,
        isLoading: false,
      );
    } on ApiException catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(isLoading: false, errorMessage: err.message);
    }
  }

  Future<bool> createNiche(NicheDraft draft) async {
    state = state.copyWith(isSaving: true, errorMessage: null);
    try {
      final created = await ref
          .read(nichesRepositoryProvider)
          .createNiche(draft);
      if (!ref.mounted) return true;
      await loadNiches();
      unawaited(ref.read(readerControllerProvider.notifier).refreshAll());
      if (!ref.mounted) return true;
      state = state.copyWith(
        isSaving: false,
        noticeMessage: 'Created niche "${created.name}".',
      );
      return true;
    } on ApiException catch (err) {
      if (!ref.mounted) return false;
      state = state.copyWith(isSaving: false, errorMessage: err.message);
      return false;
    }
  }

  Future<bool> updateNiche(String nicheId, NicheDraft draft) async {
    state = state.copyWith(isSaving: true, errorMessage: null);
    try {
      final updated = await ref
          .read(nichesRepositoryProvider)
          .updateNiche(nicheId, draft);
      if (!ref.mounted) return true;
      await loadNiches();
      unawaited(ref.read(readerControllerProvider.notifier).refreshAll());
      if (!ref.mounted) return true;
      state = state.copyWith(
        isSaving: false,
        noticeMessage: 'Updated niche "${updated.name}".',
      );
      return true;
    } on ApiException catch (err) {
      if (!ref.mounted) return false;
      state = state.copyWith(isSaving: false, errorMessage: err.message);
      return false;
    }
  }

  Future<void> deleteNiche(String nicheId) async {
    state = state.copyWith(isSaving: true, errorMessage: null);
    try {
      await ref.read(nichesRepositoryProvider).deleteNiche(nicheId);
      if (!ref.mounted) return;
      await loadNiches();
      unawaited(ref.read(readerControllerProvider.notifier).refreshAll());
      if (!ref.mounted) return;
      state = state.copyWith(isSaving: false, noticeMessage: 'Niche deleted.');
    } on ApiException catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(isSaving: false, errorMessage: err.message);
    }
  }

  Future<bool> shareNiche(String nicheId, String email) async {
    state = state.copyWith(isSaving: true, errorMessage: null);
    try {
      await ref.read(nichesRepositoryProvider).shareNiche(nicheId, email);
      if (!ref.mounted) return true;
      await loadNiches();
      if (!ref.mounted) return true;
      state = state.copyWith(
        isSaving: false,
        noticeMessage: 'Invite sent to $email.',
      );
      return true;
    } on ApiException catch (err) {
      if (!ref.mounted) return false;
      state = state.copyWith(isSaving: false, errorMessage: err.message);
      return false;
    }
  }

  Future<void> removeShare(String nicheId, String shareId) async {
    state = state.copyWith(isSaving: true, errorMessage: null);
    try {
      await ref.read(nichesRepositoryProvider).removeShare(nicheId, shareId);
      if (!ref.mounted) return;
      await loadNiches();
      if (!ref.mounted) return;
      state = state.copyWith(isSaving: false, noticeMessage: 'Share removed.');
    } on ApiException catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(isSaving: false, errorMessage: err.message);
    }
  }

  Future<void> respondToInvite(
    String shareId, {
    required bool accept,
  }) async {
    state = state.copyWith(isSaving: true, errorMessage: null);
    try {
      final inv = await ref
          .read(nichesRepositoryProvider)
          .respondToInvite(shareId, accept: accept);
      if (!ref.mounted) return;
      await loadNiches();
      unawaited(ref.read(readerControllerProvider.notifier).refreshAll());
      if (!ref.mounted) return;
      state = state.copyWith(
        isSaving: false,
        noticeMessage: accept
            ? 'Accepted "${inv.nicheName}".'
            : 'Declined "${inv.nicheName}".',
      );
    } on ApiException catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(isSaving: false, errorMessage: err.message);
    }
  }

  void clearMessages() {
    if (state.errorMessage != null || state.noticeMessage != null) {
      state = state.copyWith(errorMessage: null, noticeMessage: null);
    }
  }
}

final nichesControllerProvider =
    NotifierProvider<NichesController, NichesState>(NichesController.new);
