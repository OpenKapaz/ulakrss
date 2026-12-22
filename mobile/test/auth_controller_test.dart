import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ulakrss/core/config/app_constants.dart';
import 'package:ulakrss/core/network/pkce.dart';
import 'package:ulakrss/core/storage/token_storage.dart';
import 'package:ulakrss/core/theme/theme_provider.dart';
import 'package:ulakrss/features/auth/data/web_auth_launcher.dart';
import 'package:ulakrss/features/auth/models/health_status.dart';
import 'package:ulakrss/features/auth/providers/auth_provider.dart';

import 'helpers/fakes.dart';

class _FakeWebAuthLauncher implements WebAuthLauncher {
  _FakeWebAuthLauncher(this._onAuthenticate);

  final String Function(Uri authUri, String callbackUrlScheme) _onAuthenticate;

  @override
  Future<String> authenticate({
    required String url,
    required String callbackUrlScheme,
  }) async {
    return _onAuthenticate(Uri.parse(url), callbackUrlScheme);
  }
}

void main() {
  const serverUrl = 'https://rss.example.com';

  Map<String, dynamic> fakeUserJson() => <String, dynamic>{
    'id': '00000000-0000-0000-0000-000000000001',
    'email': 'ada@example.com',
    'display_name': 'Ada Lovelace',
    'role': 'user',
    'ai_managed_by_admin': false,
    'effective_tagging_method': 'yake',
    'created_at': '2026-01-01T00:00:00Z',
  };

  Dio buildOidcDiscoveryDio({
    void Function(Map<String, dynamic> body)? onExchange,
  }) {
    final dio = Dio();
    dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
      if (options.path.endsWith(AppConstants.mobileOidcConfigPath)) {
        return jsonResponse(
          <String, String>{'detail': 'Not Found'},
          statusCode: 404,
        );
      }
      if (options.path.endsWith(AppConstants.oidcLoginPath)) {
        return ResponseBody.fromString(
          '',
          302,
          headers: <String, List<String>>{
            'location': <String>[
              'https://idp.example.com/authorize?client_id=ulakrss-mobile&scope=openid+email+profile',
            ],
          },
        );
      }
      if (options.path.endsWith(AppConstants.mobileOidcExchangePath)) {
        final rawData = options.data;
        final body = rawData is Map<String, dynamic>
            ? rawData
            : jsonDecode(rawData.toString()) as Map<String, dynamic>;
        onExchange?.call(body);
        return jsonResponse(<String, dynamic>{
          'access_token': 'jwt-access-1',
          'refresh_token': 'refresh-1',
          'token_type': 'bearer',
          'expires_in': 900,
          'user': fakeUserJson(),
        });
      }
      return jsonResponse(<String, String>{'detail': 'Not Found'}, statusCode: 404);
    });
    return dio;
  }

  group('AuthController.signInWithOidc', () {
    test('exchanges code with PKCE verifier and persists tokens', () async {
      final tokenStorage = InMemoryTokenStorage();
      final prefs = InMemoryAppPreferences(serverUrl: serverUrl);
      String? capturedChallenge;
      String? capturedNonce;
      Map<String, dynamic>? exchangeBody;

      final publicDio = buildOidcDiscoveryDio(
        onExchange: (body) => exchangeBody = body,
      );
      final apiDio = Dio();
      final retryDio = Dio();

      final launcher = _FakeWebAuthLauncher((authUri, scheme) {
        expect(scheme, AppConstants.callbackUrlScheme);
        expect(
          authUri.queryParameters['redirect_uri'],
          AppConstants.mobileRedirectUri,
        );
        expect(authUri.queryParameters['code_challenge_method'], 'S256');
        capturedChallenge = authUri.queryParameters['code_challenge'];
        capturedNonce = authUri.queryParameters['nonce'];
        final state = authUri.queryParameters['state'];
        return '${AppConstants.mobileRedirectUri}?code=abc&state=$state';
      });

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(tokenStorage),
          appPreferencesProvider.overrideWithValue(prefs),
          publicDioProvider.overrideWithValue(publicDio),
          apiDioProvider.overrideWithValue(apiDio),
          retryDioProvider.overrideWithValue(retryDio),
          webAuthLauncherProvider.overrideWithValue(launcher),
        ],
      );
      addTearDown(container.dispose);

      // Let bootstrap settle on unauthenticated state.
      container.read(authControllerProvider);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(
        container.read(authControllerProvider).status,
        AuthStatus.unauthenticated,
      );

      await container.read(authControllerProvider.notifier).signInWithOidc();

      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.authenticated);
      expect(state.authMode, AuthMode.oidc);
      expect(state.user?.email, 'ada@example.com');
      expect(await tokenStorage.readAuthMode(), AuthMode.oidc);
      expect(await tokenStorage.readAccessToken(), 'jwt-access-1');
      expect(await tokenStorage.readRefreshToken(), 'refresh-1');

      expect(exchangeBody, isNotNull);
      expect(exchangeBody!['code'], 'abc');
      expect(exchangeBody!['redirect_uri'], AppConstants.mobileRedirectUri);
      expect(exchangeBody!['nonce'], capturedNonce);
      expect(
        PkcePair.deriveChallenge(exchangeBody!['code_verifier'] as String),
        capturedChallenge,
      );
    });

    test('rejects callback with mismatched state without exchanging', () async {
      final tokenStorage = InMemoryTokenStorage();
      final prefs = InMemoryAppPreferences(serverUrl: serverUrl);
      var exchangeCalled = false;

      final publicDio = buildOidcDiscoveryDio(
        onExchange: (_) => exchangeCalled = true,
      );
      final apiDio = Dio();
      final retryDio = Dio();

      final launcher = _FakeWebAuthLauncher((_, _) {
        return '${AppConstants.mobileRedirectUri}?code=abc&state=tampered-state';
      });

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(tokenStorage),
          appPreferencesProvider.overrideWithValue(prefs),
          publicDioProvider.overrideWithValue(publicDio),
          apiDioProvider.overrideWithValue(apiDio),
          retryDioProvider.overrideWithValue(retryDio),
          webAuthLauncherProvider.overrideWithValue(launcher),
        ],
      );
      addTearDown(container.dispose);

      container.read(authControllerProvider);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      await container.read(authControllerProvider.notifier).signInWithOidc();

      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.errorMessage, contains('state'));
      expect(exchangeCalled, isFalse);
      expect(await tokenStorage.readAccessToken(), isNull);
    });
  });

  group('HealthStatus version mismatch', () {
    test('normalizeAppVersion trims, strips leading v/V, and drops +build', () {
      expect(normalizeAppVersion('  v1.0.0-beta.2+3  '), '1.0.0-beta.2');
      expect(normalizeAppVersion('V1.2.3+45'), '1.2.3');
      expect(normalizeAppVersion('1.0.0'), '1.0.0');
    });

    test('hasVersionMismatch handles matching, normalized, prerelease, and unknown', () {
      expect(
        const HealthStatus(status: 'ok', version: '1.0.0-beta.2')
            .hasVersionMismatch(appVersion: '1.0.0-beta.2'),
        isFalse,
      );
      expect(
        const HealthStatus(status: 'ok', version: 'v1.0.0-beta.2+10')
            .hasVersionMismatch(appVersion: 'V1.0.0-beta.2+3'),
        isFalse,
      );
      expect(
        const HealthStatus(status: 'ok', version: '1.0.0-beta.3')
            .hasVersionMismatch(appVersion: '1.0.0-beta.2'),
        isTrue,
      );
      expect(
        const HealthStatus(status: 'ok', version: 'unknown')
            .hasVersionMismatch(appVersion: '1.0.0-beta.2'),
        isFalse,
      );
      expect(
        const HealthStatus(status: 'ok', version: '   ')
            .hasVersionMismatch(appVersion: '1.0.0-beta.2'),
        isFalse,
      );
    });

    test('bootstrap probes /api/v1/health and refreshes upgraded server version', () async {
      final tokenStorage = InMemoryTokenStorage();
      await tokenStorage.savePatToken('ulak_boot_pat');
      final prefs = InMemoryAppPreferences(serverUrl: serverUrl);
      var serverVersion = '9.9.9';

      final publicDio = Dio();
      publicDio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        if (options.path.endsWith(AppConstants.healthPath)) {
          return jsonResponse(<String, dynamic>{
            'status': 'ok',
            'version': serverVersion,
            'database_dialect': 'postgresql',
          });
        }
        return jsonResponse(<String, String>{'detail': 'Not Found'}, statusCode: 404);
      });

      final apiDio = Dio();
      apiDio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        if (options.path.endsWith(AppConstants.authMePath)) {
          return jsonResponse(fakeUserJson());
        }
        return jsonResponse(<String, String>{'detail': 'Not Found'}, statusCode: 404);
      });

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(tokenStorage),
          appPreferencesProvider.overrideWithValue(prefs),
          publicDioProvider.overrideWithValue(publicDio),
          apiDioProvider.overrideWithValue(apiDio),
          retryDioProvider.overrideWithValue(Dio()),
        ],
      );
      addTearDown(container.dispose);

      container.read(authControllerProvider);
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(Duration.zero);
        final current = container.read(authControllerProvider);
        if (current.status == AuthStatus.authenticated &&
            current.serverHealth != null) {
          break;
        }
      }

      final initialState = container.read(authControllerProvider);
      expect(initialState.status, AuthStatus.authenticated);
      expect(initialState.serverHealth?.version, '9.9.9');
      expect(initialState.hasVersionMismatch, isTrue);

      serverVersion = AppConstants.appVersion;
      await container
          .read(authControllerProvider.notifier)
          .refreshServerHealth();

      final updatedState = container.read(authControllerProvider);
      expect(updatedState.serverHealth?.version, AppConstants.appVersion);
      expect(updatedState.hasVersionMismatch, isFalse);
    });

    test('bootstrap remains authenticated when /api/v1/health fails', () async {
      final tokenStorage = InMemoryTokenStorage();
      await tokenStorage.savePatToken('ulak_boot_pat');
      final prefs = InMemoryAppPreferences(serverUrl: serverUrl);

      final publicDio = Dio();
      publicDio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        if (options.path.endsWith(AppConstants.healthPath)) {
          return jsonResponse(
            <String, dynamic>{'detail': 'Internal error'},
            statusCode: 500,
          );
        }
        return jsonResponse(<String, String>{'detail': 'Not Found'}, statusCode: 404);
      });

      final apiDio = Dio();
      apiDio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        if (options.path.endsWith(AppConstants.authMePath)) {
          return jsonResponse(fakeUserJson());
        }
        return jsonResponse(<String, String>{'detail': 'Not Found'}, statusCode: 404);
      });

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(tokenStorage),
          appPreferencesProvider.overrideWithValue(prefs),
          publicDioProvider.overrideWithValue(publicDio),
          apiDioProvider.overrideWithValue(apiDio),
          retryDioProvider.overrideWithValue(Dio()),
        ],
      );
      addTearDown(container.dispose);

      container.read(authControllerProvider);
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(Duration.zero);
        if (container.read(authControllerProvider).status !=
            AuthStatus.booting) {
          break;
        }
      }
      // Allow the background health probe to complete and confirm it stays null.
      for (var i = 0; i < 10; i++) {
        await Future<void>.delayed(Duration.zero);
      }

      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.authenticated);
      expect(state.serverHealth, isNull);
      expect(state.hasVersionMismatch, isFalse);
    });
  });
}
