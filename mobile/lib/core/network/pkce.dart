import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// RFC 7636 PKCE (`S256`) verifier/challenge pair generator.
class PkcePair {
  const PkcePair({
    required this.codeVerifier,
    required this.codeChallenge,
  });

  final String codeVerifier;
  final String codeChallenge;

  static final Random _secureRandom = Random.secure();

  /// Generate a cryptographically secure PKCE verifier (64 URL-safe characters,
  /// satisfying the backend's `43..128` length constraint) and its `S256`
  /// challenge.
  factory PkcePair.generate() {
    // 48 random bytes -> 64 base64url characters without padding.
    final verifier = generateRandomToken(byteLength: 48);
    return PkcePair(
      codeVerifier: verifier,
      codeChallenge: deriveChallenge(verifier),
    );
  }

  /// Derive the RFC 7636 `S256` code challenge for [verifier].
  static String deriveChallenge(String verifier) {
    final digest = sha256.convert(ascii.encode(verifier));
    return base64UrlEncode(digest.bytes).replaceAll('=', '');
  }

  /// Generate a cryptographically secure URL-safe random token (`state`/`nonce`).
  static String generateRandomToken({int byteLength = 32}) {
    final bytes = List<int>.generate(
      byteLength,
      (_) => _secureRandom.nextInt(256),
    );
    return base64UrlEncode(bytes).replaceAll('=', '');
  }
}
