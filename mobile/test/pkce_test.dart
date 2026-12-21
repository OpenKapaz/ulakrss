import 'package:flutter_test/flutter_test.dart';

import 'package:ulakrss/core/network/pkce.dart';

void main() {
  group('PkcePair', () {
    test('matches RFC 7636 Appendix B S256 test vector', () {
      const verifier = 'dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk';
      const expectedChallenge = 'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM';

      expect(PkcePair.deriveChallenge(verifier), expectedChallenge);
    });

    test('generates URL-safe verifier satisfying backend 43..128 bounds', () {
      final pair = PkcePair.generate();

      expect(pair.codeVerifier.length, inInclusiveRange(43, 128));
      expect(pair.codeVerifier, matches(RegExp(r'^[A-Za-z0-9\-_]+$')));
      expect(pair.codeChallenge, isNot(contains('=')));
      expect(
        pair.codeChallenge,
        PkcePair.deriveChallenge(pair.codeVerifier),
      );
    });

    test('generates distinct random tokens for state and nonce', () {
      final a = PkcePair.generateRandomToken();
      final b = PkcePair.generateRandomToken();

      expect(a, isNotEmpty);
      expect(b, isNotEmpty);
      expect(a, isNot(b));
      expect(a, isNot(contains('=')));
    });
  });
}
