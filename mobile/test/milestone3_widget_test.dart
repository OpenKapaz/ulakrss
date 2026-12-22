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
  testWidgets(
    'niches pending invite, chat read-only archive, and admin-managed AI settings',
    (tester) async {
      final tokenStorage = InMemoryTokenStorage();
      await tokenStorage.savePatToken('ulak_m3');
      final prefs = InMemoryAppPreferences(
        serverUrl: 'https://rss.example.com',
      );
      var inviteAccepted = false;

      final apiDio = Dio();
      apiDio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        final path = options.path;
        if (path.endsWith('/api/v1/auth/me')) {
          return jsonResponse(<String, dynamic>{
            'id': 'u1',
            'email': 'qa@ulakrss.local',
            'display_name': 'QA Tester',
            'role': 'user',
            'ai_managed_by_admin': true,
            'ai_group_name': 'Engineering',
            'effective_ai_label': 'Shared GPT-4o Mini',
            'effective_tagging_method': 'ai',
            'created_at': '2026-12-01T00:00:00Z',
          });
        }
        if (path.endsWith('/api/v1/niches/invites/inv-1/respond')) {
          inviteAccepted = true;
          return jsonResponse(<String, dynamic>{
            'share_id': 'inv-1',
            'niche_id': 'n-shared',
            'niche_name': 'Cloud Native Digest',
            'owner_id': 'u2',
            'owner_display_name': 'Colleague',
            'feed_count': 1,
            'status': 'accepted',
            'created_at': '2026-12-20T00:00:00Z',
          });
        }
        if (path.endsWith('/api/v1/niches')) {
          return jsonResponse(<String, dynamic>{
            'owned': <dynamic>[],
            'shared_with_me': inviteAccepted
                ? <Map<String, dynamic>>[
                    <String, dynamic>{
                      'id': 'n-shared',
                      'owner_id': 'u2',
                      'owner_display_name': 'Colleague',
                      'is_owner': false,
                      'share_id': 'inv-1',
                      'name': 'Cloud Native Digest',
                      'resolved_feeds': <dynamic>[],
                      'shares': <dynamic>[],
                      'created_at': '2026-12-20T00:00:00Z',
                      'updated_at': '2026-12-20T00:00:00Z',
                    },
                  ]
                : <dynamic>[],
            'pending_invites': inviteAccepted
                ? <dynamic>[]
                : <Map<String, dynamic>>[
                    <String, dynamic>{
                      'share_id': 'inv-1',
                      'niche_id': 'n-shared',
                      'niche_name': 'Cloud Native Digest',
                      'owner_id': 'u2',
                      'owner_display_name': 'Colleague',
                      'feed_count': 1,
                      'status': 'pending',
                      'created_at': '2026-12-20T00:00:00Z',
                    },
                  ],
          });
        }
        if (path.endsWith('/api/v1/chat/archives/arch-1')) {
          return jsonResponse(<String, dynamic>{
            'id': 'arch-1',
            'title': 'Kernel Q&A',
            'message_count': 2,
            'created_at': '2026-12-20T09:00:00Z',
            'messages': <Map<String, dynamic>>[
              <String, dynamic>{
                'role': 'user',
                'content': 'Summarize kernel updates',
                'sources': <dynamic>[],
              },
              <String, dynamic>{
                'role': 'assistant',
                'content': 'Scheduler latency improved.',
                'sources': <dynamic>[],
              },
            ],
          });
        }
        if (path.endsWith('/api/v1/chat/archives')) {
          return jsonResponse(<Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'arch-1',
              'title': 'Kernel Q&A',
              'message_count': 2,
              'created_at': '2026-12-20T09:00:00Z',
            },
          ]);
        }
        if (path.endsWith('/api/v1/queue')) {
          return jsonResponse(<String, dynamic>{
            'active_count': 0,
            'items': <dynamic>[],
          });
        }
        if (path.endsWith('/api/v1/dashboards') ||
            path.endsWith('/api/v1/subscriptions') ||
            path.endsWith('/api/v1/entries/tags')) {
          return jsonResponse(<dynamic>[]);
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

      // Niches tab shows pending invite and accepts it into Shared With Me.
      await tester.tap(find.text('Niches'));
      await tester.pumpAndSettle();
      expect(find.text('Pending Invites'), findsOneWidget);
      expect(find.text('Cloud Native Digest'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('accept_invite_inv-1')));
      await tester.pumpAndSettle();
      expect(inviteAccepted, isTrue);
      expect(find.text('Shared With Me'), findsOneWidget);
      expect(find.text('Read-only'), findsOneWidget);

      // Chat tab -> open read-only archive viewer.
      await tester.tap(find.text('Chat'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat_archives_button')));
      await tester.pumpAndSettle();
      expect(find.text('Kernel Q&A'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('chat_archive_arch-1')));
      await tester.pumpAndSettle();
      expect(
        find.text('Read-only archive snapshot — cannot be resumed.'),
        findsOneWidget,
      );
      expect(find.text('Scheduler latency improved.'), findsOneWidget);

      // Return to shell -> Settings -> AI Providers shows read-only managed card.
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byType(ListView).last,
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('settings_ai_tile')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_ai_tile')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('ai_managed_card')), findsOneWidget);
      expect(find.text('Managed by Administrator'), findsOneWidget);
      expect(find.text('Shared GPT-4o Mini'), findsOneWidget);
      expect(find.byKey(const Key('ai_config_add_button')), findsNothing);
    },
  );
}
