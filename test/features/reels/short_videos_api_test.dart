import 'package:dollsmanga_mobile_app/core/network/api_failure.dart';
import 'package:dollsmanga_mobile_app/features/reels/data/short_videos_api.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/community_harness.dart';

const _video = {
  'id': '11111111-1111-4111-8111-111111111111',
  'description': 'Манганы богино танилцуулга',
  'playbackUrl': 'https://cdn.example.com/short-videos/example/video.mp4',
  'durationSeconds': 30,
  'width': 720,
  'height': 1280,
  'likeCount': 5,
  'viewCount': 100,
  'hasLiked': false,
  'publishedAt': '2026-10-24T08:00:00Z',
  'series': {
    'id': '22222222-2222-4222-8222-222222222222',
    'title': 'Жишээ манга',
    'thumbnail': null,
  },
};

void main() {
  Future<(ApiHarness, ShortVideosApi)> setUp({bool signedIn = true}) async {
    final h = ApiHarness(signedIn: signedIn);
    addTearDown(h.dispose);
    await h.start();
    return (
      h,
      ShortVideosApi(
        client: h.reader,
        authenticated: h.writer,
        currentUserId: () => h.accountId,
      ),
    );
  }

  test('reads the documented example, guest or signed in', () async {
    for (final signedIn in [false, true]) {
      final (h, api) = await setUp(signedIn: signedIn);
      h.on(
        'GET',
        'short-videos/feed',
        (_) => successReply({
          'videos': [_video],
          'nextCursor': null,
        }),
      );

      final page = await api.feed();

      final video = page.videos.single;
      expect(video.id, _video['id']);
      expect(video.description, 'Манганы богино танилцуулга');
      expect(video.playbackUrl, startsWith('https://cdn.example.com/'));
      expect(
        (video.durationSeconds, video.width, video.height),
        (30, 720, 1280),
      );
      expect(
        (video.likeCount, video.viewCount, video.hasLiked),
        (5, 100, false),
      );
      expect(video.publishedAt, DateTime.utc(2026, 10, 24, 8));
      expect(video.seriesTitle, 'Жишээ манга');
      expect(video.seriesThumbnail, isNull);
      expect(page.nextCursor, isNull);
      final call = h.calls('GET', 'short-videos/feed').single;
      expect(call.queryParameters, {'limit': 10}, reason: 'no cursor first');
      expect(h.bearer(call), signedIn ? startsWith('Bearer ') : isNull);
    }
  });

  test('pages with the cursor and keeps the server order', () async {
    final (h, api) = await setUp();
    String id(int n) => '11111111-1111-4111-8111-${'$n'.padLeft(12, '0')}';
    h.on('GET', 'short-videos/feed', (r) {
      final first = r.queryParameters['cursor'] == null;
      return successReply({
        'videos': [
          for (final n in first ? [3, 1] : [2]) {..._video, 'id': id(n)},
        ],
        'nextCursor': first ? 'opaque.cursor' : null,
      });
    });

    final one = await api.feed(limit: 2);
    final two = await api.feed(cursor: one.nextCursor, limit: 2);

    expect([...one.videos, ...two.videos].map((v) => v.id), [
      id(3),
      id(1),
      id(2),
    ]);
    expect(h.calls('GET', 'short-videos/feed').last.queryParameters, {
      'cursor': 'opaque.cursor',
      'limit': 2,
    });
    expect(two.nextCursor, isNull);
  });

  test('drops unusable videos and keeps the rest of the page', () async {
    final (h, api) = await setUp();
    h.on(
      'GET',
      'short-videos/feed',
      (_) => successReply({
        'videos': [
          {..._video, 'id': 'not-a-uuid'},
          {..._video, 'playbackUrl': '/relative/video.mp4'},
          {..._video, 'series': null},
          {
            ..._video,
            'series': {'id': 's', 'title': ' '},
          },
          'text',
          {..._video, 'hasLiked': 'yes', 'likeCount': null},
        ],
        'nextCursor': 'c',
      }),
    );

    final page = await api.feed();

    final video = page.videos.single;
    expect(video.hasLiked, isFalse);
    expect(video.likeCount, isNull, reason: 'a count is never invented');
    expect(page.nextCursor, 'c');
  });

  test('refuses an answer that could end the feed by accident', () async {
    for (final body in <Object?>[
      [_video],
      {'status': 'success', 'data': []},
      {
        'status': 'success',
        'data': {
          'videos': [_video],
        },
      },
      {
        'status': 'success',
        'data': {'videos': [], 'nextCursor': ''},
      },
      {
        'status': 'error',
        'data': {'videos': [], 'nextCursor': null},
      },
    ]) {
      final (h, api) = await setUp();
      h.on('GET', 'short-videos/feed', (_) => jsonReply(body));
      await expectLater(
        api.feed(),
        throwsA(isA<ApiFailure>()),
        reason: '$body',
      );
    }
  });

  test('maps the documented errors and keeps their codes', () async {
    for (final (status, code) in [
      (400, 'VIDEO_CURSOR_INVALID'),
      (410, 'FEED_SESSION_EXPIRED'),
      (503, 'SHORT_VIDEO_DISABLED'),
    ]) {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'short-videos/feed',
        (_) => errorReply(status, 'Сервер', code: code),
      );
      await expectLater(
        api.feed(cursor: 'old'),
        throwsA(
          isA<ApiFailure>()
              .having((e) => e.statusCode, 'status', status)
              .having((e) => e.code, 'code', code)
              .having((e) => e.message, 'message', 'Сервер'),
        ),
      );
    }
  });

  test('rejects an impossible request before sending it', () async {
    final (h, api) = await setUp();
    await expectLater(api.feed(limit: 0), throwsA(isA<ApiFailure>()));
    await expectLater(api.feed(cursor: ''), throwsA(isA<ApiFailure>()));
    expect(h.requests, isEmpty);
  });

  group('one video', () {
    final id = _video['id']! as String;

    test('reads the documented example, guest or signed in', () async {
      for (final signedIn in [false, true]) {
        final (h, api) = await setUp(signedIn: signedIn);
        h.on('GET', 'short-videos/$id', (_) => successReply(_video));

        final video = await api.video(id);

        expect(video.id, id);
        expect(video.seriesId, '22222222-2222-4222-8222-222222222222');
        expect(video.playbackUrl, startsWith('https://cdn.example.com/'));
        final call = h.calls('GET', 'short-videos/$id').single;
        expect(h.bearer(call), signedIn ? startsWith('Bearer ') : isNull);
      }
    });

    test('refuses an answer for another video or an unplayable one', () async {
      for (final data in <Object?>[
        {..._video, 'id': '33333333-3333-4333-8333-333333333333'},
        {..._video, 'playbackUrl': null},
        {..._video, 'series': null},
        [_video],
      ]) {
        final (h, api) = await setUp();
        h.on('GET', 'short-videos/$id', (_) => successReply(data));
        await expectLater(api.video(id), throwsA(isA<ApiFailure>()));
      }
      final (h, api) = await setUp();
      h.on('GET', 'short-videos/$id', (_) => jsonReply(_video));
      await expectLater(api.video(id), throwsA(isA<ApiFailure>()));
    });

    test('maps the documented errors and rejects a bad id unsent', () async {
      final (h, api) = await setUp();
      await expectLater(api.video('../feed'), throwsA(isA<ApiFailure>()));
      expect(h.requests, isEmpty);
      for (final (status, code) in [
        (404, null),
        (429, 'RATE_LIMITED'),
        (503, 'SHORT_VIDEO_DISABLED'),
      ]) {
        h.on(
          'GET',
          'short-videos/$id',
          (_) => errorReply(status, 'Сервер', code: code),
        );
        await expectLater(
          api.video(id),
          throwsA(
            isA<ApiFailure>().having((e) => e.statusCode, 'status', status),
          ),
        );
      }
    });
  });

  group('like', () {
    final id = _video['id']! as String;
    Object ack([Map<String, Object?> change = const {}]) => {
      'videoId': id,
      'hasLiked': true,
      'likeCount': 6,
      ...change,
    };

    test(
      'sends a bodyless PUT with the bearer and returns the count',
      () async {
        final (h, api) = await setUp();
        h.on('PUT', 'short-videos/$id/like', (_) => successReply(ack()));

        expect(await api.like(id), 6);

        final call = h.calls('PUT', 'short-videos/$id/like').single;
        expect(call.data, isNull);
        expect(h.bearer(call), startsWith('Bearer '));
      },
    );

    test(
      'unlike is a bodyless DELETE that must answer hasLiked false',
      () async {
        final (h, api) = await setUp();
        h.on(
          'DELETE',
          'short-videos/$id/like',
          (_) => successReply(ack({'hasLiked': false, 'likeCount': 5})),
        );

        expect(await api.unlike(id), 5);

        final call = h.calls('DELETE', 'short-videos/$id/like').single;
        expect(call.data, isNull);
        expect(h.bearer(call), startsWith('Bearer '));

        h.on('DELETE', 'short-videos/$id/like', (_) => successReply(ack()));
        await expectLater(api.unlike(id), throwsA(isA<ApiFailure>()));
        await expectLater(api.like('not-a-uuid'), throwsA(isA<ApiFailure>()));
      },
    );

    test('trusts only an acknowledgement that matches the request', () async {
      for (final data in <Object?>[
        ack({'videoId': '33333333-3333-4333-8333-333333333333'}),
        ack({'hasLiked': false}),
        ack({'likeCount': '6'}),
        ack({'likeCount': -1}),
        ack({'likeCount': null}),
        [ack()],
      ]) {
        final (h, api) = await setUp();
        h.on('PUT', 'short-videos/$id/like', (_) => successReply(data));
        await expectLater(
          api.like(id),
          throwsA(isA<ApiFailure>()),
          reason: '$data',
        );
      }
    });

    test(
      'maps the documented errors and sends nothing it cannot own',
      () async {
        final (h, api) = await setUp();
        await expectLater(api.like('../feed'), throwsA(isA<ApiFailure>()));
        final ended = ShortVideosApi(
          client: h.reader,
          authenticated: h.writer,
          currentUserId: () => null,
        );
        await expectLater(
          ended.like(id),
          throwsA(isA<ApiFailure>().having((e) => e.statusCode, 'status', 401)),
        );
        expect(h.requests, isEmpty);
      },
    );

    test('keeps the status and code of a refusal', () async {
      for (final (status, code) in [
        (404, null),
        (429, 'RATE_LIMITED'),
        (503, 'SHORT_VIDEO_DISABLED'),
      ]) {
        final (h, api) = await setUp();
        h.on(
          'PUT',
          'short-videos/$id/like',
          (_) => errorReply(status, 'Сервер', code: code),
        );
        await expectLater(
          api.like(id),
          throwsA(
            isA<ApiFailure>()
                .having((e) => e.statusCode, 'status', status)
                .having((e) => e.code, 'code', code),
          ),
        );
      }
    });
  });

  group('view', () {
    final id = _video['id']! as String;
    Object result([Map<String, Object?> change = const {}]) => {
      'videoId': id,
      'counted': true,
      'viewCount': 101,
      ...change,
    };

    test(
      'posts the watched time with the bearer and reads the result',
      () async {
        final (h, api) = await setUp();
        h.on('POST', 'short-videos/$id/views', (_) => successReply(result()));

        final view = await api.view(id, watchedMs: 3000);

        expect(view, (counted: true, viewCount: 101));
        final call = h.calls('POST', 'short-videos/$id/views').single;
        expect(call.data, {'watchedMs': 3000});
        expect(h.bearer(call), startsWith('Bearer '));

        h.on(
          'POST',
          'short-videos/$id/views',
          (_) => successReply(result({'counted': false})),
        );
        expect((await api.view(id, watchedMs: 3500)).counted, isFalse);
      },
    );

    test('trusts only a result for this video with a count', () async {
      for (final data in <Object?>[
        result({'videoId': '33333333-3333-4333-8333-333333333333'}),
        result({'counted': 'yes'}),
        result({'counted': null}),
        result({'viewCount': '101'}),
        result({'viewCount': -1}),
        [result()],
      ]) {
        final (h, api) = await setUp();
        h.on('POST', 'short-videos/$id/views', (_) => successReply(data));
        await expectLater(
          api.view(id, watchedMs: 3000),
          throwsA(isA<ApiFailure>()),
          reason: '$data',
        );
      }
    });

    test('sends nothing for a bad id, a negative time or no account', () async {
      final (h, api) = await setUp();
      await expectLater(
        api.view('../feed', watchedMs: 3000),
        throwsA(isA<ApiFailure>()),
      );
      await expectLater(
        api.view(id, watchedMs: -1),
        throwsA(isA<ApiFailure>()),
      );
      final ended = ShortVideosApi(
        client: h.reader,
        authenticated: h.writer,
        currentUserId: () => null,
      );
      await expectLater(
        ended.view(id, watchedMs: 3000),
        throwsA(isA<ApiFailure>().having((e) => e.statusCode, 'status', 401)),
      );
      expect(h.requests, isEmpty);
    });

    test('keeps the status and code of a refusal', () async {
      for (final (status, code) in [
        (400, 'VIDEO_WATCH_TOO_SHORT'),
        (404, null),
        (429, 'RATE_LIMITED'),
        (503, 'SHORT_VIDEO_DISABLED'),
      ]) {
        final (h, api) = await setUp();
        h.on(
          'POST',
          'short-videos/$id/views',
          (_) => errorReply(status, 'Сервер', code: code),
        );
        await expectLater(
          api.view(id, watchedMs: 3000),
          throwsA(
            isA<ApiFailure>()
                .having((e) => e.statusCode, 'status', status)
                .having((e) => e.code, 'code', code),
          ),
        );
      }
    });
  });

  test('refuses a page larger than the 20 the server allows', () async {
    final (h, api) = await setUp();
    await expectLater(api.feed(limit: 21), throwsA(isA<ApiFailure>()));
    expect(h.requests, isEmpty);
  });
}
