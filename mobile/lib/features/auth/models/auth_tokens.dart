import 'package:ulakrss/features/auth/models/user_profile.dart';

/// Response model for `/api/v1/auth/mobile/oidc/exchange` and `/mobile/refresh`.
class MobileTokenPair {
  const MobileTokenPair({
    required this.accessToken,
    required this.refreshToken,
    required this.tokenType,
    required this.expiresIn,
    required this.user,
  });

  final String accessToken;
  final String refreshToken;
  final String tokenType;
  final int expiresIn;
  final UserProfile user;

  factory MobileTokenPair.fromJson(Map<String, dynamic> json) {
    return MobileTokenPair(
      accessToken: json['access_token'] as String,
      refreshToken: json['refresh_token'] as String,
      tokenType: (json['token_type'] as String?) ?? 'bearer',
      expiresIn: (json['expires_in'] as num?)?.toInt() ?? 900,
      user: UserProfile.fromJson(json['user'] as Map<String, dynamic>),
    );
  }
}
