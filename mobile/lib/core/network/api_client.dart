import 'dart:convert';

import 'package:dio/dio.dart';

import 'package:ulakrss/core/config/app_constants.dart';

/// User-friendly API error extracted from Dio / FastAPI responses.
class ApiException implements Exception {
  const ApiException(
    this.message, {
    this.statusCode,
    this.isNetworkError = false,
  });

  final String message;
  final int? statusCode;
  final bool isNetworkError;

  @override
  String toString() => message;

  factory ApiException.fromDioException(DioException error) {
    final response = error.response;
    final statusCode = response?.statusCode;
    final detail = _extractDetail(response?.data);

    if (detail != null && detail.isNotEmpty) {
      return ApiException(detail, statusCode: statusCode);
    }

    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return ApiException(
          'The server took too long to respond. Please check the URL and try again.',
          statusCode: statusCode,
          isNetworkError: true,
        );
      case DioExceptionType.connectionError:
        return ApiException(
          'Could not reach the server. Verify the URL and your network connection.',
          statusCode: statusCode,
          isNetworkError: true,
        );
      case DioExceptionType.badCertificate:
        return ApiException(
          'TLS certificate verification failed for this server.',
          statusCode: statusCode,
          isNetworkError: true,
        );
      case DioExceptionType.cancel:
        return ApiException('Request was cancelled.', statusCode: statusCode);
      case DioExceptionType.badResponse:
        return ApiException(
          _fallbackForStatus(statusCode),
          statusCode: statusCode,
        );
      case DioExceptionType.unknown:
        return ApiException(
          'Unable to connect to the server.',
          statusCode: statusCode,
          isNetworkError: true,
        );
    }
  }

  static Future<ApiException> fromDioExceptionAsync(DioException error) async {
    final response = error.response;
    final data = response?.data;
    if (data is ResponseBody) {
      final detail = await _extractDetailFromStream(data);
      if (detail != null && detail.isNotEmpty) {
        return ApiException(detail, statusCode: response?.statusCode);
      }
    }
    return ApiException.fromDioException(error);
  }

  static Future<String?> _extractDetailFromStream(ResponseBody body) async {
    const maxBytes = 16 * 1024;
    final bytes = <int>[];
    try {
      await for (final chunk in body.stream.timeout(
        const Duration(seconds: 3),
      )) {
        final remaining = maxBytes - bytes.length;
        if (remaining <= 0) break;
        if (chunk.length <= remaining) {
          bytes.addAll(chunk);
        } else {
          bytes.addAll(chunk.sublist(0, remaining));
          break;
        }
      }
      if (bytes.isEmpty) return null;
      final text = utf8.decode(bytes, allowMalformed: true).trim();
      if (text.isEmpty) return null;
      final decoded = jsonDecode(text);
      return _extractDetail(decoded);
    } on Object {
      return null;
    }
  }

  static String? _extractDetail(Object? data) {
    if (data is Map<String, dynamic>) {
      final detail = data['detail'];
      if (detail is String) {
        return detail.trim();
      }
      if (detail is List && detail.isNotEmpty) {
        final first = detail.first;
        if (first is Map<String, dynamic> && first['msg'] is String) {
          return (first['msg'] as String).trim();
        }
      }
    }
    return null;
  }

  static String _fallbackForStatus(int? code) {
    return switch (code) {
      400 => 'The request was invalid. Please check your input.',
      401 => 'Authentication failed or your session expired.',
      403 => 'You do not have permission to perform this action.',
      404 => 'The requested endpoint was not found on this server.',
      429 => 'Too many requests. Please wait a moment and try again.',
      500 || 502 || 503 || 504 =>
        'The server is temporarily unavailable (HTTP $code).',
      _ => code != null ? 'Request failed (HTTP $code).' : 'Request failed.',
    };
  }
}

/// Normalizes a user-supplied UlakRSS server base URL.
///
/// - Trims whitespace and trailing slashes.
/// - Prepends `https://` if no scheme is given.
/// - Rejects non-HTTP(S) schemes or URLs missing a host.
String normalizeServerUrl(String raw) {
  var candidate = raw.trim();
  if (candidate.isEmpty) {
    throw const FormatException('Enter your UlakRSS server URL.');
  }

  if (!candidate.contains('://')) {
    candidate = 'https://$candidate';
  }

  final uri = Uri.tryParse(candidate);
  if (uri == null || !uri.hasScheme || !uri.hasAuthority) {
    throw const FormatException(
      'Enter a valid server URL (e.g. https://rss.example.com).',
    );
  }

  final scheme = uri.scheme.toLowerCase();
  if (scheme != 'https' && scheme != 'http') {
    throw const FormatException('Server URL must start with https:// or http://.');
  }

  if (uri.host.trim().isEmpty) {
    throw const FormatException(
      'Enter a valid server URL (e.g. https://rss.example.com).',
    );
  }

  var path = uri.path;
  while (path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }

  final portPart = uri.hasPort ? ':${uri.port}' : '';
  return '$scheme://${uri.host}$portPart$path';
}

/// Creates a base [Dio] instance with standard timeouts and JSON headers.
Dio createBaseDio({String? baseUrl}) {
  return Dio(
    BaseOptions(
      baseUrl: baseUrl ?? '',
      connectTimeout: AppConstants.connectTimeout,
      receiveTimeout: AppConstants.receiveTimeout,
      headers: const <String, String>{
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
    ),
  );
}
