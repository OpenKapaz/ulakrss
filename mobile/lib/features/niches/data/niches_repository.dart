import 'package:dio/dio.dart';

import 'package:ulakrss/core/config/app_constants.dart';
import 'package:ulakrss/core/network/api_client.dart';
import 'package:ulakrss/features/niches/models/niche_models.dart';

/// Data layer for Niches CRUD and invite-based multi-user sharing.
class NichesRepository {
  NichesRepository(this._apiDio);

  final Dio _apiDio;

  Future<NicheListData> listNiches() async {
    try {
      final resp = await _apiDio.get<Map<String, dynamic>>(
        AppConstants.nichesPath,
      );
      return NicheListData.fromJson(resp.data ?? const <String, dynamic>{});
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<NicheDetail> createNiche(NicheDraft draft) async {
    try {
      final resp = await _apiDio.post<Map<String, dynamic>>(
        AppConstants.nichesPath,
        data: draft.toJson(),
      );
      final data = resp.data;
      if (data == null) {
        throw const ApiException('Server returned an empty niche response.');
      }
      return NicheDetail.fromJson(data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<NicheDetail> updateNiche(String nicheId, NicheDraft draft) async {
    try {
      final resp = await _apiDio.patch<Map<String, dynamic>>(
        '${AppConstants.nichesPath}/$nicheId',
        data: draft.toJson(),
      );
      final data = resp.data;
      if (data == null) {
        throw const ApiException('Server returned an empty niche response.');
      }
      return NicheDetail.fromJson(data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<void> deleteNiche(String nicheId) async {
    try {
      await _apiDio.delete<void>('${AppConstants.nichesPath}/$nicheId');
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<NicheShareItem> shareNiche(String nicheId, String email) async {
    try {
      final resp = await _apiDio.post<Map<String, dynamic>>(
        '${AppConstants.nichesPath}/$nicheId/shares',
        data: <String, dynamic>{'email': email.trim()},
      );
      final data = resp.data;
      if (data == null) {
        throw const ApiException('Server returned an empty share response.');
      }
      return NicheShareItem.fromJson(data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<void> removeShare(String nicheId, String shareId) async {
    try {
      await _apiDio.delete<void>(
        '${AppConstants.nichesPath}/$nicheId/shares/$shareId',
      );
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  Future<NicheInviteItem> respondToInvite(
    String shareId, {
    required bool accept,
  }) async {
    try {
      final resp = await _apiDio.post<Map<String, dynamic>>(
        '${AppConstants.nichesPath}/invites/$shareId/respond',
        data: <String, dynamic>{'action': accept ? 'accept' : 'decline'},
      );
      final data = resp.data;
      if (data == null) {
        throw const ApiException('Server returned an empty invite response.');
      }
      return NicheInviteItem.fromJson(data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }
}
