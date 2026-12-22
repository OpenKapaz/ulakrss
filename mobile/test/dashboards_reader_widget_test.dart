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

class _UnusedLauncher implements WebAuthLauncher {
  @override
  Future<String> authenticate({
    required String url,
    required String callbackUrlScheme,
  }) => throw UnimplementedError();
}

void main() {
  Map<String, dynamic> fakeUser() => <String, dynamic>{
    'id': 'user-1',
    'email': 'qa@ulakrss.local',
    'display_name': 'QA Tester',
    'role': 'user',
    'ai_managed_by_admin': false,
    'effective_tagging_method': 'yake',
    'created_at': '2026-12-01T00:00:00Z',
  };

  Map<String, dynamic> fakeEntry() => <String, dynamic>{
    'id': 'entry-1',
    'feed_id': 'feed-1',
    'feed_title': 'Linux Weekly',
    'guid': 'guid-1',
    'title': 'Kernel 7.4 Released',
    'url': 'https://example.com/kernel',
    'author': 'Editor',
    'content_html': '<p>Big <strong>performance</strong> improvements.</p>',
    'content_text': 'Big performance improvements.',
    'tags': <String>['linux', 'kernel'],
    'published_at': '2026-12-20T08:00:00Z',
    'created_at': '2026-12-20T08:00:00Z',
    'is_read': false,
    'is_starred': false,
  };

  Dio buildMockApiDio() {
    final dio = Dio();
    dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
      final path = options.path;
      if (path.endsWith('/api/v1/auth/me')) {
        return jsonResponse(fakeUser());
      }
      if (path.endsWith('/api/v1/queue')) {
        return jsonResponse(<String, dynamic>{'items': <dynamic>[]});
      }
      if (path.endsWith('/api/v1/dashboards')) {
        return jsonResponse(<Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'dash-1',
            'title': 'Daily Tech Briefing',
            'prompt': 'Summarize tech news.',
            'position': 0,
            'is_default_landing': true,
            'timeframe_days': 7,
            'auto_schedule_enabled': false,
            'created_at': '2026-12-01T00:00:00Z',
            'updated_at': '2026-12-01T00:00:00Z',
          },
        ]);
      }
      if (path.endsWith('/api/v1/dashboards/dash-1/snapshots')) {
        return jsonResponse(<String, dynamic>{
          'items': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'snap-latest',
              'dashboard_id': 'dash-1',
              'period_start': '2026-12-13T00:00:00Z',
              'period_end': '2026-12-20T00:00:00Z',
              'trigger_type': 'on_demand',
              'status': 'completed',
              'model_used': 'gpt-4o-mini',
              'content_json': <String, dynamic>{
                'headline': 'Latest Digest Headline',
                'key_takeaways': <String>['Key point alpha'],
                'sections': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'heading': 'Linux Updates',
                    'summary': 'Kernel 7.4 landed.',
                    'citation_entry_ids': <String>['entry-1'],
                  },
                ],
                'citations': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'entry_id': 'entry-1',
                    'title': 'Kernel 7.4 Released',
                    'url': 'https://example.com/kernel',
                  },
                ],
              },
              'created_at': '2026-12-20T10:00:00Z',
            },
            <String, dynamic>{
              'id': 'snap-old',
              'dashboard_id': 'dash-1',
              'period_start': '2026-12-06T00:00:00Z',
              'period_end': '2026-12-13T00:00:00Z',
              'trigger_type': 'scheduled',
              'status': 'completed',
              'content_json': <String, dynamic>{
                'headline': 'Older Digest Headline',
                'key_takeaways': <String>[],
                'sections': <dynamic>[],
                'citations': <dynamic>[],
              },
              'created_at': '2026-12-13T10:00:00Z',
            },
          ],
          'has_more': false,
        });
      }
      if (path.endsWith('/api/v1/subscriptions')) {
        return jsonResponse(<dynamic>[]);
      }
      if (path.endsWith('/api/v1/niches')) {
        return jsonResponse(<String, dynamic>{
          'owned': <dynamic>[],
          'shared_with_me': <dynamic>[],
          'pending_invites': <dynamic>[],
        });
      }
      if (path.endsWith('/api/v1/entries/tags')) {
        return jsonResponse(<Map<String, dynamic>>[
          <String, dynamic>{'tag': 'linux', 'count': 1},
        ]);
      }
      if (path.endsWith('/api/v1/entries/stats')) {
        return jsonResponse(<String, dynamic>{
          'total_unread': 1,
          'total_starred': 0,
          'unread_by_feed': <String, int>{'feed-1': 1},
          'unread_by_category': <String, int>{'Tech': 1},
        });
      }
      if (path.endsWith('/api/v1/entries/entry-1/state')) {
        return jsonResponse(<String, dynamic>{
          'entry_id': 'entry-1',
          'is_read': true,
          'is_starred': false,
          'updated_at': '2026-12-20T10:00:00Z',
        });
      }
      if (path.endsWith('/api/v1/entries/entry-1/archive')) {
        return jsonResponse(<String, String>{'detail': 'Not found'}, statusCode: 404);
      }
      if (path.endsWith('/api/v1/entries/entry-1')) {
        return jsonResponse(fakeEntry());
      }
      if (path.endsWith('/api/v1/entries')) {
        return jsonResponse(<String, dynamic>{
          'items': <Map<String, dynamic>>[fakeEntry()],
          'next_cursor': null,
          'has_more': false,
        });
      }
      return jsonResponse(<String, String>{'detail': 'Not found'}, statusCode: 404);
    });
    return dio;
  }

  testWidgets(
    'dashboards digest, snapshot switcher, citation -> article reader, and reader tab',
    (tester) async {
      final tokenStorage = InMemoryTokenStorage();
      await tokenStorage.savePatToken('ulak_qa');
      final prefs = InMemoryAppPreferences(
        serverUrl: 'https://rss.example.com',
      );
      final apiDio = buildMockApiDio();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tokenStorageProvider.overrideWithValue(tokenStorage),
            appPreferencesProvider.overrideWithValue(prefs),
            offlineCacheStoreProvider.overrideWithValue(
              InMemoryOfflineCacheStore(),
            ),
            publicDioProvider.overrideWithValue(Dio()),
            apiDioProvider.overrideWithValue(apiDio),
            retryDioProvider.overrideWithValue(Dio()),
            webAuthLauncherProvider.overrideWithValue(_UnusedLauncher()),
          ],
          child: const UlakRssApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Default landing Smart Dashboards view shows latest digest.
      expect(find.text('Daily Tech Briefing'), findsWidgets);
      expect(find.text('Latest Digest Headline'), findsOneWidget);
      expect(find.text('Key point alpha'), findsOneWidget);

      // Switch to older snapshot.
      await tester.tap(find.byKey(const ValueKey<String>('snap_chip_snap-old')));
      await tester.pumpAndSettle();
      expect(find.text('Older Digest Headline'), findsOneWidget);

      // Switch back to latest and tap citation -> opens ArticleReaderScreen.
      await tester.tap(
        find.byKey(const ValueKey<String>('snap_chip_snap-latest')),
      );
      await tester.pumpAndSettle();
      await tester.drag(
        find.byType(ListView).first,
        const Offset(0, -600),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey<String>('citation_entry-1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('citation_entry-1')));
      await tester.pumpAndSettle();

      expect(find.text('Kernel 7.4 Released'), findsOneWidget);
      expect(find.text('Archive PDF'), findsOneWidget);

      // Go back to shell and switch to Reader tab.
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reader'));
      await tester.pumpAndSettle();

      expect(find.text('Kernel 7.4 Released'), findsOneWidget);
      expect(find.text('#linux'), findsOneWidget);
    },
  );
}
