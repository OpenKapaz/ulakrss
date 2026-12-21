/// User profile matching `UserRead` in `src/ulakrss/schemas/auth.py`.
class UserProfile {
  const UserProfile({
    required this.id,
    this.email,
    this.displayName,
    required this.role,
    this.aiManagedByAdmin = false,
    this.aiGroupId,
    this.aiGroupName,
    this.effectiveAiLabel,
    this.effectiveTaggingMethod = 'yake',
    this.lastLoginAt,
    required this.createdAt,
  });

  final String id;
  final String? email;
  final String? displayName;
  final String role;
  final bool aiManagedByAdmin;
  final String? aiGroupId;
  final String? aiGroupName;
  final String? effectiveAiLabel;
  final String effectiveTaggingMethod;
  final DateTime? lastLoginAt;
  final DateTime createdAt;

  String get displayLabel {
    final name = displayName?.trim();
    if (name != null && name.isNotEmpty) {
      return name;
    }
    final mail = email?.trim();
    if (mail != null && mail.isNotEmpty) {
      return mail;
    }
    return 'UlakRSS User';
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] as String,
      email: json['email'] as String?,
      displayName: json['display_name'] as String?,
      role: (json['role'] as String?) ?? 'user',
      aiManagedByAdmin: (json['ai_managed_by_admin'] as bool?) ?? false,
      aiGroupId: json['ai_group_id'] as String?,
      aiGroupName: json['ai_group_name'] as String?,
      effectiveAiLabel: json['effective_ai_label'] as String?,
      effectiveTaggingMethod:
          (json['effective_tagging_method'] as String?) ?? 'yake',
      lastLoginAt: _parseDate(json['last_login_at']),
      createdAt: _parseDate(json['created_at']) ?? DateTime.now(),
    );
  }

  static DateTime? _parseDate(Object? value) {
    if (value is String && value.isNotEmpty) {
      return DateTime.tryParse(value);
    }
    return null;
  }
}
