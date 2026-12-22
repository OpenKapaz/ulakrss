import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ulakrss/core/storage/app_preferences.dart';
import 'package:ulakrss/core/storage/token_storage.dart';
import 'package:ulakrss/features/reader/models/reader_typography.dart';

class InMemoryTokenStorage implements TokenStorage {
  AuthMode? authMode;
  String? accessToken;
  String? refreshToken;
  String? patToken;

  @override
  Future<AuthMode?> readAuthMode() async => authMode;

  @override
  Future<String?> readAccessToken() async => accessToken;

  @override
  Future<String?> readRefreshToken() async => refreshToken;

  @override
  Future<String?> readPatToken() async => patToken;

  @override
  Future<void> saveOidcTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    authMode = AuthMode.oidc;
    this.accessToken = accessToken;
    this.refreshToken = refreshToken;
    patToken = null;
  }

  @override
  Future<void> savePatToken(String patToken) async {
    authMode = AuthMode.pat;
    this.patToken = patToken;
    accessToken = null;
    refreshToken = null;
  }

  @override
  Future<void> clearAll() async {
    authMode = null;
    accessToken = null;
    refreshToken = null;
    patToken = null;
  }
}

class InMemoryAppPreferences implements AppPreferences {
  InMemoryAppPreferences({
    this.serverUrl,
    this.themeMode = ThemeMode.system,
    this.readerTypography = const ReaderTypography(),
  });

  String? serverUrl;
  ThemeMode themeMode;
  ReaderTypography readerTypography;

  @override
  Future<String?> readServerUrl() async => serverUrl;

  @override
  Future<void> saveServerUrl(String url) async => serverUrl = url;

  @override
  Future<void> clearServerUrl() async => serverUrl = null;

  @override
  Future<ThemeMode> readThemeMode() async => themeMode;

  @override
  Future<void> saveThemeMode(ThemeMode mode) async => themeMode = mode;

  @override
  Future<ReaderTypography> readReaderTypography() async => readerTypography;

  @override
  Future<void> saveReaderTypography(ReaderTypography typography) async {
    readerTypography = typography;
  }
}

typedef MockHandler = Future<ResponseBody> Function(RequestOptions options);

class CallbackHttpClientAdapter implements HttpClientAdapter {
  CallbackHttpClientAdapter(this._handler);

  final MockHandler _handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return _handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonResponse(
  Object body, {
  int statusCode = 200,
  Map<String, List<String>>? headers,
}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>['application/json'],
      ...?headers,
    },
  );
}
