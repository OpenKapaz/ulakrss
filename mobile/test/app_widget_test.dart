import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ulakrss/app.dart';
import 'package:ulakrss/core/storage/offline_cache.dart';
import 'package:ulakrss/core/theme/theme_provider.dart';
import 'package:ulakrss/features/auth/data/web_auth_launcher.dart';
import 'package:ulakrss/features/auth/providers/auth_provider.dart';

import 'helpers/fakes.dart';

class _UnusedWebAuthLauncher implements WebAuthLauncher {
  @override
  Future<String> authenticate({
    required String url,
    required String callbackUrlScheme,
  }) {
    throw UnimplementedError();
  }
}

void main() {
  Map<String, dynamic> fakeUserJson() => <String, dynamic>{
    'id': '00000000-0000-0000-0000-000000000001',
    'email': 'ada@example.com',
    'display_name': 'Ada Lovelace',
    'role': 'user',
    'ai_managed_by_admin': false,
    'effective_tagging_method': 'yake',
    'created_at': '2026-01-01T00:00:00Z',
  };

  testWidgets(
    'server setup -> PAT sign-in -> dashboards shell -> theme toggle -> sign out',
    (tester) async {
      final tokenStorage = InMemoryTokenStorage();
      final prefs = InMemoryAppPreferences();

      final publicDio = Dio();
      final apiDio = Dio();
      final retryDio = Dio();

      publicDio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        if (options.path.endsWith('/api/v1/health')) {
          return jsonResponse(<String, dynamic>{
            'status': 'ok',
            'version': '1.0.0-beta.3',
            'database_dialect': 'sqlite',
          });
        }
        return jsonResponse(<String, String>{'detail': 'Not found'}, statusCode: 404);
      });

      apiDio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        final path = options.path;
        if (path.endsWith('/api/v1/auth/me') &&
            options.headers['Authorization'] == 'Bearer ulak_valid_pat') {
          return jsonResponse(fakeUserJson());
        }
        if (path.endsWith('/api/v1/dashboards') ||
            path.endsWith('/api/v1/subscriptions') ||
            path.endsWith('/api/v1/entries/tags')) {
          return jsonResponse(<dynamic>[]);
        }
        if (path.endsWith('/api/v1/queue')) {
          return jsonResponse(<String, dynamic>{'items': <dynamic>[]});
        }
        if (path.endsWith('/api/v1/niches')) {
          return jsonResponse(<String, dynamic>{
            'owned': <dynamic>[],
            'shared_with_me': <dynamic>[],
            'pending_invites': <dynamic>[],
          });
        }
        if (path.endsWith('/api/v1/entries/stats')) {
          return jsonResponse(<String, dynamic>{
            'total_unread': 0,
            'total_starred': 0,
            'unread_by_feed': <String, int>{},
            'unread_by_category': <String, int>{},
          });
        }
        if (path.endsWith('/api/v1/entries')) {
          return jsonResponse(<String, dynamic>{
            'items': <dynamic>[],
            'next_cursor': null,
            'has_more': false,
          });
        }
        return jsonResponse(<String, String>{'detail': 'Unauthorized'}, statusCode: 401);
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tokenStorageProvider.overrideWithValue(tokenStorage),
            appPreferencesProvider.overrideWithValue(prefs),
            offlineCacheStoreProvider.overrideWithValue(
              InMemoryOfflineCacheStore(),
            ),
            publicDioProvider.overrideWithValue(publicDio),
            apiDioProvider.overrideWithValue(apiDio),
            retryDioProvider.overrideWithValue(retryDio),
            webAuthLauncherProvider.overrideWithValue(_UnusedWebAuthLauncher()),
          ],
          child: const UlakRssApp(),
        ),
      );

      await tester.pumpAndSettle();

      // Starts on Server Setup screen when no server URL is stored.
      expect(find.text('Connect to your server'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('server_url_field')),
        'rss.example.com',
      );
      await tester.tap(find.byKey(const Key('connect_server_button')));
      await tester.pumpAndSettle();

      // Transitions to Login screen with verified server URL & version.
      expect(find.text('Sign in to UlakRSS'), findsOneWidget);
      expect(find.text('https://rss.example.com'), findsOneWidget);
      expect(find.text('v1.0.0-beta.3'), findsOneWidget);

      // Sign in with a valid PAT.
      await tester.enterText(
        find.byKey(const Key('pat_token_field')),
        'ulak_valid_pat',
      );
      await tester.tap(find.byKey(const Key('pat_signin_button')));
      await tester.pumpAndSettle();

      // Defaults to Smart Dashboards landing tab.
      expect(find.text('Smart Dashboards'), findsOneWidget);
      expect(find.text('No Smart Dashboards yet'), findsOneWidget);
      expect(await tokenStorage.readPatToken(), 'ulak_valid_pat');

      // Navigate to Settings tab.
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();

      expect(find.text('Ada Lovelace'), findsOneWidget);
      expect(find.text('Personal Access Token'), findsOneWidget);

      // Switch theme to Dark.
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(await prefs.readThemeMode(), ThemeMode.dark);

      // Sign out returns to Login screen and clears credentials.
      await tester.drag(
        find.byType(ListView).last,
        const Offset(0, -400),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('sign_out_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sign_out_button')));
      await tester.pumpAndSettle();

      expect(find.text('Sign in to UlakRSS'), findsOneWidget);
      expect(await tokenStorage.readPatToken(), isNull);
    },
  );
}
