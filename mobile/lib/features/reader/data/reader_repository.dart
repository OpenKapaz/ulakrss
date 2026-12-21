import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

import 'package:ulakrss/core/config/app_constants.dart';
import 'package:ulakrss/core/network/api_client.dart';
import 'package:ulakrss/features/reader/models/reader_models.dart';

/// Data layer for entries, cursor pagination, search, filters, state updates,
/// subscriptions, niches, tags, and PDF archive operations.
class ReaderRepository {
  ReaderRepository(this._apiDio);

  final Dio _apiDio;

  Future<CursorPageResult<EntryItem>> listEntries({
    int limit = 25,
    String? cursor,
    String? feedId,
    String? nicheId,
    String? category,
    List<String> tags = const <String>[],
    bool unreadOnly = false,
    bool starredOnly = false,
    String? query,
  }) async {
    try {
      final params = <String, dynamic>{
        'limit': limit,
        'unread_only': unreadOnly,
        'starred_only': starredOnly,
        'cursor': ?cursor,
        if (feedId != null && feedId.isNotEmpty) 'feed_id': feedId,
        if (nicheId != null && nicheId.isNotEmpty) 'niche_id': nicheId,
        if (category != null && category.isNotEmpty) 'category': category,
        if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
        if (tags.isNotEmpty)
          'tags': ListParam<String>(tags, ListFormat.multi),
      };

      final resp = await _apiDio.get<Map<String, dynamic>>(
        AppConstants.entriesPath,
        queryParameters: params,
      );
      final data = resp.data ?? const <String, dynamic>{};
      final rawItems = data['items'] as List<dynamic>? ?? const <dynamic>[];
      return CursorPageResult<EntryItem>(
        items: rawItems
            .whereType<Map<String, dynamic>>()
            .map(EntryItem.fromJson)
            .toList(growable: false),
        nextCursor: data['next_cursor'] as String?,
        hasMore: (data['has_more'] as bool?) ?? false,
      );
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<EntryItem> getEntry(String entryId) async {
    try {
      final resp = await _apiDio.get<Map<String, dynamic>>(
        '${AppConstants.entriesPath}/$entryId',
      );
      final data = resp.data;
      if (data == null) {
        throw const ApiException('Server returned an empty entry response.');
      }
      return EntryItem.fromJson(data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<void> updateEntryState(
    String entryId, {
    bool? isRead,
    bool? isStarred,
  }) async {
    try {
      await _apiDio.patch<Map<String, dynamic>>(
        '${AppConstants.entriesPath}/$entryId/state',
        data: <String, dynamic>{
          'is_read': ?isRead,
          'is_starred': ?isStarred,
        },
      );
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<int> bulkMarkRead({
    String? feedId,
    String? nicheId,
    String? category,
  }) async {
    try {
      final resp = await _apiDio.post<Map<String, dynamic>>(
        AppConstants.entriesMarkReadPath,
        data: <String, dynamic>{
          if (feedId != null && feedId.isNotEmpty) 'feed_id': feedId,
          if (nicheId != null && nicheId.isNotEmpty) 'niche_id': nicheId,
          if (category != null && category.isNotEmpty) 'category': category,
        },
      );
      return (resp.data?['updated_count'] as num?)?.toInt() ?? 0;
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<List<TagCountItem>> listEntryTags({int limit = 100}) async {
    try {
      final resp = await _apiDio.get<List<dynamic>>(
        AppConstants.entriesTagsPath,
        queryParameters: <String, dynamic>{'limit': limit},
      );
      final list = resp.data ?? const <dynamic>[];
      return list
          .whereType<Map<String, dynamic>>()
          .map(TagCountItem.fromJson)
          .toList(growable: false);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<EntryStats> getEntryStats() async {
    try {
      final resp = await _apiDio.get<Map<String, dynamic>>(
        AppConstants.entriesStatsPath,
      );
      return EntryStats.fromJson(resp.data ?? const <String, dynamic>{});
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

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

  Future<List<NicheSummary>> listNiches() async {
    try {
      final resp = await _apiDio.get<Map<String, dynamic>>(
        AppConstants.nichesPath,
      );
      final data = resp.data ?? const <String, dynamic>{};
      final owned = data['owned'] as List<dynamic>? ?? const <dynamic>[];
      final shared =
          data['shared_with_me'] as List<dynamic>? ?? const <dynamic>[];
      return <NicheSummary>[
        ...owned.whereType<Map<String, dynamic>>().map(NicheSummary.fromJson),
        ...shared.whereType<Map<String, dynamic>>().map(NicheSummary.fromJson),
      ];
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<EntryArchiveItem?> getArchiveStatus(String entryId) async {
    try {
      final resp = await _apiDio.get<Map<String, dynamic>>(
        '${AppConstants.entriesPath}/$entryId/archive',
      );
      final data = resp.data;
      if (data == null) return null;
      return EntryArchiveItem.fromJson(data);
    } on DioException catch (err) {
      if (err.response?.statusCode == 404) {
        return null;
      }
      throw ApiException.fromDioException(err);
    }
  }

  Future<EntryArchiveItem> triggerArchive(String entryId) async {
    try {
      final resp = await _apiDio.post<Map<String, dynamic>>(
        '${AppConstants.entriesPath}/$entryId/archive',
      );
      final data = resp.data;
      if (data == null) {
        throw const ApiException('Server returned an empty archive response.');
      }
      return EntryArchiveItem.fromJson(data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<File> downloadArchivePdf(
    String entryId, {
    Directory? targetDir,
  }) async {
    try {
      final resp = await _apiDio.get<List<int>>(
        '${AppConstants.entriesPath}/$entryId/archive/download',
        options: Options(
          responseType: ResponseType.bytes,
          headers: const <String, String>{'Accept': 'application/pdf'},
        ),
      );
      final bytes = resp.data;
      if (bytes == null || bytes.isEmpty) {
        throw const ApiException('Downloaded PDF archive was empty.');
      }
      final dir = targetDir ?? await getTemporaryDirectory();
      final file = File('${dir.path}/ulakrss-$entryId.pdf');
      await file.writeAsBytes(bytes, flush: true);
      return file;
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }
}
