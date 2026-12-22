import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ulakrss/core/config/app_constants.dart';
import 'package:ulakrss/core/network/api_client.dart';
import 'package:ulakrss/core/network/pkce.dart';
import 'package:ulakrss/features/auth/data/auth_repository.dart';

import 'helpers/fakes.dart';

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

  group('normalizeServerUrl', () {
    test('prepends https and strips trailing slashes', () {
      expect(
        normalizeServerUrl('  rss.example.com///  '),
        'https://rss.example.com',
      );
      expect(
        normalizeServerUrl('http://192.168.1.10:8000/'),
        'http://192.168.1.10:8000',
      );
    });

    test('rejects invalid schemes and empty values', () {
      expect(() => normalizeServerUrl(''), throwsFormatException);
      expect(
        () => normalizeServerUrl('ftp://rss.example.com'),
        throwsFormatException,
      );
    });
  });

  group('AuthRepository', () {
    test('parses /api/v1/health response', () async {
      final publicDio = Dio();
      final apiDio = Dio();
      publicDio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        expect(options.path, '$serverUrl/api/v1/health');
        return jsonResponse(<String, dynamic>{
          'status': 'ok',
          'version': '1.1.0-beta.1',
          'database_dialect': 'postgresql',
        });
      });

      final repo = AuthRepository(apiDio: apiDio, publicDio: publicDio);
      final health = await repo.checkHealth(serverUrl);
      expect(health.isOk, isTrue);
      expect(health.version, '1.1.0-beta.1');
      expect(health.databaseDialect, 'postgresql');
    });

    test(
      'discovers OIDC config from /api/v1/auth/oidc/login 302 fallback',
      () async {
        final publicDio = Dio();
        final apiDio = Dio();
        publicDio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
          if (options.path.endsWith('/api/v1/auth/mobile/oidc/config')) {
            return jsonResponse(<String, String>{'detail': 'Not Found'}, statusCode: 404);
          }
          expect(options.path, '$serverUrl/api/v1/auth/oidc/login');
          expect(options.followRedirects, isFalse);
          return ResponseBody.fromString(
            '',
            302,
            headers: <String, List<String>>{
              'location': <String>[
                'https://idp.example.com/application/o/authorize/?response_type=code&client_id=ulakrss-app&scope=openid+email+profile&redirect_uri=https://rss.example.com/api/v1/auth/oidc/callback&state=web-state',
              ],
            },
          );
        });

        final repo = AuthRepository(apiDio: apiDio, publicDio: publicDio);
        final config = await repo.discoverMobileOidcConfig(serverUrl);
        expect(
          config.authorizationEndpoint,
          'https://idp.example.com/application/o/authorize/',
        );
        expect(config.clientId, 'ulakrss-app');
        expect(config.scope, 'openid email profile');
        expect(config.redirectUri, AppConstants.mobileRedirectUri);

        final pkce = PkcePair.generate();
        final authUrl = repo.buildMobileAuthorizationUrl(
          config,
          pkce,
          state: 'mobile-state',
          nonce: 'mobile-nonce',
        );
        expect(authUrl.queryParameters['client_id'], 'ulakrss-app');
        expect(
          authUrl.queryParameters['redirect_uri'],
          AppConstants.mobileRedirectUri,
        );
        expect(authUrl.queryParameters['code_challenge'], pkce.codeChallenge);
        expect(authUrl.queryParameters['code_challenge_method'], 'S256');
        expect(authUrl.queryParameters['state'], 'mobile-state');
        expect(authUrl.queryParameters['nonce'], 'mobile-nonce');
      },
    );

    test('throws OidcNotConfiguredException on 503', () async {
      final publicDio = Dio();
      final apiDio = Dio();
      publicDio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        if (options.path.endsWith('/api/v1/auth/mobile/oidc/config')) {
          return jsonResponse(<String, String>{'detail': 'Not Found'}, statusCode: 404);
        }
        return jsonResponse(
          <String, String>{'detail': 'OIDC is not configured.'},
          statusCode: 503,
        );
      });

      final repo = AuthRepository(apiDio: apiDio, publicDio: publicDio);
      expect(
        () => repo.discoverMobileOidcConfig(serverUrl),
        throwsA(isA<OidcNotConfiguredException>()),
      );
    });

    test('exchanges mobile OIDC code for token pair and user profile', () async {
      final publicDio = Dio();
      final apiDio = Dio();
      publicDio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        expect(options.path, '$serverUrl/api/v1/auth/mobile/oidc/exchange');
        return jsonResponse(<String, dynamic>{
          'access_token': 'jwt-access',
          'refresh_token': 'rot-refresh',
          'token_type': 'bearer',
          'expires_in': 900,
          'user': fakeUserJson(),
        });
      });

      final repo = AuthRepository(apiDio: apiDio, publicDio: publicDio);
      final pair = await repo.exchangeOidcCode(
        serverUrl,
        code: 'code-123',
        codeVerifier: PkcePair.generate().codeVerifier,
        redirectUri: AppConstants.mobileRedirectUri,
        nonce: 'nonce-123',
      );
      expect(pair.accessToken, 'jwt-access');
      expect(pair.refreshToken, 'rot-refresh');
      expect(pair.user.email, 'ada@example.com');
      expect(pair.user.displayLabel, 'Ada Lovelace');
    });
  });
}
