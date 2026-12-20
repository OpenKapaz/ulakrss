import 'package:dio/dio.dart';

import 'package:ulakrss/core/config/app_constants.dart';
import 'package:ulakrss/core/network/api_client.dart';
import 'package:ulakrss/core/network/pkce.dart';
import 'package:ulakrss/features/auth/models/auth_tokens.dart';
import 'package:ulakrss/features/auth/models/health_status.dart';
import 'package:ulakrss/features/auth/models/oidc_discovery.dart';
import 'package:ulakrss/features/auth/models/user_profile.dart';

/// Raised when the UlakRSS server returns 503 for OIDC login because SSO is
/// not configured on that instance.
class OidcNotConfiguredException extends ApiException {
  const OidcNotConfiguredException([
    super.message =
        'SSO (OIDC) is not configured on this server. Sign in with a Personal Access Token instead.',
  ]) : super(statusCode: 503);
}

/// Data layer for server health checks, OIDC PKCE discovery/exchange, refresh,
/// logout, and user profile lookup.
class AuthRepository {
  AuthRepository({
    required this._apiDio,
    required this._publicDio,
  });

  final Dio _apiDio;
  final Dio _publicDio;

  Future<HealthStatus> checkHealth(String serverUrl) async {
    try {
      final resp = await _publicDio.get<Map<String, dynamic>>(
        '$serverUrl${AppConstants.healthPath}',
      );
      final data = resp.data;
      if (data == null) {
        throw const ApiException('Server returned an empty health response.');
      }
      final health = HealthStatus.fromJson(data);
      if (!health.isOk) {
        throw ApiException(
          'Server reported unhealthy status: ${health.status}.',
        );
      }
      return health;
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    } on FormatException {
      throw const ApiException('Server did not return a valid UlakRSS health response.');
    }
  }

  /// Discovers OIDC authorization endpoint parameters from the server.
  ///
  /// Attempts `GET /api/v1/auth/mobile/oidc/config` first (forward-compatible
  /// with future backend support) and falls back to parsing the `302 Location`
  /// redirect emitted by `GET /api/v1/auth/oidc/login`.
  Future<MobileOidcConfig> discoverMobileOidcConfig(String serverUrl) async {
    try {
      final configResp = await _publicDio.get<dynamic>(
        '$serverUrl${AppConstants.mobileOidcConfigPath}',
        options: Options(
          validateStatus: (status) => status != null && status < 600,
        ),
      );

      final configStatus = configResp.statusCode ?? 500;
      if (configStatus == 200 && configResp.data is Map<String, dynamic>) {
        return MobileOidcConfig.fromJson(
          configResp.data as Map<String, dynamic>,
          defaultRedirectUri: AppConstants.mobileRedirectUri,
        );
      }
      if (configStatus == 503) {
        throw const OidcNotConfiguredException();
      }
      if (configStatus != 404) {
        throw ApiException(
          'Unable to discover SSO settings (HTTP $configStatus).',
          statusCode: configStatus,
        );
      }

      final loginResp = await _publicDio.get<dynamic>(
        '$serverUrl${AppConstants.oidcLoginPath}',
        options: Options(
          followRedirects: false,
          validateStatus: (status) => status != null && status < 600,
        ),
      );

      final status = loginResp.statusCode ?? 500;
      if (status == 503) {
        throw const OidcNotConfiguredException();
      }

      if (status == 302 || status == 301 || status == 307 || status == 308) {
        final location = loginResp.headers.value('location');
        if (location == null || location.isEmpty) {
          throw const ApiException(
            'Server OIDC redirect did not include a Location header.',
          );
        }
        return _parseOidcLocation(location);
      }

      throw ApiException(
        'Unexpected SSO discovery response (HTTP $status).',
        statusCode: status,
      );
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  MobileOidcConfig _parseOidcLocation(String location) {
    final uri = Uri.tryParse(location);
    if (uri == null || !uri.hasScheme || !uri.hasAuthority) {
      throw const ApiException('Server returned an invalid OIDC redirect URL.');
    }

    final clientId = uri.queryParameters['client_id']?.trim();
    if (clientId == null || clientId.isEmpty) {
      throw const ApiException(
        'OIDC redirect URL is missing the client_id parameter.',
      );
    }

    final rawScope = uri.queryParameters['scope']?.trim();
    final scope = (rawScope != null && rawScope.isNotEmpty)
        ? rawScope
        : 'openid email profile';

    final endpoint = Uri(
      scheme: uri.scheme,
      userInfo: uri.userInfo,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: uri.path,
    );

    return MobileOidcConfig(
      authorizationEndpoint: endpoint.toString(),
      clientId: clientId,
      scope: scope,
      redirectUri: AppConstants.mobileRedirectUri,
    );
  }

  Uri buildMobileAuthorizationUrl(
    MobileOidcConfig config,
    PkcePair pkce, {
    required String state,
    required String nonce,
  }) {
    final baseUri = Uri.parse(config.authorizationEndpoint);
    final params = <String, String>{
      ...baseUri.queryParameters,
      'response_type': 'code',
      'client_id': config.clientId,
      'redirect_uri': config.redirectUri,
      'scope': config.scope,
      'state': state,
      'nonce': nonce,
      'code_challenge': pkce.codeChallenge,
      'code_challenge_method': 'S256',
    };
    return baseUri.replace(queryParameters: params);
  }

  Future<MobileTokenPair> exchangeOidcCode(
    String serverUrl, {
    required String code,
    required String codeVerifier,
    required String redirectUri,
    String? nonce,
  }) async {
    try {
      final resp = await _publicDio.post<Map<String, dynamic>>(
        '$serverUrl${AppConstants.mobileOidcExchangePath}',
        data: <String, dynamic>{
          'code': code,
          'code_verifier': codeVerifier,
          'redirect_uri': redirectUri,
          'nonce': ?nonce,
        },
      );
      final data = resp.data;
      if (data == null) {
        throw const ApiException('Server returned an empty token response.');
      }
      return MobileTokenPair.fromJson(data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<MobileTokenPair> refreshTokens(
    String serverUrl,
    String refreshToken,
  ) async {
    try {
      final resp = await _publicDio.post<Map<String, dynamic>>(
        '$serverUrl${AppConstants.mobileRefreshPath}',
        data: <String, dynamic>{'refresh_token': refreshToken},
      );
      final data = resp.data;
      if (data == null) {
        throw const ApiException('Server returned an empty refresh response.');
      }
      return MobileTokenPair.fromJson(data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<void> logoutMobile(String serverUrl, String refreshToken) async {
    try {
      await _publicDio.post<void>(
        '$serverUrl${AppConstants.mobileLogoutPath}',
        data: <String, dynamic>{'refresh_token': refreshToken},
      );
    } on DioException {
      // Best-effort server revocation during sign-out; local tokens are still cleared.
    }
  }

  /// Fetches the authenticated user's profile using stored credentials or an
  /// explicit [overrideBearerToken] (used during PAT verification before saving).
  Future<UserProfile> fetchMe({
    String? serverUrl,
    String? overrideBearerToken,
  }) async {
    try {
      final base = serverUrl ?? '';
      final url = base.isEmpty
          ? AppConstants.authMePath
          : '$base${AppConstants.authMePath}';
      final resp = await _apiDio.get<Map<String, dynamic>>(
        url,
        options: overrideBearerToken != null
            ? Options(
                headers: <String, dynamic>{
                  'Authorization': 'Bearer $overrideBearerToken',
                },
                extra: const <String, dynamic>{'skip_auth_refresh': true},
              )
            : null,
      );
      final data = resp.data;
      if (data == null) {
        throw const ApiException('Server returned an empty profile response.');
      }
      return UserProfile.fromJson(data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }
}
