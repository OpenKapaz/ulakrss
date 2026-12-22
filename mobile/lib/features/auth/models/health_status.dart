import 'package:ulakrss/core/config/app_constants.dart';

/// Normalizes a version string by trimming whitespace, stripping a single
/// leading `v`/`V`, and removing optional SemVer build metadata (`+...`).
String normalizeAppVersion(String raw) {
  var normalized = raw.trim();
  if (normalized.startsWith('v') || normalized.startsWith('V')) {
    normalized = normalized.substring(1).trim();
  }
  final plusIndex = normalized.indexOf('+');
  if (plusIndex != -1) {
    normalized = normalized.substring(0, plusIndex).trim();
  }
  return normalized;
}

/// Response model for `GET /api/v1/health`.
class HealthStatus {
  const HealthStatus({
    required this.status,
    required this.version,
    this.databaseDialect,
  });

  final String status;
  final String version;
  final String? databaseDialect;

  bool get isOk => status.toLowerCase() == 'ok';

  bool hasVersionMismatch({String appVersion = AppConstants.appVersion}) {
    final server = normalizeAppVersion(version);
    final app = normalizeAppVersion(appVersion);
    if (server.isEmpty || server.toLowerCase() == 'unknown' || app.isEmpty) {
      return false;
    }
    return server != app;
  }

  factory HealthStatus.fromJson(Map<String, dynamic> json) {
    return HealthStatus(
      status: (json['status'] as String?) ?? 'unknown',
      version: (json['version'] as String?) ?? 'unknown',
      databaseDialect: json['database_dialect'] as String?,
    );
  }
}
