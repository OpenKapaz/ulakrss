import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

import 'package:ulakrss/core/config/app_constants.dart';
import 'package:ulakrss/core/network/api_client.dart';
import 'package:ulakrss/features/feeds/models/feed_models.dart';
import 'package:ulakrss/features/reader/models/reader_models.dart';

/// Data layer for feed subscriptions, discovery, manual refresh, and OPML
/// import/export.
class FeedsRepository {
  FeedsRepository(this._apiDio);

  final Dio _apiDio;

  Future<List<SubscriptionItem>> listSubscriptions() async {
    try {
      final resp = await _apiDio.get<List<dynamic>>(
        AppConstants.subscriptionsPath,
      );
      final list = resp.data ?? const <dynamic>[];
      return list
          .whereType<Map<String, dynamic>>()
          .map(SubscriptionItem.fromJson)
          .toList(growable: false);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<SubscriptionItem> subscribe({
    required String url,
    String? customTitle,
    String? category,
    bool autoArchiveEnabled = false,
  }) async {
    try {
      final title = customTitle?.trim();
      final cat = category?.trim();
      final resp = await _apiDio.post<Map<String, dynamic>>(
        AppConstants.subscriptionsPath,
        data: <String, dynamic>{
          'url': url.trim(),
          if (title != null && title.isNotEmpty) 'custom_title': title,
          if (cat != null && cat.isNotEmpty) 'category': cat,
          'auto_archive_enabled': autoArchiveEnabled,
        },
      );
      final data = resp.data;
      if (data == null) {
        throw const ApiException('Server returned an empty subscription.');
      }
      return SubscriptionItem.fromJson(data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<SubscriptionItem> updateSubscription(
    String subscriptionId, {
    String? customTitle,
    String? category,
    bool? autoArchiveEnabled,
  }) async {
    try {
      final resp = await _apiDio.patch<Map<String, dynamic>>(
        '${AppConstants.subscriptionsPath}/$subscriptionId',
        data: <String, dynamic>{
          'custom_title': customTitle?.trim().isEmpty == true
              ? null
              : customTitle?.trim(),
          'category': category?.trim().isEmpty == true ? null : category?.trim(),
          'auto_archive_enabled': ?autoArchiveEnabled,
        },
      );
      final data = resp.data;
      if (data == null) {
        throw const ApiException('Server returned an empty subscription.');
      }
      return SubscriptionItem.fromJson(data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<void> unsubscribe(String subscriptionId) async {
    try {
      await _apiDio.delete<void>(
        '${AppConstants.subscriptionsPath}/$subscriptionId',
      );
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<FeedRefreshResult> refreshSubscription(String subscriptionId) async {
    try {
      final resp = await _apiDio.post<Map<String, dynamic>>(
        '${AppConstants.subscriptionsPath}/$subscriptionId/refresh',
      );
      return FeedRefreshResult.fromJson(resp.data ?? const <String, dynamic>{});
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<List<DiscoveredFeedItem>> discoverFeeds(String url) async {
    try {
      final resp = await _apiDio.post<List<dynamic>>(
        AppConstants.subscriptionsDiscoverPath,
        data: <String, dynamic>{'url': url.trim()},
      );
      final list = resp.data ?? const <dynamic>[];
      return list
          .whereType<Map<String, dynamic>>()
          .map(DiscoveredFeedItem.fromJson)
          .toList(growable: false);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<OpmlImportResult> importOpml(String opmlXml) async {
    try {
      final resp = await _apiDio.post<Map<String, dynamic>>(
        AppConstants.subscriptionsImportOpmlPath,
        data: <String, dynamic>{'opml_xml': opmlXml},
      );
      return OpmlImportResult.fromJson(resp.data ?? const <String, dynamic>{});
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<File> exportOpmlFile({Directory? targetDir}) async {
    try {
      final resp = await _apiDio.get<String>(
        AppConstants.subscriptionsExportOpmlPath,
        options: Options(
          responseType: ResponseType.plain,
          headers: const <String, String>{'Accept': 'application/xml'},
        ),
      );
      final xml = resp.data ?? '';
      if (xml.trim().isEmpty) {
        throw const ApiException('Exported OPML document was empty.');
      }
      final dir = targetDir ?? await getTemporaryDirectory();
      final file = File('${dir.path}/ulakrss-subscriptions.opml');
      await file.writeAsString(xml, flush: true);
      return file;
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }
}
