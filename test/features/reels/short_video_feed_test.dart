import 'dart:async';

import 'package:dio/dio.dart' show RequestOptions, ResponseBody;

import 'package:dollsmanga_mobile_app/features/reels/application/short_video_feed.dart';
import 'package:dollsmanga_mobile_app/features/reels/data/short_videos_api.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/community_harness.dart';

String id(int n) => '11111111-1111-4111-8111-${'$n'.padLeft(12, '0')}';

Map<String, Object?> video(int n, {bool liked = false}) => {
  'id': id(n),
  'description': 'Видео $n',
  'playbackUrl': 'https://cdn.example.com/$n.mp4',
  'likeCount': 5,
  'hasLiked': liked,
  'series': {'id': '22222222-2222-4222-8222-222222222222', 'title': 'Манга'},
};

void main() {
  late ApiHarness h;
  late ShortVideoFeed feed;

  Future<void> boot({int pageSize = 2}) async {
    h = ApiHarness();
    addTearDown(h.dispose);
    await h.start();
    feed = ShortVideoFeed(
      ShortVideosApi(
        client: h.reader,
        authenticated: h.writer,
        currentUserId: () => h.accountId,
      ),
      pageSize: pageSize,
    )..bindUser(h.accountId);
    addTearDown(feed.dispose);
  }

  /// Three videos in pages of two, in this order.
  void pages() => h.on('GET', 'short-videos/feed', (r) {
    final first = r.queryParameters['cursor'] == null;
    return successReply({
      'videos': [
        for (final n in first ? [3, 1] : [2]) video(n),
      ],
      'nextCursor': first ? 'page-2' : null,
    });
  });

  List<String> ids() => [for (final v in feed.videos) v.id];

  group('paging', () {
    test(
      'background refresh removes excluded reels and retains loaded pages',
      () async {
        await boot();
        pages();
        await feed.load();
        await feed.loadMore();
        expect(ids(), [id(3), id(1), id(2)]);

        h.on('GET', 'short-videos/feed', (request) {
          final first = request.queryParameters['cursor'] == null;
          return successReply({
            'videos': [
              for (final n in first ? [4, 3] : [2]) video(n),
            ],
            'nextCursor': first ? 'new-page-2' : null,
          });
        });
        final refreshing = feed.refresh();
        expect(feed.status, ShortVideoFeedStatus.ready);
        await refreshing;
        expect(ids(), [id(4), id(3), id(2)]);
        expect(feed.hasMore, isFalse);
      },
    );

    test(
      'asks once, then follows the cursor to the end in server order',
      () async {
        await boot();
        pages();

        expect(feed.status, ShortVideoFeedStatus.idle);
        await Future.wait([feed.ensureLoaded(), feed.ensureLoaded()]);
        expect(ids(), [id(3), id(1)]);
        expect(feed.hasMore, isTrue);
        expect(h.calls('GET', 'short-videos/feed'), hasLength(1));

        await Future.wait([feed.loadMore(), feed.loadMore()]);
        expect(ids(), [id(3), id(1), id(2)]);
        expect(feed.hasMore, isFalse);

        await feed.loadMore();
        expect(h.calls('GET', 'short-videos/feed'), hasLength(2));
      },
    );

    test('an expired session starts again from the first page', () async {
      await boot();
      var reshuffled = false;
      h.on('GET', 'short-videos/feed', (r) {
        if (r.queryParameters['cursor'] != null) {
          reshuffled = true;
          return errorReply(410, 'Дууссан', code: 'FEED_SESSION_EXPIRED');
        }
        return successReply({
          'videos': [
            for (final n in reshuffled ? [2, 3] : [3, 1]) video(n),
          ],
          'nextCursor': reshuffled ? null : 'page-2',
        });
      });
      await feed.ensureLoaded();

      await feed.loadMore();

      expect(ids(), [id(2), id(3)]);
      expect(feed.status, ShortVideoFeedStatus.ready);
      expect(feed.hasMore, isFalse);
    });

    test(
      'a failed next page keeps the videos and can be tried again',
      () async {
        await boot();
        var fail = true;
        h.on('GET', 'short-videos/feed', (r) {
          if (r.queryParameters['cursor'] != null && fail) {
            return errorReply(429, 'Түр хүлээнэ үү');
          }
          return successReply({
            'videos': [
              for (final n in r.queryParameters['cursor'] == null ? [1] : [2])
                video(n),
            ],
            'nextCursor': r.queryParameters['cursor'] == null ? 'page-2' : null,
          });
        });
        await feed.ensureLoaded();

        await feed.loadMore();
        expect(ids(), [id(1)]);
        expect(feed.error?.statusCode, 429);

        fail = false;
        await feed.loadMore();
        expect(ids(), [id(1), id(2)]);
      },
    );
  });

  group('states', () {
    test('a switched-off feed is unavailable, not an error to retry', () async {
      await boot();
      h.on(
        'GET',
        'short-videos/feed',
        (_) => errorReply(503, 'Идэвхгүй', code: 'SHORT_VIDEO_DISABLED'),
      );

      await feed.ensureLoaded();

      expect(feed.status, ShortVideoFeedStatus.unavailable);
      expect(feed.error, isNull);
      expect(feed.videos, isEmpty);
    });

    test('a failed first page can be retried with load()', () async {
      await boot();
      var fail = true;
      h.on('GET', 'short-videos/feed', (_) {
        return fail
            ? errorReply(500, 'Алдаа')
            : successReply({
                'videos': [video(1)],
                'nextCursor': null,
              });
      });
      await feed.ensureLoaded();
      expect(feed.status, ShortVideoFeedStatus.failed);
      expect(feed.error, isNotNull);

      fail = false;
      await feed.ensureLoaded();
      expect(
        feed.status,
        ShortVideoFeedStatus.failed,
        reason: 'only load() retries',
      );
      await feed.load();
      expect(feed.status, ShortVideoFeedStatus.ready);
      expect(feed.error, isNull);
      expect(ids(), [id(1)]);
    });

    test(
      'another account sees a new feed and never a late old answer',
      () async {
        await boot();
        final late = Completer<void>();
        h.on('GET', 'short-videos/feed', (_) async {
          await late.future;
          return successReply({
            'videos': [video(1)],
            'nextCursor': null,
          });
        });
        final loading = feed.load();

        feed.bindUser('someone-else');
        late.complete();
        await loading;

        expect(feed.videos, isEmpty);
        expect(feed.status, ShortVideoFeedStatus.idle);
      },
    );
  });

  group('likes', () {
    test('a like is shown at once and then confirmed with the count', () async {
      await boot();
      pages();
      await feed.ensureLoaded();
      final reply = Completer<void>();
      h.on('PUT', 'short-videos/${id(3)}/like', (_) async {
        await reply.future;
        return successReply({
          'videoId': id(3),
          'hasLiked': true,
          'likeCount': 6,
        });
      });

      final done = feed.setLiked(id(3), true);
      expect(feed.isLiked(id(3)), isTrue, reason: 'before the server answers');
      reply.complete();

      expect(await done, isNull);
      expect(feed.videos.first.likeCount, 6);
      expect(feed.videos.first.hasLiked, isTrue);
    });

    test(
      'an unlike is a DELETE and a repeat is ignored while one is in flight',
      () async {
        await boot();
        h.on(
          'GET',
          'short-videos/feed',
          (_) => successReply({
            'videos': [video(1, liked: true)],
            'nextCursor': null,
          }),
        );
        await feed.ensureLoaded();
        final reply = Completer<void>();
        h.on('DELETE', 'short-videos/${id(1)}/like', (_) async {
          await reply.future;
          return successReply({
            'videoId': id(1),
            'hasLiked': false,
            'likeCount': 4,
          });
        });

        final first = feed.setLiked(id(1), false);
        final second = feed.setLiked(id(1), false);
        reply.complete();
        await Future.wait([first, second]);

        expect(h.calls('DELETE', 'short-videos/${id(1)}/like'), hasLength(1));
        expect(feed.isLiked(id(1)), isFalse);
        expect(feed.videos.single.likeCount, 4);
      },
    );

    test('a refusal puts the heart back and says why', () async {
      await boot();
      pages();
      await feed.ensureLoaded();
      h.on(
        'PUT',
        'short-videos/${id(3)}/like',
        (_) => errorReply(404, 'Видео олдсонгүй'),
      );

      final failure = await feed.setLiked(id(3), true);

      expect(failure?.statusCode, 404);
      expect(failure?.message, 'Видео олдсонгүй');
      expect(feed.isLiked(id(3)), isFalse);
      expect(feed.videos.first.likeCount, 5);
    });

    test('an unchanged heart and an unknown video send nothing', () async {
      await boot();
      pages();
      await feed.ensureLoaded();

      expect(await feed.setLiked(id(3), false), isNull);
      expect(await feed.setLiked(id(9), true), isNull);

      expect(h.calls('PUT', 'short-videos/${id(9)}/like'), isEmpty);
      expect(h.requests.where((r) => r.method != 'GET'), isEmpty);
    });
  });

  group('views', () {
    Future<void> boot1({num? seconds}) async {
      await boot();
      h.on(
        'GET',
        'short-videos/feed',
        (_) => successReply({
          'videos': [
            {...video(1), 'durationSeconds': ?seconds},
            video(2),
          ],
          'nextCursor': null,
        }),
      );
      await feed.ensureLoaded();
    }

    ResponseBody counted(RequestOptions r) => successReply({
      'videoId': r.path.split('/')[1],
      'counted': true,
      'viewCount': 101,
    });

    List<RequestOptions> views() =>
        h.requests.where((r) => r.path.endsWith('/views')).toList();

    test(
      'reports once, after three seconds of playing, with the time',
      () async {
        await boot1();
        h.on('POST', 'short-videos/${id(1)}/views', counted);

        await feed.addWatchTime(id(1), 1000);
        await feed.addWatchTime(id(1), 1500);
        expect(views(), isEmpty, reason: '2.5 seconds is not enough');

        await feed.addWatchTime(id(1), 750);
        await feed.addWatchTime(id(1), 5000);

        expect(views(), hasLength(1));
        expect(views().single.data, {'watchedMs': 3250});
      },
    );

    test('a clip of 2.4004 seconds needs 2401 ms: rounded up, as the server counts it', () async {
      await boot1(seconds: 2.4004);
      h.on('POST', 'short-videos/${id(1)}/views', counted);

      await feed.addWatchTime(id(1), 2000);
      await feed.addWatchTime(id(1), 400);
      expect(views(), isEmpty, reason: '2400 ms is one short');
      await feed.addWatchTime(id(1), 1);

      expect(views().single.data, {'watchedMs': 2401});
    });

    test('a video shorter than three seconds needs its whole length', () async {
      await boot1(seconds: 2);
      h.on('POST', 'short-videos/${id(1)}/views', counted);

      await feed.addWatchTime(id(1), 1750);
      expect(views(), isEmpty);
      await feed.addWatchTime(id(1), 250);

      expect(views().single.data, {'watchedMs': 2000});
    });

    test(
      'offline or a server fault earns another try after more playing',
      () async {
        await boot1();
        var up = false;
        h.on('POST', 'short-videos/${id(1)}/views', (r) {
          return up ? counted(r) : errorReply(503, 'Алдаа');
        });

        await feed.addWatchTime(id(1), 3000);
        await feed.addWatchTime(id(1), 1000);
        expect(views(), hasLength(1), reason: 'not at once, not on every tick');

        up = true;
        await feed.addWatchTime(id(1), 1500);
        expect(views(), hasLength(1));
        await feed.addWatchTime(id(1), 500);
        expect(
          views(),
          hasLength(2),
          reason: 'a full stretch after the failure',
        );
        await feed.addWatchTime(id(1), 9000);
        expect(views(), hasLength(2), reason: 'counted: done');
      },
    );

    test('a refusal that will not change is not tried again', () async {
      await boot1();
      h.on(
        'POST',
        'short-videos/${id(1)}/views',
        (_) => errorReply(429, 'Хэт олон хүсэлт'),
      );

      await feed.addWatchTime(id(1), 3000);
      await feed.addWatchTime(id(1), 9000);

      expect(views(), hasLength(1));
    });

    test(
      'an unknown video, no time and another account send nothing',
      () async {
        await boot1();
        h.on('POST', 'short-videos/${id(1)}/views', counted);

        await feed.addWatchTime(id(9), 5000);
        await feed.addWatchTime(id(1), 0);
        await feed.addWatchTime(id(1), 2500);
        feed.bindUser('someone-else');
        await feed.addWatchTime(id(1), 5000);

        expect(views(), isEmpty);
      },
    );
  });
}
