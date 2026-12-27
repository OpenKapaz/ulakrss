import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ulakrss/core/config/app_constants.dart';
import 'package:ulakrss/core/network/api_client.dart';
import 'package:ulakrss/features/auth/providers/auth_provider.dart';
import 'package:ulakrss/features/settings/models/settings_models.dart';

/// Data layer for BYOK AI configs, tagging settings, and Personal Access Tokens.
class SettingsRepository {
  SettingsRepository(this._apiDio);

  final Dio _apiDio;

  Future<List<AiConfigItem>> listAiConfigs() async {
    try {
      final resp = await _apiDio.get<List<dynamic>>(
        AppConstants.aiConfigsPath,
      );
      final list = resp.data ?? const <dynamic>[];
      return list
          .whereType<Map<String, dynamic>>()
          .map(AiConfigItem.fromJson)
          .toList(growable: false);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<AiConfigItem> createAiConfig({
    String? name,
    required String provider,
    required String modelName,
    String? baseUrl,
    String? apiKey,
    bool? isDefault,
  }) async {
    try {
      final label = name?.trim();
      final base = baseUrl?.trim();
      final key = apiKey?.trim();
      final resp = await _apiDio.post<Map<String, dynamic>>(
        AppConstants.aiConfigsPath,
        data: <String, dynamic>{
          if (label != null && label.isNotEmpty) 'name': label,
          'provider': provider.trim().toLowerCase(),
          'model_name': modelName.trim(),
          if (base != null && base.isNotEmpty) 'base_url': base,
          if (key != null && key.isNotEmpty) 'api_key': key,
          'is_default': ?isDefault,
        },
      );
      return AiConfigItem.fromJson(resp.data!);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<AiConfigItem> updateAiConfig(
    String configId, {
    String? name,
    bool clearName = false,
    required String provider,
    required String modelName,
    String? baseUrl,
    String? apiKey,
    bool clearApiKey = false,
    bool? isDefault,
  }) async {
    try {
      final base = baseUrl?.trim();
      final key = apiKey?.trim();
      final data = <String, dynamic>{
        'provider': provider.trim().toLowerCase(),
        'model_name': modelName.trim(),
        'base_url': (base != null && base.isNotEmpty) ? base : null,
      };
      if (clearName) {
        data['name'] = null;
      } else if (name != null) {
        final trimmed = name.trim();
        data['name'] = trimmed.isEmpty ? null : trimmed;
      }
      if (clearApiKey) {
        data['api_key'] = null;
      } else if (key != null && key.isNotEmpty) {
        data['api_key'] = key;
      }
      if (isDefault != null) {
        data['is_default'] = isDefault;
      }
      final resp = await _apiDio.patch<Map<String, dynamic>>(
        '${AppConstants.aiConfigsPath}/$configId',
        data: data,
      );
      return AiConfigItem.fromJson(resp.data!);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<void> deleteAiConfig(String configId) async {
    try {
      await _apiDio.delete<void>('${AppConstants.aiConfigsPath}/$configId');
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<AiConfigTestResult> testAiConfig(String configId) async {
    try {
      final resp = await _apiDio.post<Map<String, dynamic>>(
        '${AppConstants.aiConfigsPath}/$configId/test',
      );
      return AiConfigTestResult.fromJson(resp.data ?? const <String, dynamic>{});
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<UserTaggingSettings> getTaggingSettings() async {
    try {
      final resp = await _apiDio.get<Map<String, dynamic>>(
        AppConstants.aiTaggingPath,
      );
      return UserTaggingSettings.fromJson(
        resp.data ?? const <String, dynamic>{},
      );
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<UserTaggingSettings> updateTaggingSettings({
    String? taggingMethod,
    String? taggingAiConfigId,
    int? taggingMaxTags,
  }) async {
    try {
      final resp = await _apiDio.patch<Map<String, dynamic>>(
        AppConstants.aiTaggingPath,
        data: <String, dynamic>{
          'tagging_method': ?taggingMethod,
          'tagging_ai_config_id': ?taggingAiConfigId,
          'tagging_max_tags': ?taggingMaxTags,
        },
      );
      return UserTaggingSettings.fromJson(
        resp.data ?? const <String, dynamic>{},
      );
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<int> retagRecent() async {
    try {
      final resp = await _apiDio.post<Map<String, dynamic>>(
        AppConstants.aiTaggingRetagPath,
      );
      return (resp.data?['tagged_count'] as num?)?.toInt() ?? 0;
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<List<ApiTokenItem>> listTokens() async {
    try {
      final resp = await _apiDio.get<List<dynamic>>(AppConstants.authTokensPath);
      final list = resp.data ?? const <dynamic>[];
      return list
          .whereType<Map<String, dynamic>>()
          .map(ApiTokenItem.fromJson)
          .toList(growable: false);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<ApiTokenCreated> createToken({
    required String name,
    required List<String> scopes,
    int? expiresInDays,
  }) async {
    try {
      final resp = await _apiDio.post<Map<String, dynamic>>(
        AppConstants.authTokensPath,
        data: <String, dynamic>{
          'name': name.trim(),
          'scopes': scopes,
          'expires_in_days': ?expiresInDays,
        },
      );
      return ApiTokenCreated.fromJson(resp.data!);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<void> deleteToken(String tokenId) async {
    try {
      await _apiDio.delete<void>('${AppConstants.authTokensPath}/$tokenId');
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }
}

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SettingsRepository(ref.read(apiDioProvider)),
);
