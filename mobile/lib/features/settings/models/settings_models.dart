/// Models for BYOK AI provider configs, auto-tagging, and PAT tokens aligned
/// with `src/ulakrss/schemas/ai.py` and `src/ulakrss/schemas/auth.py`.
class AiConfigItem {
  const AiConfigItem({
    required this.id,
    this.name,
    required this.provider,
    required this.modelName,
    this.baseUrl,
    this.hasApiKey = false,
    this.isDefault = false,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String? name;
  final String provider;
  final String modelName;
  final String? baseUrl;
  final bool hasApiKey;
  final bool isDefault;
  final DateTime createdAt;
  final DateTime updatedAt;

  String get displayLabel {
    final trimmed = name?.trim();
    if (trimmed != null && trimmed.isNotEmpty) return trimmed;
    return '$provider/$modelName';
  }

  factory AiConfigItem.fromJson(Map<String, dynamic> json) {
    return AiConfigItem(
      id: json['id'] as String,
      name: json['name'] as String?,
      provider: (json['provider'] as String?) ?? 'openai',
      modelName: (json['model_name'] as String?) ?? '',
      baseUrl: json['base_url'] as String?,
      hasApiKey: (json['has_api_key'] as bool?) ?? false,
      isDefault: (json['is_default'] as bool?) ?? false,
      createdAt: _parseDate(json['created_at']) ?? DateTime.now(),
      updatedAt: _parseDate(json['updated_at']) ?? DateTime.now(),
    );
  }
}

class AiConfigTestResult {
  const AiConfigTestResult({
    required this.ok,
    required this.model,
    required this.latencyMs,
    this.error,
  });

  final bool ok;
  final String model;
  final int latencyMs;
  final String? error;

  factory AiConfigTestResult.fromJson(Map<String, dynamic> json) {
    return AiConfigTestResult(
      ok: (json['ok'] as bool?) ?? false,
      model: (json['model'] as String?) ?? '',
      latencyMs: (json['latency_ms'] as num?)?.toInt() ?? 0,
      error: json['error'] as String?,
    );
  }
}

class UserTaggingSettings {
  const UserTaggingSettings({
    required this.managedByAdmin,
    required this.taggingMethod,
    this.taggingAiConfigId,
    this.taggingModelOverride,
    this.taggingMaxTags = 5,
    required this.effectiveMethod,
  });

  final bool managedByAdmin;
  final String taggingMethod; // "default" | "yake" | "ai" | "both"
  final String? taggingAiConfigId;
  final String? taggingModelOverride;
  final int taggingMaxTags;
  final String effectiveMethod;

  factory UserTaggingSettings.fromJson(Map<String, dynamic> json) {
    return UserTaggingSettings(
      managedByAdmin: (json['managed_by_admin'] as bool?) ?? false,
      taggingMethod: (json['tagging_method'] as String?) ?? 'default',
      taggingAiConfigId: json['tagging_ai_config_id'] as String?,
      taggingModelOverride: json['tagging_model_override'] as String?,
      taggingMaxTags: (json['tagging_max_tags'] as num?)?.toInt() ?? 5,
      effectiveMethod: (json['effective_method'] as String?) ?? 'yake',
    );
  }
}

class ApiTokenItem {
  const ApiTokenItem({
    required this.id,
    required this.name,
    this.scopes = const <String>[],
    this.lastUsedAt,
    this.expiresAt,
    required this.createdAt,
  });

  final String id;
  final String name;
  final List<String> scopes;
  final DateTime? lastUsedAt;
  final DateTime? expiresAt;
  final DateTime createdAt;

  factory ApiTokenItem.fromJson(Map<String, dynamic> json) {
    final rawScopes = json['scopes'] as List<dynamic>? ?? const <dynamic>[];
    return ApiTokenItem(
      id: json['id'] as String,
      name: (json['name'] as String?) ?? 'API Token',
      scopes: rawScopes.whereType<String>().toList(growable: false),
      lastUsedAt: _parseDate(json['last_used_at']),
      expiresAt: _parseDate(json['expires_at']),
      createdAt: _parseDate(json['created_at']) ?? DateTime.now(),
    );
  }
}

class ApiTokenCreated extends ApiTokenItem {
  const ApiTokenCreated({
    required super.id,
    required super.name,
    super.scopes,
    super.lastUsedAt,
    super.expiresAt,
    required super.createdAt,
    required this.token,
  });

  final String token;

  factory ApiTokenCreated.fromJson(Map<String, dynamic> json) {
    final rawScopes = json['scopes'] as List<dynamic>? ?? const <dynamic>[];
    return ApiTokenCreated(
      id: json['id'] as String,
      name: (json['name'] as String?) ?? 'API Token',
      scopes: rawScopes.whereType<String>().toList(growable: false),
      lastUsedAt: _parseDate(json['last_used_at']),
      expiresAt: _parseDate(json['expires_at']),
      createdAt: _parseDate(json['created_at']) ?? DateTime.now(),
      token: json['token'] as String,
    );
  }
}

DateTime? _parseDate(Object? value) {
  if (value is String && value.isNotEmpty) {
    return DateTime.tryParse(value);
  }
  return null;
}
