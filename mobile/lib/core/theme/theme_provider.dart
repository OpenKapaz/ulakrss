import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ulakrss/core/storage/app_preferences.dart';
import 'package:ulakrss/core/storage/secure_token_storage.dart';
import 'package:ulakrss/core/storage/token_storage.dart';

/// Overridable provider for encrypted token storage.
final tokenStorageProvider = Provider<TokenStorage>(
  (ref) => SecureTokenStorage(),
);

/// Overridable provider for non-sensitive preferences.
final appPreferencesProvider = Provider<AppPreferences>(
  (ref) => SharedAppPreferences(),
);

/// Manages light/dark/system theme preference persisted via [AppPreferences].
class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    Future<void>.microtask(_load);
    return ThemeMode.system;
  }

  Future<void> _load() async {
    final stored = await ref.read(appPreferencesProvider).readThemeMode();
    if (ref.mounted && stored != state) {
      state = stored;
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    await ref.read(appPreferencesProvider).saveThemeMode(mode);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);
