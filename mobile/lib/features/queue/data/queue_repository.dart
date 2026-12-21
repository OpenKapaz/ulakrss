import 'package:dio/dio.dart';

import 'package:ulakrss/core/config/app_constants.dart';
import 'package:ulakrss/core/network/api_client.dart';
import 'package:ulakrss/features/queue/models/queue_models.dart';

/// Data layer for user-scoped background action queue and cancellation.
class QueueRepository {
  QueueRepository(this._apiDio);

  final Dio _apiDio;

  Future<QueueListData> listQueue({
    String statusFilter = 'all',
    int limit = 50,
  }) async {
    try {
      final resp = await _apiDio.get<Map<String, dynamic>>(
        AppConstants.queuePath,
        queryParameters: <String, dynamic>{
          'status_filter': statusFilter,
          'limit': limit,
        },
      );
      return QueueListData.fromJson(resp.data ?? const <String, dynamic>{});
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<QueueItem> cancelItem(String kind, String itemId) async {
    try {
      final resp = await _apiDio.post<Map<String, dynamic>>(
        '${AppConstants.queuePath}/$kind/$itemId/cancel',
      );
      final data = resp.data;
      if (data == null) {
        throw const ApiException('Server returned an empty queue response.');
      }
      return QueueItem.fromJson(data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }
}
