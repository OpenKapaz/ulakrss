import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ulakrss/features/niches/data/niches_repository.dart';
import 'package:ulakrss/features/niches/models/niche_models.dart';

import 'helpers/fakes.dart';

void main() {
  Map<String, dynamic> fakeNicheJson({
    required String id,
    required String name,
    bool isOwner = true,
  }) => <String, dynamic>{
    'id': id,
    'owner_id': 'owner-1',
    'owner_email': 'owner@example.com',
    'owner_display_name': 'Owner',
    'is_owner': isOwner,
    'share_id': isOwner ? null : 'share-1',
    'name': name,
    'description': 'Dynamic stream',
    'feed_ids': <String>[],
    'categories': <String>['Tech'],
    'tags': <String>['ai'],
    'resolved_feeds': <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'f1',
        'url': 'https://example.com/rss',
        'title': 'Example Feed',
        'failure_count': 0,
      },
    ],
    'shares': <Map<String, dynamic>>[],
    'created_at': '2026-12-01T00:00:00Z',
    'updated_at': '2026-12-01T00:00:00Z',
  };

  group('NichesRepository', () {
    test('lists owned, shared, and pending invites', () async {
      final dio = Dio();
      dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        expect(options.path, '/api/v1/niches');
        return jsonResponse(<String, dynamic>{
          'owned': <Map<String, dynamic>>[
            fakeNicheJson(id: 'n1', name: 'My Niche'),
          ],
          'shared_with_me': <Map<String, dynamic>>[
            fakeNicheJson(id: 'n2', name: 'Shared Niche', isOwner: false),
          ],
          'pending_invites': <Map<String, dynamic>>[
            <String, dynamic>{
              'share_id': 's9',
              'niche_id': 'n3',
              'niche_name': 'Cloud Radar',
              'owner_id': 'u2',
              'owner_display_name': 'Colleague',
              'feed_count': 2,
              'status': 'pending',
              'created_at': '2026-12-20T00:00:00Z',
            },
          ],
        });
      });

      final repo = NichesRepository(dio);
      final data = await repo.listNiches();
      expect(data.owned.single.name, 'My Niche');
      expect(data.sharedWithMe.single.isOwner, isFalse);
      expect(data.pendingInvites.single.shareId, 's9');
      expect(data.pendingInvites.single.feedCount, 2);
    });

    test('creates, shares, and responds to invites', () async {
      final dio = Dio();
      dio.httpClientAdapter = CallbackHttpClientAdapter((options) async {
        if (options.method == 'POST' && options.path == '/api/v1/niches') {
          return jsonResponse(
            fakeNicheJson(id: 'n1', name: 'AI Slice'),
            statusCode: 201,
          );
        }
        if (options.method == 'POST' &&
            options.path == '/api/v1/niches/n1/shares') {
          expect(
            (options.data as Map<String, dynamic>)['email'],
            'friend@example.com',
          );
          return jsonResponse(<String, dynamic>{
            'id': 'sh1',
            'niche_id': 'n1',
            'shared_with_user_id': 'u3',
            'shared_with_email': 'friend@example.com',
            'status': 'pending',
            'created_at': '2026-12-20T00:00:00Z',
          }, statusCode: 201);
        }
        if (options.method == 'POST' &&
            options.path == '/api/v1/niches/invites/sh9/respond') {
          expect((options.data as Map<String, dynamic>)['action'], 'accept');
          return jsonResponse(<String, dynamic>{
            'share_id': 'sh9',
            'niche_id': 'n3',
            'niche_name': 'Cloud Radar',
            'owner_id': 'u2',
            'feed_count': 2,
            'status': 'accepted',
            'created_at': '2026-12-20T00:00:00Z',
          });
        }
        return jsonResponse(<String, String>{'detail': 'Not found'}, statusCode: 404);
      });

      final repo = NichesRepository(dio);
      final created = await repo.createNiche(
        const NicheDraft(name: 'AI Slice', tags: <String>['ai']),
      );
      expect(created.id, 'n1');

      final share = await repo.shareNiche('n1', 'friend@example.com');
      expect(share.status, 'pending');

      final resp = await repo.respondToInvite('sh9', accept: true);
      expect(resp.status, 'accepted');
    });
  });
}
