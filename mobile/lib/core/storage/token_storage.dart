/// Supported authentication modes for UlakRSS mobile.
enum AuthMode {
  oidc,
  pat;

  static AuthMode? fromStorage(String? value) {
    return switch (value) {
      'oidc' => AuthMode.oidc,
      'pat' => AuthMode.pat,
      _ => null,
    };
  }
}

/// Abstract encrypted storage contract for credentials and tokens.
///
/// Keeping this behind an interface allows deterministic unit and widget tests
/// without native keystore channels.
abstract interface class TokenStorage {
  Future<AuthMode?> readAuthMode();
  Future<String?> readAccessToken();
  Future<String?> readRefreshToken();
  Future<String?> readPatToken();

  Future<void> saveOidcTokens({
    required String accessToken,
    required String refreshToken,
  });

  Future<void> savePatToken(String patToken);

  Future<void> clearAll();
}
