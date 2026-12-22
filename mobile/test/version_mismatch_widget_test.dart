import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ulakrss/app.dart';
import 'package:ulakrss/core/config/app_constants.dart';
import 'package:ulakrss/core/storage/offline_cache.dart';
import 'package:ulakrss/core/theme/theme_provider.dart';
import 'package:ulakrss/features/auth/data/web_auth_launcher.dart';
import 'package:ulakrss/features/auth/providers/auth_provider.dart';

import 'helpers/fakes.dart';

class _UnusedLauncher implements WebAuthLauncher {
  @override
  Future<String> authenticate({
    required String url,
    required String callbackUrlScheme,
  }) => throw UnimplementedError();
}

Future<void> _pumpAuthenticatedApp(
  WidgetTester tester, {
  required String serverVersion,
}) async {
  final tokenStorage = InMemoryTokenStorage();
  await tokenStorage.savePatToken('ulak_version_test');
  final prefs = InMemoryAppPreferences(serverUrl: 'https://rss.example.com');

  final publicDio = Dio();
  publicDio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
    if (options.path.endsWith(AppConstants.healthPath)) {
      return jsonResponse(<String, dynamic>{
        'status': 'ok',
        'version': serverVersion,
        'database_dialect': 'postgresql',
      });
    }
    return jsonResponse(<String, String>{'detail': 'Not found'}, statusCode: 404);
  });

  final apiDio = Dio();
  apiDio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
    final path = options.path;
    if (path.endsWith('/api/v1/auth/me')) {
      return jsonResponse(<String, dynamic>{
        'id': 'u1',
        'email': 'ada@example.com',
        'display_name': 'Ada Lovelace',
        'role': 'user',
        'ai_managed_by_admin': false,
        'effective_tagging_method': 'yake',
        'created_at': '2026-12-01T00:00:00Z',
      });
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
    return jsonResponse(<String, String>{'detail': 'Not found'}, statusCode: 404);
  });

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        tokenStorageProvider.overrideWithValue(tokenStorage),
        appPreferencesProvider.overrideWithValue(prefs),
        offlineCacheStoreProvider.overrideWithValue(InMemoryOfflineCacheStore()),
        publicDioProvider.overrideWithValue(publicDio),
        apiDioProvider.overrideWithValue(apiDio),
        retryDioProvider.overrideWithValue(Dio()),
        webAuthLauncherProvider.overrideWithValue(_UnusedLauncher()),
      ],
      child: const UlakRssApp(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'shows Settings nav badge and mismatch warning banner when versions differ',
    (tester) async {
      await _pumpAuthenticatedApp(tester, serverVersion: '9.9.9');

      final badgeFinder = find.byKey(const Key('settings_version_badge'));
      expect(badgeFinder, findsOneWidget);
      expect(tester.widget<Badge>(badgeFinder).isLabelVisible, isTrue);

      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('version_mismatch_banner')), findsOneWidget);
      expect(find.text('App version mismatch'), findsOneWidget);
      expect(
        find.textContaining('v${AppConstants.appVersion}'),
        findsWidgets,
      );
      expect(find.textContaining('v9.9.9'), findsWidgets);
      expect(
        find.byKey(const Key('version_mismatch_update_button')),
        findsOneWidget,
      );
      expect(find.text('Server version'), findsOneWidget);
      expect(find.text('v9.9.9'), findsOneWidget);
    },
  );

  testWidgets(
    'hides Settings nav badge and warning banner when versions match',
    (tester) async {
      await _pumpAuthenticatedApp(
        tester,
        serverVersion: AppConstants.appVersion,
      );

      final badgeFinder = find.byKey(const Key('settings_version_badge'));
      expect(badgeFinder, findsOneWidget);
      expect(tester.widget<Badge>(badgeFinder).isLabelVisible, isFalse);

      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('version_mismatch_banner')), findsNothing);
      expect(find.text('Server version'), findsOneWidget);
      expect(find.text('v${AppConstants.appVersion}'), findsOneWidget);
    },
  );
}
