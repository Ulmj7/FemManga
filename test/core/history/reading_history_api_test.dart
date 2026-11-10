import 'package:dollsmanga_mobile_app/core/history/reading_history_api.dart';
import 'package:dollsmanga_mobile_app/core/network/api_failure.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/community_harness.dart';

void main() {
  const episode = ApiHarness.episodeA;

  Future<(ApiHarness, ReadingHistoryApi)> setUp({bool signedIn = true}) async {
    final h = ApiHarness(signedIn: signedIn);
    addTearDown(h.dispose);
    await h.start();
    return (
      h,
      ReadingHistoryApi(
        authenticated: h.writer,
        optional: h.reader,
        currentUserId: () => h.accountId,
      ),
    );
  }

  group('GET user/history', () {
    test('reads a bare array with flat and nested rows', () async {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'user/history',
        (_) => jsonReply([
          {
            'episodeId': episode,
            'seriesId': ApiHarness.seriesA,
            'progress': 45,
            'readAt': '2026-10-15T08:00:00Z',
          },
          {
            'episode': {
              'id': ApiHarness.episodeB,
              'seriesId': ApiHarness.seriesA,
            },
            'series': {'id': ApiHarness.seriesA},
            'progress': 100,
            'updatedAt': '2026-10-16T08:00:00Z',
          },
        ]),
      );

      final rows = await api.fetch();

      expect(rows, hasLength(2));
      expect(rows.first.episodeId, episode);
      expect(rows.first.progress, 45);
      expect(rows.first.readAt, DateTime.utc(2026, 10, 15, 8));
      expect(rows.last.episodeId, ApiHarness.episodeB);
      expect(rows.last.seriesId, ApiHarness.seriesA);
      expect(rows.last.progress, 100);
      expect(
        h.bearer(h.calls('GET', 'user/history').single),
        startsWith('Bearer '),
      );
    });

    test('skips rows it cannot identify instead of inventing them', () async {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'user/history',
        (_) => jsonReply([
          {'progress': 10},
          {'episodeId': 'not-a-uuid', 'progress': 10},
          'text',
          {'episodeId': episode, 'progress': 250.7},
        ]),
      );

      final rows = await api.fetch();

      expect(rows.single.episodeId, episode);
      expect(rows.single.progress, 100, reason: 'clamped to a whole percent');
    });

    test('accepts an empty history', () async {
      final (h, api) = await setUp();
      h.on('GET', 'user/history', (_) => jsonReply([]));
      expect(await api.fetch(), isEmpty);
    });

    test('rejects a body that is not an array', () async {
      final (h, api) = await setUp();
      h.on('GET', 'user/history', (_) => successReply([]));
      await expectLater(api.fetch(), throwsA(isA<ApiFailure>()));
    });

    test('reports the sign-in requirement with the server wording', () async {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'user/history',
        (_) => jsonReply({
          'message': 'Нэвтрэх шаардлагатай',
          'code': 'AUTH_REQUIRED',
        }, status: 401),
      );
      h.on('POST', 'auth/mobile/refresh', (_) => jsonReply({}, status: 401));
      await expectLater(
        api.fetch(),
        throwsA(
          isA<ApiFailure>().having(
            (e) => e.isUnauthorized,
            'unauthorized',
            isTrue,
          ),
        ),
      );
    });
  });

  group('POST user/history', () {
    test(
      'sends the episode and whole-percent progress, nothing else',
      () async {
        final (h, api) = await setUp();
        h.on(
          'POST',
          'user/history',
          (_) => jsonReply({'message': 'History updated'}),
        );

        await api.save(episodeId: episode, progress: 45);

        final request = h.calls('POST', 'user/history').single;
        expect(request.data, {'episodeId': episode, 'progress': 45});
        expect(request.data['progress'], isA<int>());
        expect(h.bearer(request), startsWith('Bearer '));
      },
    );

    test('accepts any documented success without reading a body', () async {
      final (h, api) = await setUp();
      h.on('POST', 'user/history', (_) => jsonReply(null, status: 204));
      await api.save(episodeId: episode, progress: 0);
      expect(h.calls('POST', 'user/history'), hasLength(1));
    });

    test('rejects impossible values before any request', () async {
      final (h, api) = await setUp();
      await expectLater(
        api.save(episodeId: 'abc', progress: 5),
        throwsA(isA<ApiFailure>()),
      );
      await expectLater(
        api.save(episodeId: episode, progress: 101),
        throwsA(isA<ApiFailure>()),
      );
      await expectLater(
        api.save(episodeId: episode, progress: -1),
        throwsA(isA<ApiFailure>()),
      );
      expect(h.requests, isEmpty);
    });

    test('maps an unknown episode to a permanent rejection', () async {
      final (h, api) = await setUp();
      h.on('POST', 'user/history', (_) => errorReply(404, 'Episode not found'));
      await expectLater(
        api.save(episodeId: episode, progress: 5),
        throwsA(
          isA<ApiFailure>().having(
            (e) => e.isPermanentRejection,
            'permanent',
            isTrue,
          ),
        ),
      );
    });

    test('replays a 401 once with the refreshed token', () async {
      final (h, api) = await setUp();
      var attempts = 0;
      h.on('POST', 'user/history', (_) {
        attempts++;
        return attempts == 1
            ? errorReply(401, 'Нэвтрэх шаардлагатай', code: 'AUTH_REQUIRED')
            : jsonReply({'message': 'History updated'});
      });

      await api.save(episodeId: episode, progress: 30);

      final calls = h.calls('POST', 'user/history');
      expect(calls, hasLength(2));
      expect(h.bearer(calls.last), 'Bearer access-2');
    });
  });

  group('POST user/sync/history', () {
    test('sends items with an ISO UTC readAt', () async {
      final (h, api) = await setUp();
      h.on(
        'POST',
        'user/sync/history',
        (_) => jsonReply({'message': 'History synchronized'}),
      );

      await api.sync([
        HistorySyncItem(
          episodeId: episode,
          progress: 45,
          readAt: DateTime.utc(2026, 10, 15, 8),
        ),
        HistorySyncItem(
          episodeId: ApiHarness.episodeB,
          progress: 100,
          readAt: DateTime.utc(2026, 10, 15, 9, 30),
        ),
      ]);

      final request = h.calls('POST', 'user/sync/history').single;
      expect(request.data, {
        'items': [
          {
            'episodeId': episode,
            'progress': 45,
            'readAt': '2026-10-15T08:00:00.000Z',
          },
          {
            'episodeId': ApiHarness.episodeB,
            'progress': 100,
            'readAt': '2026-10-15T09:30:00.000Z',
          },
        ],
      });
      expect(h.bearer(request), startsWith('Bearer '));
    });

    test('enforces one to fifty rows per request', () async {
      final (h, api) = await setUp();
      final item = HistorySyncItem(
        episodeId: episode,
        progress: 1,
        readAt: DateTime.utc(2026),
      );
      await expectLater(api.sync([]), throwsA(isA<ApiFailure>()));
      await expectLater(
        api.sync(List.filled(51, item)),
        throwsA(isA<ApiFailure>()),
      );
      expect(h.requests, isEmpty);

      h.on(
        'POST',
        'user/sync/history',
        (_) => jsonReply({'message': 'History synchronized'}),
      );
      await api.sync(List.filled(50, item));
      expect(h.calls('POST', 'user/sync/history'), hasLength(1));
    });

    test('surfaces a rate limit with its wait', () async {
      final (h, api) = await setUp();
      h.on(
        'POST',
        'user/sync/history',
        (_) => errorReply(
          429,
          'Түр хүлээнэ үү',
          headers: {
            'retry-after': ['30'],
          },
        ),
      );
      await expectLater(
        api.sync([
          HistorySyncItem(
            episodeId: episode,
            progress: 1,
            readAt: DateTime.utc(2026),
          ),
        ]),
        throwsA(
          isA<ApiFailure>().having(
            (e) => e.retryAfter,
            'wait',
            const Duration(seconds: 30),
          ),
        ),
      );
    });
  });
}
