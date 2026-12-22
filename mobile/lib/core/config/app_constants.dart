/// Application-wide constants aligned with the UlakRSS backend API.
abstract final class AppConstants {
  static const String appName = 'UlakRSS';
  static const String appVersion = '1.0.0-beta.3';
  static const String releasesUrl =
      'https://github.com/OpenKapaz/ulakrss/releases';

  /// Deep-link scheme and redirect URI matching `MOBILE_OIDC_REDIRECT_URIS`
  /// in `src/ulakrss/config.py`.
  static const String callbackUrlScheme = 'ulakrss';
  static const String mobileRedirectUri = 'ulakrss://auth/callback';

  // Core API v1 paths — Auth & Health
  static const String healthPath = '/api/v1/health';
  static const String authMePath = '/api/v1/auth/me';
  static const String authTokensPath = '/api/v1/auth/tokens';
  static const String oidcLoginPath = '/api/v1/auth/oidc/login';
  static const String mobileOidcConfigPath = '/api/v1/auth/mobile/oidc/config';
  static const String mobileOidcExchangePath =
      '/api/v1/auth/mobile/oidc/exchange';
  static const String mobileRefreshPath = '/api/v1/auth/mobile/refresh';
  static const String mobileLogoutPath = '/api/v1/auth/mobile/logout';

  // Core API v1 paths — Dashboards & Snapshots
  static const String dashboardsPath = '/api/v1/dashboards';
  static const String dashboardsReorderPath = '/api/v1/dashboards/reorder';
  static const String snapshotsPath = '/api/v1/snapshots';

  // Core API v1 paths — Reader, Subscriptions, Niches & Queue
  static const String entriesPath = '/api/v1/entries';
  static const String entriesTagsPath = '/api/v1/entries/tags';
  static const String entriesStatsPath = '/api/v1/entries/stats';
  static const String entriesMarkReadPath = '/api/v1/entries/mark-read';
  static const String subscriptionsPath = '/api/v1/subscriptions';
  static const String subscriptionsDiscoverPath =
      '/api/v1/subscriptions/discover';
  static const String subscriptionsImportOpmlPath =
      '/api/v1/subscriptions/import/opml';
  static const String subscriptionsExportOpmlPath =
      '/api/v1/subscriptions/export/opml';
  static const String nichesPath = '/api/v1/niches';
  static const String queuePath = '/api/v1/queue';

  // Core API v1 paths — Chat & AI Governance
  static const String chatStreamPath = '/api/v1/chat/stream';
  static const String chatArchivesPath = '/api/v1/chat/archives';
  static const String aiConfigsPath = '/api/v1/ai-configs';
  static const String aiTaggingPath = '/api/v1/ai-configs/tagging';
  static const String aiTaggingRetagPath = '/api/v1/ai-configs/tagging/retag';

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
