import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Extracts the first `http://` or `https://` URL from arbitrary shared text.
String? extractFirstHttpUrl(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;

  final match = RegExp(r'https?://\S+', caseSensitive: false).firstMatch(
    trimmed,
  );
  if (match == null) return null;

  var candidate = match.group(0)!;
  const trailingJunk = '.,;:!?)]}>"\'';
  while (candidate.isNotEmpty &&
      trailingJunk.contains(candidate[candidate.length - 1])) {
    candidate = candidate.substring(0, candidate.length - 1);
  }

  final uri = Uri.tryParse(candidate);
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty) {
    return null;
  }
  return candidate;
}

/// Receives shared URLs sent to UlakRSS from OS share sheets (Android `ACTION_SEND`).
abstract interface class ShareIntentService {
  Future<String?> consumeInitialSharedUrl();
  Stream<String> get sharedUrls;
  void dispose();
}

/// Platform MethodChannel implementation of [ShareIntentService].
class MethodChannelShareIntentService implements ShareIntentService {
  MethodChannelShareIntentService() {
    _channel.setMethodCallHandler(_handleMethodCall);
  }

  static const MethodChannel _channel = MethodChannel(
    'org.openkapaz.ulakrss/share',
  );

  final StreamController<String> _controller =
      StreamController<String>.broadcast();

  Future<void> _handleMethodCall(MethodCall call) async {
    if (call.method == 'onSharedText') {
      final url = extractFirstHttpUrl(call.arguments as String?);
      if (url != null && !_controller.isClosed) {
        _controller.add(url);
      }
    }
  }

  @override
  Future<String?> consumeInitialSharedUrl() async {
    try {
      final raw = await _channel.invokeMethod<String>('getInitialSharedText');
      return extractFirstHttpUrl(raw);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Stream<String> get sharedUrls => _controller.stream;

  @override
  void dispose() {
    _channel.setMethodCallHandler(null);
    unawaited(_controller.close());
  }
}

final shareIntentServiceProvider = Provider<ShareIntentService>((ref) {
  final service = MethodChannelShareIntentService();
  ref.onDispose(service.dispose);
  return service;
});
