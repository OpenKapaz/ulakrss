import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:ulakrss/core/storage/token_storage.dart';

/// Encrypted credential storage backed by Android Keystore / iOS Keychain.
class SecureTokenStorage implements TokenStorage {
  SecureTokenStorage({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(),
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
          );

  static const String _keyAuthMode = 'ulakrss_auth_mode';
  static const String _keyAccessToken = 'ulakrss_access_token';
  static const String _keyRefreshToken = 'ulakrss_refresh_token';
  static const String _keyPatToken = 'ulakrss_pat_token';

  final FlutterSecureStorage _storage;

  @override
  Future<AuthMode?> readAuthMode() async {
    return AuthMode.fromStorage(await _storage.read(key: _keyAuthMode));
  }

  @override
  Future<String?> readAccessToken() => _storage.read(key: _keyAccessToken);

  @override
  Future<String?> readRefreshToken() => _storage.read(key: _keyRefreshToken);

  @override
  Future<String?> readPatToken() => _storage.read(key: _keyPatToken);

  @override
  Future<void> saveOidcTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    await Future.wait(<Future<void>>[
      _storage.write(key: _keyAuthMode, value: AuthMode.oidc.name),
      _storage.write(key: _keyAccessToken, value: accessToken),
      _storage.write(key: _keyRefreshToken, value: refreshToken),
      _storage.delete(key: _keyPatToken),
    ]);
  }

  @override
  Future<void> savePatToken(String patToken) async {
    await Future.wait(<Future<void>>[
      _storage.write(key: _keyAuthMode, value: AuthMode.pat.name),
      _storage.write(key: _keyPatToken, value: patToken),
      _storage.delete(key: _keyAccessToken),
      _storage.delete(key: _keyRefreshToken),
    ]);
  }

  @override
  Future<void> clearAll() async {
    await Future.wait(<Future<void>>[
      _storage.delete(key: _keyAuthMode),
      _storage.delete(key: _keyAccessToken),
      _storage.delete(key: _keyRefreshToken),
      _storage.delete(key: _keyPatToken),
    ]);
  }
}
