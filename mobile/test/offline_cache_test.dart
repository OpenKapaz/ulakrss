import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ulakrss/core/storage/offline_cache.dart';
import 'package:ulakrss/features/dashboards/models/dashboard_models.dart';
import 'package:ulakrss/features/dashboards/providers/dashboards_provider.dart';
import 'package:ulakrss/features/reader/models/reader_models.dart';
import 'package:ulakrss/features/reader/providers/reader_provider.dart';
import 'package:ulakrss/features/auth/providers/auth_provider.dart';

import 'helpers/fakes.dart';

void main() {
  test('PendingEntryMutation merges read and star updates cleanly', () {
    final initial = PendingEntryMutation(
      entryId: 'e-1',
      isRead: true,
      updatedAt: DateTime.utc(2026, 12, 22),
    );
    final merged = initial.merge(isStarred: true);
    expect(merged.entryId, 'e-1');
    expect(merged.isRead, isTrue);
    expect(merged.isStarred, isTrue);

    final roundTrip = PendingEntryMutation.fromJson(merged.toJson());
    expect(roundTrip.entryId, 'e-1');
    expect(roundTrip.isRead, isTrue);
    expect(roundTrip.isStarred, isTrue);
  });

  test('ReaderController caches online data, serves offline filters, queues mutations, and syncs on reconnect', () async {
    var online = true;
    final syncedMutations = <Map<String, dynamic>>[];

    final entry1 = <String, dynamic>{
      'id': 'e-1',
      'feed_id': 'f-1',
      'feed_title': 'Kernel News',
      'guid': 'g-1',
      'title': 'Linux 6.18 Released',
      'url': 'https://example.com/linux',
      'content_html': '<p>Linux update</p>',
      'content_text': 'Linux update',
      'tags': <String>['linux', 'kernel'],
      'published_at': '2026-12-22T10:00:00Z',
      'created_at': '2026-12-22T10:00:00Z',
      'is_read': false,
      'is_starred': false,
    };
    final entry2 = <String, dynamic>{
      'id': 'e-2',
      'feed_id': 'f-2',
      'feed_title': 'Flutter Weekly',
      'guid': 'g-2',
      'title': 'Flutter 3.50 Tips',
      'url': 'https://example.com/flutter',
      'content_html': '<p>Dart tips</p>',
      'content_text': 'Dart tips',
      'tags': <String>['flutter'],
      'published_at': '2026-12-22T09:00:00Z',
      'created_at': '2026-12-22T09:00:00Z',
      'is_read': true,
      'is_starred': true,
    };

    final dio = Dio(BaseOptions(baseUrl: 'https://rss.example.com'));
    dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
      if (!online) {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        );
      }

      if (options.path == '/api/v1/subscriptions') {
        return jsonResponse(<Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'sub-1',
            'feed_id': 'f-1',
            'category': 'Systems',
            'created_at': '2026-12-20T00:00:00Z',
            'feed': <String, dynamic>{
              'id': 'f-1',
              'url': 'https://example.com/kernel.xml',
              'title': 'Kernel News',
            },
          },
          <String, dynamic>{
            'id': 'sub-2',
            'feed_id': 'f-2',
            'category': 'Mobile',
            'created_at': '2026-12-20T00:00:00Z',
            'feed': <String, dynamic>{
              'id': 'f-2',
              'url': 'https://example.com/flutter.xml',
              'title': 'Flutter Weekly',
            },
          },
        ]);
      }
      if (options.path == '/api/v1/niches') {
        return jsonResponse(<String, dynamic>{
          'owned': <Map<String, dynamic>>[],
          'shared_with_me': <Map<String, dynamic>>[],
          'pending_invites': <Map<String, dynamic>>[],
        });
      }
      if (options.path == '/api/v1/entries/tags') {
        return jsonResponse(<Map<String, dynamic>>[
          <String, dynamic>{'tag': 'linux', 'count': 1},
          <String, dynamic>{'tag': 'flutter', 'count': 1},
        ]);
      }
      if (options.path == '/api/v1/entries/stats') {
        return jsonResponse(<String, dynamic>{
          'total_unread': 1,
          'total_starred': 1,
          'unread_by_feed': <String, int>{'f-1': 1},
          'unread_by_category': <String, int>{'Systems': 1},
        });
      }
      if (options.path == '/api/v1/entries' && options.method == 'GET') {
        return jsonResponse(<String, dynamic>{
          'items': <Map<String, dynamic>>[entry1, entry2],
          'next_cursor': null,
          'has_more': false,
        });
      }
      if (options.path == '/api/v1/entries/e-1/state' &&
          options.method == 'PATCH') {
        syncedMutations.add(options.data as Map<String, dynamic>);
        return jsonResponse(<String, dynamic>{'status': 'ok'});
      }
      return jsonResponse(<String, dynamic>{'detail': 'Not found'}, statusCode: 404);
    });

    final cache = InMemoryOfflineCacheStore();
    final container = ProviderContainer(
      overrides: [
        apiDioProvider.overrideWithValue(dio),
        offlineCacheStoreProvider.overrideWithValue(cache),
      ],
    );
    addTearDown(container.dispose);

    // 1. Online initial load caches entries.
    container.read(readerControllerProvider);
    await container.read(readerControllerProvider.notifier).refreshAll();
    expect(cache.readerSnapshot?.entries.length, 2);
    expect(container.read(readerControllerProvider).isOffline, isFalse);

    // 2. Go offline: refresh falls back to cache.
    online = false;
    await container.read(readerControllerProvider.notifier).refreshAll();
    final offlineState = container.read(readerControllerProvider);
    expect(offlineState.isOffline, isTrue);
    expect(offlineState.entries.length, 2);

    // 3. Offline tag/unread filter works against cache.
    await container.read(readerControllerProvider.notifier).toggleUnreadOnly();
    expect(container.read(readerControllerProvider).entries.map((e) => e.id), ['e-1']);
    await container.read(readerControllerProvider.notifier).clearAllFilters();

    // 4. Queue offline read + star mutations on e-1.
    await container.read(readerControllerProvider.notifier).toggleRead('e-1', value: true);
    await container.read(readerControllerProvider.notifier).toggleStar('e-1', value: true);
    expect(container.read(readerControllerProvider).pendingSyncCount, 1);
    expect(cache.pendingMutations.single.isRead, isTrue);
    expect(cache.pendingMutations.single.isStarred, isTrue);

    // 5. Reconnect: pending mutation flushes and clears.
    online = true;
    await container.read(readerControllerProvider.notifier).refreshAll();
    expect(syncedMutations.length, 1);
    expect(syncedMutations.single['is_read'], isTrue);
    expect(syncedMutations.single['is_starred'], isTrue);
    expect(cache.pendingMutations, isEmpty);
    expect(container.read(readerControllerProvider).isOffline, isFalse);
    expect(container.read(readerControllerProvider).pendingSyncCount, 0);
  });

  test('DashboardsController falls back to cached digests when offline', () async {
    var online = true;
    final dio = Dio(BaseOptions(baseUrl: 'https://rss.example.com'));
    dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
      if (!online) {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        );
      }
      if (options.path == '/api/v1/dashboards') {
        return jsonResponse(<Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'd-1',
            'title': 'Daily Tech',
            'prompt': 'Summarize tech',
            'is_default_landing': true,
            'created_at': '2026-12-20T00:00:00Z',
            'updated_at': '2026-12-20T00:00:00Z',
          },
        ]);
      }
      if (options.path == '/api/v1/queue') {
        return jsonResponse(<String, dynamic>{'items': <Map<String, dynamic>>[]});
      }
      if (options.path == '/api/v1/dashboards/d-1/snapshots') {
        return jsonResponse(<String, dynamic>{
          'items': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 's-1',
              'dashboard_id': 'd-1',
              'period_start': '2026-12-21T00:00:00Z',
              'period_end': '2026-12-22T00:00:00Z',
              'trigger_type': 'on_demand',
              'status': 'completed',
              'content_json': <String, dynamic>{
                'headline': 'Cached Headline',
                'sections': <Map<String, dynamic>>[],
                'key_takeaways': <String>['Point 1'],
                'citations': <Map<String, dynamic>>[],
              },
              'created_at': '2026-12-22T08:00:00Z',
            },
          ],
        });
      }
      return jsonResponse(<String, dynamic>{'detail': 'Not found'}, statusCode: 404);
    });

    final cache = InMemoryOfflineCacheStore();
    final container = ProviderContainer(
      overrides: [
        apiDioProvider.overrideWithValue(dio),
        offlineCacheStoreProvider.overrideWithValue(cache),
      ],
    );
    addTearDown(container.dispose);

    await container.read(dashboardsControllerProvider.notifier).loadDashboards();
    expect(cache.dashboardsSnapshot?.dashboards.length, 1);
    expect(
      cache.dashboardsSnapshot?.snapshotsByDashboard['d-1']?.single.digest?.headline,
      'Cached Headline',
    );

    online = false;
    await container.read(dashboardsControllerProvider.notifier).loadDashboards();
    final state = container.read(dashboardsControllerProvider);
    expect(state.isOffline, isTrue);
    expect(state.dashboards.single.title, 'Daily Tech');
    expect(state.selectedSnapshotFor('d-1')?.digest?.headline, 'Cached Headline');
  });

  test('ReaderSnapshot & DashboardsSnapshot round-trip cleanly via JSON', () {
    final readerSnap = CachedReaderSnapshot(
      entries: <EntryItem>[
        EntryItem(
          id: 'e-1',
          feedId: 'f-1',
          guid: 'g-1',
          title: 'Title',
          publishedAt: DateTime.utc(2026, 12, 22),
          createdAt: DateTime.utc(2026, 12, 22),
        ),
      ],
      subscriptions: const <SubscriptionItem>[],
      niches: const <NicheSummary>[],
      topTags: const <TagCountItem>[TagCountItem(tag: 'ai', count: 3)],
      stats: const EntryStats(totalUnread: 1, totalStarred: 0),
      cachedAt: DateTime.utc(2026, 12, 22),
    );
    final decodedReader = CachedReaderSnapshot.fromJson(readerSnap.toJson());
    expect(decodedReader.entries.single.title, 'Title');
    expect(decodedReader.topTags.single.tag, 'ai');
    expect(decodedReader.stats.totalUnread, 1);

    final dashSnap = CachedDashboardsSnapshot(
      dashboards: <DashboardItem>[
        DashboardItem(
          id: 'd-1',
          title: 'Brief',
          prompt: 'Prompt',
          createdAt: DateTime.utc(2026, 12, 22),
          updatedAt: DateTime.utc(2026, 12, 22),
        ),
      ],
      snapshotsByDashboard: const <String, List<DashboardSnapshotItem>>{},
      cachedAt: DateTime.utc(2026, 12, 22),
    );
    final decodedDash = CachedDashboardsSnapshot.fromJson(dashSnap.toJson());
    expect(decodedDash.dashboards.single.title, 'Brief');
  });
}
