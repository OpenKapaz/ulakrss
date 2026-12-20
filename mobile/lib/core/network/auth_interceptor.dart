import 'dart:async';

import 'package:dio/dio.dart';

import 'package:ulakrss/core/config/app_constants.dart';
import 'package:ulakrss/core/storage/token_storage.dart';

/// Attaches Bearer credentials (JWT or PAT) and performs single-flight rotating
/// refresh token renewal on HTTP 401 responses in OIDC mode.
///
/// Serializing refreshes prevents concurrent 401s from replaying a rotated
/// refresh token and triggering the backend's replay-attack family revocation.
class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required this._tokenStorage,
    required this._retryDio,
    required this._refreshDio,
    required this._getServerUrl,
    required this._onSessionExpired,
  });

  static const String _retriedKey = 'auth_retried';

  final TokenStorage _tokenStorage;
  final Dio _retryDio;
  final Dio _refreshDio;
  final String? Function() _getServerUrl;
  final void Function() _onSessionExpired;

  Future<String?>? _refreshInFlight;

  bool _isUnauthenticatedPath(String path) {
    final uri = Uri.tryParse(path);
    final normalizedPath = uri?.path ?? path;
    return AppConstants.unauthenticatedPaths.any(
      (exempt) => normalizedPath == exempt || normalizedPath.endsWith(exempt),
    );
  }

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (_isUnauthenticatedPath(options.path)) {
      handler.next(options);
      return;
    }

    // Preserve an explicit per-request Authorization header (e.g. PAT verification
    // before saving credentials).
    if (options.headers.containsKey('Authorization')) {
      handler.next(options);
      return;
    }

    final mode = await _tokenStorage.readAuthMode();
    final token = switch (mode) {
      AuthMode.oidc => await _tokenStorage.readAccessToken(),
      AuthMode.pat => await _tokenStorage.readPatToken(),
      null => null,
    };

    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final response = err.response;
    final options = err.requestOptions;

    if (response?.statusCode != 401 ||
        _isUnauthenticatedPath(options.path) ||
        options.extra[_retriedKey] == true ||
        options.extra['skip_auth_refresh'] == true) {
      handler.next(err);
      return;
    }

    final mode = await _tokenStorage.readAuthMode();
    if (mode == AuthMode.pat) {
      await _tokenStorage.clearAll();
      _onSessionExpired();
      handler.next(err);
      return;
    }

    if (mode != AuthMode.oidc) {
      handler.next(err);
      return;
    }

    final sentHeader = options.headers['Authorization'] as String?;
    final currentAccess = await _tokenStorage.readAccessToken();

    String? newAccessToken;
    // If another concurrent request already completed rotation, reuse the newer
    // access token immediately without hitting /mobile/refresh again.
    if (currentAccess != null &&
        currentAccess.isNotEmpty &&
        sentHeader != 'Bearer $currentAccess') {
      newAccessToken = currentAccess;
    } else {
      newAccessToken = await _singleFlightRefresh();
    }

    if (newAccessToken == null || newAccessToken.isEmpty) {
      handler.next(err);
      return;
    }

    try {
      final retryHeaders = Map<String, dynamic>.from(options.headers)
        ..['Authorization'] = 'Bearer $newAccessToken';
      final retryExtra = Map<String, dynamic>.from(options.extra)
        ..[_retriedKey] = true;

      final retryOptions = options.copyWith(
        headers: retryHeaders,
        extra: retryExtra,
      );
      final retryResponse = await _retryDio.fetch<dynamic>(retryOptions);
      handler.resolve(retryResponse);
    } on DioException catch (retryError) {
      if (retryError.response?.statusCode == 401) {
        await _tokenStorage.clearAll();
        _onSessionExpired();
      }
      handler.next(retryError);
    }
  }

  Future<String?> _singleFlightRefresh() {
    final existing = _refreshInFlight;
    if (existing != null) {
      return existing;
    }

    final completer = Completer<String?>();
    _refreshInFlight = completer.future;

    () async {
      try {
        final serverUrl = _getServerUrl();
        final refreshToken = await _tokenStorage.readRefreshToken();
        if (serverUrl == null ||
            serverUrl.isEmpty ||
            refreshToken == null ||
            refreshToken.isEmpty) {
          await _tokenStorage.clearAll();
          _onSessionExpired();
          completer.complete(null);
          return;
        }

        final resp = await _refreshDio.post<Map<String, dynamic>>(
          '$serverUrl${AppConstants.mobileRefreshPath}',
          data: <String, dynamic>{'refresh_token': refreshToken},
        );
        final data = resp.data;
        final nextAccess = data?['access_token'] as String?;
        final nextRefresh = data?['refresh_token'] as String?;

        if (nextAccess == null ||
            nextAccess.isEmpty ||
            nextRefresh == null ||
            nextRefresh.isEmpty) {
          await _tokenStorage.clearAll();
          _onSessionExpired();
          completer.complete(null);
          return;
        }

        await _tokenStorage.saveOidcTokens(
          accessToken: nextAccess,
          refreshToken: nextRefresh,
        );
        completer.complete(nextAccess);
      } on Object {
        await _tokenStorage.clearAll();
        _onSessionExpired();
        completer.complete(null);
      } finally {
        _refreshInFlight = null;
      }
    }();

    return completer.future;
  }
}
