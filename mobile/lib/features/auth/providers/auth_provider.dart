import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ulakrss/core/config/app_constants.dart';
import 'package:ulakrss/core/network/api_client.dart';
import 'package:ulakrss/core/network/auth_interceptor.dart';
import 'package:ulakrss/core/network/pkce.dart';
import 'package:ulakrss/core/storage/offline_cache.dart';
import 'package:ulakrss/core/storage/token_storage.dart';
import 'package:ulakrss/core/theme/theme_provider.dart';
import 'package:ulakrss/features/auth/data/auth_repository.dart';
import 'package:ulakrss/features/auth/data/web_auth_launcher.dart';
import 'package:ulakrss/features/auth/models/health_status.dart';
import 'package:ulakrss/features/auth/models/user_profile.dart';

enum AuthStatus {
  booting,
  needsServer,
  unauthenticated,
  authenticated,
}

class AuthState {
  const AuthState({
    required this.status,
    this.serverUrl,
    this.serverHealth,
    this.user,
    this.authMode,
    this.isBusy = false,
    this.errorMessage,
  });

  final AuthStatus status;
  final String? serverUrl;
  final HealthStatus? serverHealth;
  final UserProfile? user;
  final AuthMode? authMode;
  final bool isBusy;
  final String? errorMessage;

  bool get hasVersionMismatch => serverHealth?.hasVersionMismatch() ?? false;

  static const Object _unset = Object();

  AuthState copyWith({
    AuthStatus? status,
    Object? serverUrl = _unset,
    Object? serverHealth = _unset,
    Object? user = _unset,
    Object? authMode = _unset,
    bool? isBusy,
    Object? errorMessage = _unset,
  }) {
    return AuthState(
      status: status ?? this.status,
      serverUrl: identical(serverUrl, _unset)
          ? this.serverUrl
          : serverUrl as String?,
      serverHealth: identical(serverHealth, _unset)
          ? this.serverHealth
          : serverHealth as HealthStatus?,
      user: identical(user, _unset) ? this.user : user as UserProfile?,
      authMode: identical(authMode, _unset)
          ? this.authMode
          : authMode as AuthMode?,
      isBusy: isBusy ?? this.isBusy,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}

/// Un-intercepted [Dio] client used for `/health`, OIDC discovery/exchange,
/// token refresh, and logout.
final publicDioProvider = Provider<Dio>((ref) => createBaseDio());

/// Separate [Dio] client used solely to retry requests after token refresh so
/// retried calls never recurse through [AuthInterceptor].
final retryDioProvider = Provider<Dio>((ref) => createBaseDio());

/// Authenticated [Dio] client wired with [AuthInterceptor].
final apiDioProvider = Provider<Dio>((ref) {
  final dio = createBaseDio();
  final tokenStorage = ref.read(tokenStorageProvider);
  final publicDio = ref.read(publicDioProvider);
  final retryDio = ref.read(retryDioProvider);

  dio.interceptors.add(
    AuthInterceptor(
      tokenStorage: tokenStorage,
      retryDio: retryDio,
      refreshDio: publicDio,
      getServerUrl: () => ref.read(authControllerProvider).serverUrl,
      onSessionExpired: () {
        if (ref.mounted) {
          ref.read(authControllerProvider.notifier).handleSessionExpired();
        }
      },
    ),
  );
  return dio;
});

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(
    apiDio: ref.read(apiDioProvider),
    publicDio: ref.read(publicDioProvider),
  ),
);

final webAuthLauncherProvider = Provider<WebAuthLauncher>(
  (ref) => const SystemWebAuthLauncher(),
);

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    Future<void>.microtask(_bootstrap);
    return const AuthState(status: AuthStatus.booting);
  }

  void _syncBaseUrl(String? serverUrl) {
    final normalized = serverUrl ?? '';
    ref.read(apiDioProvider).options.baseUrl = normalized;
    ref.read(retryDioProvider).options.baseUrl = normalized;
  }

  Future<void> _bootstrap() async {
    final prefs = ref.read(appPreferencesProvider);
    final tokens = ref.read(tokenStorageProvider);
    final repo = ref.read(authRepositoryProvider);

    final serverUrl = await prefs.readServerUrl();
    if (!ref.mounted) return;

    if (serverUrl == null) {
      _syncBaseUrl(null);
      state = const AuthState(status: AuthStatus.needsServer);
      return;
    }

    _syncBaseUrl(serverUrl);
    final authMode = await tokens.readAuthMode();
    if (!ref.mounted) return;

    if (authMode == null) {
      state = AuthState(
        status: AuthStatus.unauthenticated,
        serverUrl: serverUrl,
      );
      unawaited(refreshServerHealth());
      return;
    }

    // Set serverUrl early so AuthInterceptor can perform token refresh if the
    // stored JWT access token expired while the app was closed.
    state = AuthState(
      status: AuthStatus.booting,
      serverUrl: serverUrl,
      authMode: authMode,
    );

    try {
      final user = await repo.fetchMe();
      if (!ref.mounted) return;
      final effectiveMode = await tokens.readAuthMode() ?? authMode;
      state = AuthState(
        status: AuthStatus.authenticated,
        serverUrl: serverUrl,
        authMode: effectiveMode,
        user: user,
      );
      unawaited(refreshServerHealth());
    } on ApiException catch (err) {
      if (!ref.mounted) return;
      if (err.statusCode == 401) {
        await tokens.clearAll();
        state = AuthState(
          status: AuthStatus.unauthenticated,
          serverUrl: serverUrl,
          errorMessage: 'Your session expired. Please sign in again.',
        );
      } else {
        state = AuthState(
          status: AuthStatus.unauthenticated,
          serverUrl: serverUrl,
          errorMessage: err.message,
        );
      }
      unawaited(refreshServerHealth());
    }
  }

  Future<void> refreshServerHealth() async {
    final serverUrl = state.serverUrl;
    if (serverUrl == null || serverUrl.isEmpty) return;
    try {
      final health = await ref.read(authRepositoryProvider).checkHealth(
        serverUrl,
      );
      if (!ref.mounted || state.serverUrl != serverUrl) return;
      state = state.copyWith(serverHealth: health);
    } on ApiException {
      // Non-fatal background health check; keep existing state.
    } catch (_) {
      // Ignore transient decode/adapter errors during background probe.
    }
  }

  Future<bool> connectToServer(String rawUrl) async {
    String normalized;
    try {
      normalized = normalizeServerUrl(rawUrl);
    } on FormatException catch (err) {
      state = state.copyWith(errorMessage: err.message);
      return false;
    }

    state = state.copyWith(isBusy: true, errorMessage: null);
    try {
      final health = await ref.read(authRepositoryProvider).checkHealth(
        normalized,
      );
      await ref.read(appPreferencesProvider).saveServerUrl(normalized);
      await ref.read(tokenStorageProvider).clearAll();
      if (!ref.mounted) return true;

      _syncBaseUrl(normalized);
      state = AuthState(
        status: AuthStatus.unauthenticated,
        serverUrl: normalized,
        serverHealth: health,
      );
      return true;
    } on ApiException catch (err) {
      if (!ref.mounted) return false;
      state = state.copyWith(isBusy: false, errorMessage: err.message);
      return false;
    }
  }

  void changeServer() {
    state = AuthState(
      status: AuthStatus.needsServer,
      serverUrl: state.serverUrl,
    );
  }

  void clearError() {
    if (state.errorMessage != null) {
      state = state.copyWith(errorMessage: null);
    }
  }

  Future<void> signInWithOidc() async {
    final serverUrl = state.serverUrl;
    if (serverUrl == null) {
      state = const AuthState(status: AuthStatus.needsServer);
      return;
    }

    state = state.copyWith(isBusy: true, errorMessage: null);
    final repo = ref.read(authRepositoryProvider);
    final launcher = ref.read(webAuthLauncherProvider);
    final tokens = ref.read(tokenStorageProvider);

    try {
      final oidcConfig = await repo.discoverMobileOidcConfig(serverUrl);
      final pkce = PkcePair.generate();
      final expectedState = PkcePair.generateRandomToken();
      final expectedNonce = PkcePair.generateRandomToken();
      final authUrl = repo.buildMobileAuthorizationUrl(
        oidcConfig,
        pkce,
        state: expectedState,
        nonce: expectedNonce,
      );

      final callbackUrl = await launcher.authenticate(
        url: authUrl.toString(),
        callbackUrlScheme: AppConstants.callbackUrlScheme,
      );

      final callbackUri = Uri.parse(callbackUrl);
      final errorParam = callbackUri.queryParameters['error'];
      if (errorParam != null && errorParam.isNotEmpty) {
        final desc = callbackUri.queryParameters['error_description'];
        throw ApiException(
          desc?.isNotEmpty == true ? desc! : 'SSO sign-in failed: $errorParam.',
        );
      }

      final returnedState = callbackUri.queryParameters['state'];
      if (returnedState == null || returnedState != expectedState) {
        throw const ApiException(
          'SSO state validation failed. Please try signing in again.',
        );
      }

      final code = callbackUri.queryParameters['code'];
      if (code == null || code.isEmpty) {
        throw const ApiException(
          'SSO provider did not return an authorization code.',
        );
      }

      final pair = await repo.exchangeOidcCode(
        serverUrl,
        code: code,
        codeVerifier: pkce.codeVerifier,
        redirectUri: oidcConfig.redirectUri,
        nonce: expectedNonce,
      );

      await tokens.saveOidcTokens(
        accessToken: pair.accessToken,
        refreshToken: pair.refreshToken,
      );
      if (!ref.mounted) return;

      state = AuthState(
        status: AuthStatus.authenticated,
        serverUrl: serverUrl,
        serverHealth: state.serverHealth,
        authMode: AuthMode.oidc,
        user: pair.user,
      );
      if (state.serverHealth == null) {
        unawaited(refreshServerHealth());
      }
    } on PlatformException catch (err) {
      if (!ref.mounted) return;
      final isCancelled = err.code.toUpperCase().contains('CANCEL');
      state = state.copyWith(
        isBusy: false,
        errorMessage: isCancelled
            ? 'SSO sign-in was cancelled.'
            : (err.message ?? 'Could not complete SSO sign-in.'),
      );
    } on ApiException catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(isBusy: false, errorMessage: err.message);
    } on FormatException {
      if (!ref.mounted) return;
      state = state.copyWith(
        isBusy: false,
        errorMessage: 'Received an invalid callback URL from the SSO provider.',
      );
    }
  }

  Future<void> signInWithPat(String rawToken) async {
    final serverUrl = state.serverUrl;
    if (serverUrl == null) {
      state = const AuthState(status: AuthStatus.needsServer);
      return;
    }

    final token = rawToken.trim();
    if (token.isEmpty) {
      state = state.copyWith(
        errorMessage: 'Enter a Personal Access Token to sign in.',
      );
      return;
    }

    state = state.copyWith(isBusy: true, errorMessage: null);
    try {
      final user = await ref.read(authRepositoryProvider).fetchMe(
        serverUrl: serverUrl,
        overrideBearerToken: token,
      );
      await ref.read(tokenStorageProvider).savePatToken(token);
      if (!ref.mounted) return;

      state = AuthState(
        status: AuthStatus.authenticated,
        serverUrl: serverUrl,
        serverHealth: state.serverHealth,
        authMode: AuthMode.pat,
        user: user,
      );
      if (state.serverHealth == null) {
        unawaited(refreshServerHealth());
      }
    } on ApiException catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isBusy: false,
        errorMessage: err.statusCode == 401
            ? 'Invalid or expired Personal Access Token.'
            : err.message,
      );
    }
  }

  void handleSessionExpired() {
    if (state.status == AuthStatus.needsServer) {
      return;
    }
    state = AuthState(
      status: AuthStatus.unauthenticated,
      serverUrl: state.serverUrl,
      serverHealth: state.serverHealth,
      errorMessage: 'Your session expired. Please sign in again.',
    );
  }

  Future<void> signOut() async {
    final serverUrl = state.serverUrl;
    final tokens = ref.read(tokenStorageProvider);
    final authMode = await tokens.readAuthMode();
    final refreshToken = await tokens.readRefreshToken();

    if (authMode == AuthMode.oidc &&
        serverUrl != null &&
        refreshToken != null &&
        refreshToken.isNotEmpty) {
      await ref
          .read(authRepositoryProvider)
          .logoutMobile(serverUrl, refreshToken);
    }

    await tokens.clearAll();
    await ref.read(offlineCacheStoreProvider).clearAll();
    if (!ref.mounted) return;

    state = AuthState(
      status: AuthStatus.unauthenticated,
      serverUrl: serverUrl,
      serverHealth: state.serverHealth,
    );
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);
