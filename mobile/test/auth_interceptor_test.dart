import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ulakrss/core/network/auth_interceptor.dart';
import 'package:ulakrss/core/network/sse_client.dart';

import 'helpers/fakes.dart';

void main() {
  const serverUrl = 'https://rss.example.com';

  Map<String, dynamic> fakeUserJson() => <String, dynamic>{
    'id': '00000000-0000-0000-0000-000000000001',
    'email': 'ada@example.com',
    'display_name': 'Ada Lovelace',
    'role': 'user',
    'ai_managed_by_admin': false,
    'effective_tagging_method': 'yake',
    'created_at': '2026-01-01T00:00:00Z',
  };

  group('AuthInterceptor', () {
    test('attaches Bearer access token on authenticated requests', () async {
      final storage = InMemoryTokenStorage();
      await storage.saveOidcTokens(
        accessToken: 'access-1',
        refreshToken: 'refresh-1',
      );

      final dio = Dio(BaseOptions(baseUrl: serverUrl));
      final retryDio = Dio(BaseOptions(baseUrl: serverUrl));
      final refreshDio = Dio();

      String? capturedAuth;
      dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        capturedAuth = options.headers['Authorization'] as String?;
        return jsonResponse(fakeUserJson());
      });

      dio.interceptors.add(
        AuthInterceptor(
          tokenStorage: storage,
          retryDio: retryDio,
          refreshDio: refreshDio,
          getServerUrl: () => serverUrl,
          onSessionExpired: () {},
        ),
      );

      final resp = await dio.get<Map<String, dynamic>>('/api/v1/auth/me');
      expect(resp.statusCode, 200);
      expect(capturedAuth, 'Bearer access-1');
    });

    test('refreshes token once on 401 and retries original request', () async {
      final storage = InMemoryTokenStorage();
      await storage.saveOidcTokens(
        accessToken: 'expired-access',
        refreshToken: 'refresh-1',
      );

      final dio = Dio(BaseOptions(baseUrl: serverUrl));
      final retryDio = Dio(BaseOptions(baseUrl: serverUrl));
      final refreshDio = Dio();

      var refreshCalls = 0;
      var expiredCalled = false;

      dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        if (options.headers['Authorization'] == 'Bearer expired-access') {
          return jsonResponse(<String, String>{'detail': 'expired'}, statusCode: 401);
        }
        return jsonResponse(fakeUserJson());
      });

      retryDio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        expect(options.headers['Authorization'], 'Bearer fresh-access');
        return jsonResponse(<String, dynamic>{'ok': true});
      });

      refreshDio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        refreshCalls++;
        expect(options.path, '$serverUrl/api/v1/auth/mobile/refresh');
        return jsonResponse(<String, dynamic>{
          'access_token': 'fresh-access',
          'refresh_token': 'refresh-2',
          'token_type': 'bearer',
          'expires_in': 900,
          'user': fakeUserJson(),
        });
      });

      dio.interceptors.add(
        AuthInterceptor(
          tokenStorage: storage,
          retryDio: retryDio,
          refreshDio: refreshDio,
          getServerUrl: () => serverUrl,
          onSessionExpired: () => expiredCalled = true,
        ),
      );

      final resp = await dio.get<Map<String, dynamic>>('/api/v1/entries');
      expect(resp.statusCode, 200);
      expect(resp.data?['ok'], isTrue);
      expect(refreshCalls, 1);
      expect(expiredCalled, isFalse);
      expect(await storage.readAccessToken(), 'fresh-access');
      expect(await storage.readRefreshToken(), 'refresh-2');
    });

    test(
      'serializes concurrent 401 responses into a single refresh request',
      () async {
        final storage = InMemoryTokenStorage();
        await storage.saveOidcTokens(
          accessToken: 'expired-access',
          refreshToken: 'refresh-1',
        );

        final dio = Dio(BaseOptions(baseUrl: serverUrl));
        final retryDio = Dio(BaseOptions(baseUrl: serverUrl));
        final refreshDio = Dio();

        var refreshCalls = 0;
        final refreshGate = Completer<void>();

        dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
          return jsonResponse(<String, String>{'detail': 'expired'}, statusCode: 401);
        });

        retryDio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
          expect(options.headers['Authorization'], 'Bearer fresh-access');
          return jsonResponse(<String, dynamic>{'path': options.path});
        });

        refreshDio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
          refreshCalls++;
          await refreshGate.future;
          return jsonResponse(<String, dynamic>{
            'access_token': 'fresh-access',
            'refresh_token': 'refresh-2',
            'token_type': 'bearer',
            'expires_in': 900,
            'user': fakeUserJson(),
          });
        });

        dio.interceptors.add(
          AuthInterceptor(
            tokenStorage: storage,
            retryDio: retryDio,
            refreshDio: refreshDio,
            getServerUrl: () => serverUrl,
            onSessionExpired: () {},
          ),
        );

        final futures = <Future<Response<Map<String, dynamic>>>>[
          dio.get<Map<String, dynamic>>('/api/v1/entries'),
          dio.get<Map<String, dynamic>>('/api/v1/dashboards'),
          dio.get<Map<String, dynamic>>('/api/v1/niches'),
        ];

        // Allow all three requests to hit 401 and enter the interceptor.
        await Future<void>.delayed(const Duration(milliseconds: 20));
        refreshGate.complete();

        final responses = await Future.wait(futures);
        expect(refreshCalls, 1);
        expect(responses.every((r) => r.statusCode == 200), isTrue);
        expect(await storage.readRefreshToken(), 'refresh-2');
      },
    );

    test('clears tokens and notifies expiry when refresh fails', () async {
      final storage = InMemoryTokenStorage();
      await storage.saveOidcTokens(
        accessToken: 'expired-access',
        refreshToken: 'revoked-refresh',
      );

      final dio = Dio(BaseOptions(baseUrl: serverUrl));
      final retryDio = Dio(BaseOptions(baseUrl: serverUrl));
      final refreshDio = Dio();
      var expiredCount = 0;

      dio.httpClientAdapter = CallbackHttpClientAdapter(
        (_) async => jsonResponse(<String, String>{'detail': 'expired'}, statusCode: 401),
      );
      refreshDio.httpClientAdapter = CallbackHttpClientAdapter(
        (_) async => jsonResponse(<String, String>{'detail': 'revoked'}, statusCode: 401),
      );

      dio.interceptors.add(
        AuthInterceptor(
          tokenStorage: storage,
          retryDio: retryDio,
          refreshDio: refreshDio,
          getServerUrl: () => serverUrl,
          onSessionExpired: () => expiredCount++,
        ),
      );

      await expectLater(
        () => dio.get<Map<String, dynamic>>('/api/v1/entries'),
        throwsA(isA<DioException>()),
      );
      expect(expiredCount, 1);
      expect(await storage.readAuthMode(), isNull);
      expect(await storage.readAccessToken(), isNull);
      expect(await storage.readRefreshToken(), isNull);
    });

    test('does not call refresh on 401 in PAT mode', () async {
      final storage = InMemoryTokenStorage();
      await storage.savePatToken('ulak_secret_pat');

      final dio = Dio(BaseOptions(baseUrl: serverUrl));
      final retryDio = Dio(BaseOptions(baseUrl: serverUrl));
      final refreshDio = Dio();
      var refreshCalls = 0;
      var expiredCalled = false;

      dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        expect(options.headers['Authorization'], 'Bearer ulak_secret_pat');
        return jsonResponse(<String, String>{'detail': 'invalid'}, statusCode: 401);
      });
      refreshDio.httpClientAdapter = CallbackHttpClientAdapter((_) async {
        refreshCalls++;
        return jsonResponse(<String, dynamic>{});
      });

      dio.interceptors.add(
        AuthInterceptor(
          tokenStorage: storage,
          retryDio: retryDio,
          refreshDio: refreshDio,
          getServerUrl: () => serverUrl,
          onSessionExpired: () => expiredCalled = true,
        ),
      );

      await expectLater(
        () => dio.get<Map<String, dynamic>>('/api/v1/auth/me'),
        throwsA(isA<DioException>()),
      );
      expect(refreshCalls, 0);
      expect(expiredCalled, isTrue);
      expect(await storage.readPatToken(), isNull);
    });

    test('retries ResponseType.stream POST cleanly after 401 token refresh', () async {
      final storage = InMemoryTokenStorage();
      await storage.saveOidcTokens(
        accessToken: 'expired-access',
        refreshToken: 'refresh-1',
      );

      final dio = Dio(BaseOptions(baseUrl: serverUrl));
      final retryDio = Dio(BaseOptions(baseUrl: serverUrl));
      final refreshDio = Dio();

      dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        return jsonResponse(
          <String, String>{'detail': 'expired'},
          statusCode: 401,
        );
      });
      retryDio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        expect(options.headers['Authorization'], 'Bearer fresh-access');
        return ResponseBody(
          Stream<Uint8List>.value(
            Uint8List.fromList(
              utf8.encode('event: delta\ndata: {"content":"retried"}\n\n'),
            ),
          ),
          200,
          headers: <String, List<String>>{
            Headers.contentTypeHeader: <String>['text/event-stream'],
          },
        );
      });
      refreshDio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        return jsonResponse(<String, dynamic>{
          'access_token': 'fresh-access',
          'refresh_token': 'refresh-2',
          'token_type': 'bearer',
          'expires_in': 900,
          'user': fakeUserJson(),
        });
      });

      dio.interceptors.add(
        AuthInterceptor(
          tokenStorage: storage,
          retryDio: retryDio,
          refreshDio: refreshDio,
          getServerUrl: () => serverUrl,
          onSessionExpired: () {},
        ),
      );

      final events = await SseClient(
        dio,
      ).postStream('/api/v1/chat/stream', data: <String, dynamic>{}).toList();
      expect(events, hasLength(1));
      expect(events.single.tryDecodeJsonMap()?['content'], 'retried');
    });
  });
}
