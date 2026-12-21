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

  factory HealthStatus.fromJson(Map<String, dynamic> json) {
    return HealthStatus(
      status: (json['status'] as String?) ?? 'unknown',
      version: (json['version'] as String?) ?? 'unknown',
      databaseDialect: json['database_dialect'] as String?,
    );
  }
}
