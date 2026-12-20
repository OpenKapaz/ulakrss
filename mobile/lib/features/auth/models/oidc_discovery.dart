/// Discovered OIDC parameters needed to launch mobile PKCE authorization.
class MobileOidcConfig {
  const MobileOidcConfig({
    required this.authorizationEndpoint,
    required this.clientId,
    required this.scope,
    required this.redirectUri,
  });

  final String authorizationEndpoint;
  final String clientId;
  final String scope;
  final String redirectUri;

  factory MobileOidcConfig.fromJson(
    Map<String, dynamic> json, {
    required String defaultRedirectUri,
  }) {
    final endpoint = json['authorization_endpoint'] as String?;
    final clientId = json['client_id'] as String?;
    if (endpoint == null ||
        endpoint.isEmpty ||
        clientId == null ||
        clientId.isEmpty) {
      throw const FormatException('Incomplete mobile OIDC configuration.');
    }
    return MobileOidcConfig(
      authorizationEndpoint: endpoint,
      clientId: clientId,
      scope: (json['scope'] as String?)?.trim().isNotEmpty == true
          ? (json['scope'] as String).trim()
          : 'openid email profile',
      redirectUri: (json['redirect_uri'] as String?)?.trim().isNotEmpty == true
          ? (json['redirect_uri'] as String).trim()
          : defaultRedirectUri,
    );
  }
}
