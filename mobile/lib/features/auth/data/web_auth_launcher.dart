import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

/// Abstraction over `FlutterWebAuth2.authenticate` so OIDC sign-in can be
/// cleanly unit/widget-tested without launching a system browser.
abstract interface class WebAuthLauncher {
  Future<String> authenticate({
    required String url,
    required String callbackUrlScheme,
  });
}

class SystemWebAuthLauncher implements WebAuthLauncher {
  const SystemWebAuthLauncher();

  @override
  Future<String> authenticate({
    required String url,
    required String callbackUrlScheme,
  }) {
    return FlutterWebAuth2.authenticate(
      url: url,
      callbackUrlScheme: callbackUrlScheme,
    );
  }
}
