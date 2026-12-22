import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ulakrss/features/reader/models/reader_typography.dart';

/// Non-sensitive app preferences interface (server URL, theme mode, reader typography).
abstract interface class AppPreferences {
  Future<String?> readServerUrl();
  Future<void> saveServerUrl(String url);
  Future<void> clearServerUrl();

  Future<ThemeMode> readThemeMode();
  Future<void> saveThemeMode(ThemeMode mode);

  Future<ReaderTypography> readReaderTypography();
  Future<void> saveReaderTypography(ReaderTypography typography);
}

/// SharedPreferences-backed implementation of [AppPreferences].
class SharedAppPreferences implements AppPreferences {
  SharedAppPreferences({this._prefs});

  static const String _keyServerUrl = 'ulakrss_server_url';
  static const String _keyThemeMode = 'ulakrss_theme_mode';
  static const String _keyReaderTypography = 'ulakrss_reader_typography';

  SharedPreferences? _prefs;

  Future<SharedPreferences> _instance() async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  @override
  Future<String?> readServerUrl() async {
    final prefs = await _instance();
    final value = prefs.getString(_keyServerUrl)?.trim();
    if (value == null || value.isEmpty) {
      return null;
    }
    return value;
  }

  @override
  Future<void> saveServerUrl(String url) async {
    final prefs = await _instance();
    await prefs.setString(_keyServerUrl, url.trim());
  }

  @override
  Future<void> clearServerUrl() async {
    final prefs = await _instance();
    await prefs.remove(_keyServerUrl);
  }

  @override
  Future<ThemeMode> readThemeMode() async {
    final prefs = await _instance();
    return switch (prefs.getString(_keyThemeMode)) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  @override
  Future<void> saveThemeMode(ThemeMode mode) async {
    final prefs = await _instance();
    await prefs.setString(_keyThemeMode, mode.name);
  }

  @override
  Future<ReaderTypography> readReaderTypography() async {
    final prefs = await _instance();
    final raw = prefs.getString(_keyReaderTypography);
    if (raw == null || raw.isEmpty) {
      return const ReaderTypography();
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return ReaderTypography.fromJson(decoded);
      }
    } on FormatException {
      // Fall back to default typography if stored value is corrupted.
    }
    return const ReaderTypography();
  }

  @override
  Future<void> saveReaderTypography(ReaderTypography typography) async {
    final prefs = await _instance();
    await prefs.setString(_keyReaderTypography, jsonEncode(typography.toJson()));
  }
}
