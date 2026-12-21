import 'package:dio/dio.dart';

import 'package:ulakrss/core/config/app_constants.dart';
import 'package:ulakrss/core/network/api_client.dart';
import 'package:ulakrss/core/network/sse_client.dart';
import 'package:ulakrss/features/dashboards/models/dashboard_models.dart';

/// Data layer for Smart Dashboards CRUD, reordering, snapshot history, and SSE
/// refresh streaming.
class DashboardsRepository {
  DashboardsRepository(this._apiDio) : _sseClient = SseClient(_apiDio);

  final Dio _apiDio;
  final SseClient _sseClient;

  Future<List<DashboardItem>> listDashboards() async {
    try {
      final resp = await _apiDio.get<List<dynamic>>(
        AppConstants.dashboardsPath,
      );
      final list = resp.data ?? const <dynamic>[];
      return list
          .whereType<Map<String, dynamic>>()
          .map(DashboardItem.fromJson)
          .toList(growable: false);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<DashboardItem> createDashboard(DashboardDraft draft) async {
    try {
      final resp = await _apiDio.post<Map<String, dynamic>>(
        AppConstants.dashboardsPath,
        data: draft.toJson(),
      );
      final data = resp.data;
      if (data == null) {
        throw const ApiException('Server returned an empty dashboard response.');
      }
      return DashboardItem.fromJson(data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<DashboardItem> updateDashboard(
    String dashboardId,
    DashboardDraft draft,
  ) async {
    try {
      final resp = await _apiDio.patch<Map<String, dynamic>>(
        '${AppConstants.dashboardsPath}/$dashboardId',
        data: draft.toJson(),
      );
      final data = resp.data;
      if (data == null) {
        throw const ApiException('Server returned an empty dashboard response.');
      }
      return DashboardItem.fromJson(data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<void> deleteDashboard(String dashboardId) async {
    try {
      await _apiDio.delete<void>('${AppConstants.dashboardsPath}/$dashboardId');
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<List<DashboardItem>> reorderDashboards(
    List<String> dashboardIds,
  ) async {
    try {
      final resp = await _apiDio.put<List<dynamic>>(
        AppConstants.dashboardsReorderPath,
        data: <String, dynamic>{'dashboard_ids': dashboardIds},
      );
      final list = resp.data ?? const <dynamic>[];
      return list
          .whereType<Map<String, dynamic>>()
          .map(DashboardItem.fromJson)
          .toList(growable: false);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<List<DashboardSnapshotItem>> listSnapshots(
    String dashboardId, {
    int limit = 20,
    String? cursor,
  }) async {
    try {
      final resp = await _apiDio.get<Map<String, dynamic>>(
        '${AppConstants.dashboardsPath}/$dashboardId/snapshots',
        queryParameters: <String, dynamic>{
          'limit': limit,
          'cursor': ?cursor,
        },
      );
      final items = resp.data?['items'] as List<dynamic>? ?? const <dynamic>[];
      return items
          .whereType<Map<String, dynamic>>()
          .map(DashboardSnapshotItem.fromJson)
          .toList(growable: false);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<DashboardRefreshResult> refreshDashboard(String dashboardId) async {
    try {
      final resp = await _apiDio.post<Map<String, dynamic>>(
        '${AppConstants.dashboardsPath}/$dashboardId/refresh',
      );
      final data = resp.data;
      if (data == null) {
        throw const ApiException('Server returned an empty refresh response.');
      }
      return DashboardRefreshResult.fromJson(data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<DashboardSnapshotItem> cancelSnapshot(String snapshotId) async {
    try {
      final resp = await _apiDio.post<Map<String, dynamic>>(
        '${AppConstants.snapshotsPath}/$snapshotId/cancel',
      );
      final data = resp.data;
      if (data == null) {
        throw const ApiException('Server returned an empty snapshot response.');
      }
      return DashboardSnapshotItem.fromJson(data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<void> deleteSnapshot(String snapshotId) async {
    try {
      await _apiDio.delete<void>('${AppConstants.snapshotsPath}/$snapshotId');
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  /// Streams active queue items to hydrate in-flight dashboard jobs on boot.
  Future<Map<String, ActiveDashboardJob>> fetchActiveDashboardJobs() async {
    try {
      final resp = await _apiDio.get<Map<String, dynamic>>(
        AppConstants.queuePath,
        queryParameters: const <String, dynamic>{
          'status_filter': 'active',
          'limit': 50,
        },
      );
      final items = resp.data?['items'] as List<dynamic>? ?? const <dynamic>[];
      final jobs = <String, ActiveDashboardJob>{};
      for (final raw in items.whereType<Map<String, dynamic>>()) {
        if (raw['kind'] == 'dashboard_digest') {
          final targetId = raw['target_id'] as String?;
          final id = raw['id'] as String?;
          final status = raw['status'] as String?;
          final isActive = status == 'pending' || status == 'generating';
          if (targetId != null &&
              id != null &&
              status != null &&
              isActive &&
              !jobs.containsKey(targetId)) {
            jobs[targetId] = ActiveDashboardJob(snapshotId: id, status: status);
          }
        }
      }
      return jobs;
    } on DioException {
      // Queue hydration is best-effort.
      return const <String, ActiveDashboardJob>{};
    }
  }

  /// Streams progress updates for a queued/generating snapshot via SSE.
  Stream<SnapshotStreamUpdate> streamSnapshot(
    String snapshotId, {
    CancelToken? cancelToken,
  }) async* {
    final stream = _sseClient.getStream(
      '${AppConstants.snapshotsPath}/$snapshotId/stream',
      cancelToken: cancelToken,
    );

    await for (final event in stream) {
      final payload = event.tryDecodeJsonMap();
      if (payload == null) continue;

      switch (event.event) {
        case 'status':
          yield SnapshotStatusUpdate(
            snapshotId: (payload['snapshot_id'] as String?) ?? snapshotId,
            status: (payload['status'] as String?) ?? 'generating',
          );
        case 'snapshot':
          yield SnapshotCompletedUpdate(
            DashboardSnapshotItem.fromJson(payload),
          );
        case 'timeout':
          yield SnapshotTimeoutUpdate(
            snapshotId: (payload['snapshot_id'] as String?) ?? snapshotId,
            status: (payload['status'] as String?) ?? 'generating',
          );
        case 'error':
          yield SnapshotErrorUpdate(
            (payload['detail'] as String?) ?? 'Snapshot stream error.',
          );
      }
    }
  }
}
