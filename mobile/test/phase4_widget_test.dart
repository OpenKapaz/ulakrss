import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ulakrss/core/platform/share_intent_service.dart';
import 'package:ulakrss/core/storage/offline_cache.dart';
import 'package:ulakrss/core/theme/app_theme.dart';
import 'package:ulakrss/core/theme/theme_provider.dart';
import 'package:ulakrss/features/auth/providers/auth_provider.dart';
import 'package:ulakrss/features/dashboards/models/dashboard_models.dart';
import 'package:ulakrss/features/dashboards/presentation/dashboards_screen.dart';
import 'package:ulakrss/features/reader/models/reader_models.dart';
import 'package:ulakrss/features/reader/models/reader_typography.dart';
import 'package:ulakrss/features/reader/presentation/article_reader_screen.dart';
import 'package:ulakrss/features/reader/presentation/reader_screen.dart';
import 'package:ulakrss/features/shell/presentation/app_shell.dart';

import 'helpers/fakes.dart';

class _FakeShareIntentService implements ShareIntentService {
  _FakeShareIntentService({this.initialUrl});

  String? initialUrl;
  final StreamController<String> _controller =
      StreamController<String>.broadcast();

  void emit(String url) => _controller.add(url);

  @override
  Future<String?> consumeInitialSharedUrl() async {
    final value = initialUrl;
    initialUrl = null;
    return value;
  }

  @override
  Stream<String> get sharedUrls => _controller.stream;

  @override
  void dispose() {
    unawaited(_controller.close());
  }
}

void main() {
  test('extractFirstHttpUrl extracts and trims shared URLs cleanly', () {
    expect(
      extractFirstHttpUrl('Check this out: https://example.com/blog/feed.xml).'),
      'https://example.com/blog/feed.xml',
    );
    expect(
      extractFirstHttpUrl('http://news.example.org/rss, great feed'),
      'http://news.example.org/rss',
    );
    expect(extractFirstHttpUrl('plain text without link'), isNull);
    expect(extractFirstHttpUrl('file:///etc/passwd'), isNull);
  });

  testWidgets('ArticleReaderScreen typography sheet persists preferences and resets', (tester) async {
    final prefs = InMemoryAppPreferences();
    final dio = Dio(BaseOptions(baseUrl: 'https://rss.example.com'));
    dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
      if (options.path.endsWith('/archive')) {
        return jsonResponse(<String, dynamic>{'detail': 'Not found'}, statusCode: 404);
      }
      return jsonResponse(<String, dynamic>{'status': 'ok'});
    });

    final entry = EntryItem(
      id: 'e-1',
      feedId: 'f-1',
      feedTitle: 'Tech Blog',
      guid: 'g-1',
      title: 'Typography Controls',
      contentHtml: '<p>Hello reader typography world.</p>',
      publishedAt: DateTime.utc(2026, 12, 22),
      createdAt: DateTime.utc(2026, 12, 22),
      isRead: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appPreferencesProvider.overrideWithValue(prefs),
          apiDioProvider.overrideWithValue(dio),
          offlineCacheStoreProvider.overrideWithValue(InMemoryOfflineCacheStore()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: ArticleReaderScreen(entry: entry),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('article_typography_button')));
    await tester.pumpAndSettle();

    expect(find.text('Typography'), findsOneWidget);
    await tester.tap(find.byKey(const Key('typography_increase_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Serif'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Relaxed'));
    await tester.pumpAndSettle();

    expect(prefs.readerTypography.fontSize, 17.0);
    expect(prefs.readerTypography.fontFamily, ReaderFontFamily.serif);
    expect(prefs.readerTypography.lineHeight, 1.88);

    await tester.tap(find.byKey(const Key('typography_reset_button')));
    await tester.pumpAndSettle();
    expect(prefs.readerTypography, const ReaderTypography());
  });

  testWidgets('ReaderScreen and DashboardsScreen display offline banners from cache', (tester) async {
    final dio = Dio(BaseOptions(baseUrl: 'https://rss.example.com'));
    dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    });

    final cache = InMemoryOfflineCacheStore(
      readerSnapshot: CachedReaderSnapshot(
        entries: <EntryItem>[
          EntryItem(
            id: 'e-1',
            feedId: 'f-1',
            feedTitle: 'Cached Feed',
            guid: 'g-1',
            title: 'Offline Cached Article',
            publishedAt: DateTime.utc(2026, 12, 22),
            createdAt: DateTime.utc(2026, 12, 22),
          ),
        ],
        subscriptions: const <SubscriptionItem>[],
        niches: const <NicheSummary>[],
        topTags: const <TagCountItem>[],
        stats: const EntryStats(totalUnread: 1),
        cachedAt: DateTime.utc(2026, 12, 22),
      ),
      pendingMutations: <PendingEntryMutation>[
        PendingEntryMutation(
          entryId: 'e-1',
          isRead: true,
          updatedAt: DateTime.utc(2026, 12, 22),
        ),
      ],
      dashboardsSnapshot: CachedDashboardsSnapshot(
        dashboards: <DashboardItem>[
          DashboardItem(
            id: 'd-1',
            title: 'Cached Briefing',
            prompt: 'Summary',
            isDefaultLanding: true,
            createdAt: DateTime.utc(2026, 12, 22),
            updatedAt: DateTime.utc(2026, 12, 22),
          ),
        ],
        snapshotsByDashboard: <String, List<DashboardSnapshotItem>>{
          'd-1': <DashboardSnapshotItem>[
            DashboardSnapshotItem(
              id: 's-1',
              dashboardId: 'd-1',
              periodStart: DateTime.utc(2026, 12, 21),
              periodEnd: DateTime.utc(2026, 12, 22),
              triggerType: 'on_demand',
              status: 'completed',
              digest: const DashboardDigest(headline: 'Offline Digest Headline'),
              createdAt: DateTime.utc(2026, 12, 22),
            ),
          ],
        },
        cachedAt: DateTime.utc(2026, 12, 22),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiDioProvider.overrideWithValue(dio),
          offlineCacheStoreProvider.overrideWithValue(cache),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ReaderScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('reader_offline_banner')), findsOneWidget);
    expect(find.textContaining('1 pending sync'), findsOneWidget);
    expect(find.text('Offline Cached Article'), findsOneWidget);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiDioProvider.overrideWithValue(dio),
          offlineCacheStoreProvider.overrideWithValue(cache),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const DashboardsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('dashboards_offline_banner')), findsOneWidget);
    expect(find.text('Offline Digest Headline'), findsOneWidget);
  });

  testWidgets('AppShell opens AddFeedSheet prefilled when a URL is shared', (tester) async {
    final shareService = _FakeShareIntentService(
      initialUrl: 'https://news.example.org/feed.xml',
    );
    final dio = Dio(BaseOptions(baseUrl: 'https://rss.example.com'));
    dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
      if (options.path == '/api/v1/subscriptions/discover') {
        return jsonResponse(<Map<String, dynamic>>[
          <String, dynamic>{
            'url': 'https://news.example.org/feed.xml',
            'title': 'Example News',
          },
        ]);
      }
      if (options.path == '/api/v1/dashboards') {
        return jsonResponse(<Map<String, dynamic>>[]);
      }
      if (options.path == '/api/v1/niches' ||
          options.path == '/api/v1/niches/invites' ||
          options.path == '/api/v1/subscriptions' ||
          options.path == '/api/v1/entries/tags' ||
          options.path == '/api/v1/chat/archives') {
        return jsonResponse(<Map<String, dynamic>>[]);
      }
      if (options.path == '/api/v1/queue' ||
          options.path == '/api/v1/entries') {
        return jsonResponse(<String, dynamic>{
          'items': <Map<String, dynamic>>[],
          'next_cursor': null,
          'has_more': false,
        });
      }
      if (options.path == '/api/v1/entries/stats') {
        return jsonResponse(<String, dynamic>{
          'total_unread': 0,
          'total_starred': 0,
          'unread_by_feed': <String, int>{},
          'unread_by_category': <String, int>{},
        });
      }
      return jsonResponse(<String, dynamic>{'status': 'ok'});
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiDioProvider.overrideWithValue(dio),
          appPreferencesProvider.overrideWithValue(
            InMemoryAppPreferences(serverUrl: 'https://rss.example.com'),
          ),
          offlineCacheStoreProvider.overrideWithValue(InMemoryOfflineCacheStore()),
          shareIntentServiceProvider.overrideWithValue(shareService),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const AppShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Add or Discover Feed'), findsOneWidget);
    expect(find.text('https://news.example.org/feed.xml'), findsWidgets);
    expect(find.text('Example News'), findsOneWidget);
  });
}
