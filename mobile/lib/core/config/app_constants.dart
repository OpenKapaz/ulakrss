/// Application-wide constants aligned with the UlakRSS backend API.
abstract final class AppConstants {
  static const String appName = 'UlakRSS';
  static const String appVersion = '1.0.0-beta';

  /// Deep-link scheme and redirect URI matching `MOBILE_OIDC_REDIRECT_URIS`
  /// in `src/ulakrss/config.py`.
  static const String callbackUrlScheme = 'ulakrss';
  static const String mobileRedirectUri = 'ulakrss://auth/callback';

  // Core API v1 paths
  static const String healthPath = '/api/v1/health';
  static const String authMePath = '/api/v1/auth/me';
  static const String oidcLoginPath = '/api/v1/auth/oidc/login';
  static const String mobileOidcConfigPath = '/api/v1/auth/mobile/oidc/config';
  static const String mobileOidcExchangePath =
      '/api/v1/auth/mobile/oidc/exchange';
  static const String mobileRefreshPath = '/api/v1/auth/mobile/refresh';
  static const String mobileLogoutPath = '/api/v1/auth/mobile/logout';

  // Branding assets
  static const String logoLightAsset = 'assets/branding/logo.png';
  static const String logoDarkAsset = 'assets/branding/logo-dark.png';
  static const String logoMarkLightAsset = 'assets/branding/logo-mark.png';
  static const String logoMarkDarkAsset = 'assets/branding/logo-mark-dark.png';

  // Network timeouts
  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 30);

  /// Endpoints that must never receive automatic Bearer injection or trigger
  /// token refresh loops.
  static const Set<String> unauthenticatedPaths = <String>{
    healthPath,
    oidcLoginPath,
    mobileOidcConfigPath,
    mobileOidcExchangePath,
    mobileRefreshPath,
    mobileLogoutPath,
  };
}
