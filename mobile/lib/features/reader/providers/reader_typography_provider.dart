import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ulakrss/core/theme/theme_provider.dart';
import 'package:ulakrss/features/reader/models/reader_typography.dart';

/// Manages persisted article reader typography preferences.
class ReaderTypographyController extends Notifier<ReaderTypography> {
  @override
  ReaderTypography build() {
    Future<void>.microtask(_load);
    return const ReaderTypography();
  }

  Future<void> _load() async {
    final saved = await ref.read(appPreferencesProvider).readReaderTypography();
    if (ref.mounted) {
      state = saved;
    }
  }

  void setFontSize(double value) {
    final next = state.copyWith(fontSize: value);
    if (next == state) return;
    state = next;
    unawaited(ref.read(appPreferencesProvider).saveReaderTypography(next));
  }

  void adjustFontSize(double delta) => setFontSize(state.fontSize + delta);

  void setLineHeight(double value) {
    final next = state.copyWith(lineHeight: value);
    if (next == state) return;
    state = next;
    unawaited(ref.read(appPreferencesProvider).saveReaderTypography(next));
  }

  void setFontFamily(ReaderFontFamily family) {
    final next = state.copyWith(fontFamily: family);
    if (next == state) return;
    state = next;
    unawaited(ref.read(appPreferencesProvider).saveReaderTypography(next));
  }

  void reset() {
    const next = ReaderTypography();
    if (next == state) return;
    state = next;
    unawaited(ref.read(appPreferencesProvider).saveReaderTypography(next));
  }
}

final readerTypographyProvider =
    NotifierProvider<ReaderTypographyController, ReaderTypography>(
      ReaderTypographyController.new,
    );
