import 'dart:async';

import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/core/network/api_failure.dart';
import 'package:dollsmanga_mobile_app/features/manga/application/manga_catalog_controller.dart';
import 'package:dollsmanga_mobile_app/features/manga/domain/catalog_options.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/catalog_api_harness.dart';
import '../../helpers/mobile_auth_harness.dart';

void main() {
  CatalogHarness harness() {
    final h = CatalogHarness();
    addTearDown(h.dispose);
    return h;
  }

  Future<void> loaded(MangaCatalogController c) async {
    if (!c.isLoading) return;
    final done = Completer<void>();
    void changed() {
      if (!c.isLoading && !done.isCompleted) done.complete();
    }

    c.addListener(changed);
    try {
      await done.future;
    } finally {
      c.removeListener(changed);
    }
  }

  Map<String, dynamic> genrePage(int page, {bool empty = false}) => {
    'genre': {
      'id': 'genre-one',
      'slug': 'custom-genre',
      'name': 'Онцгой төрөл',
    },
    'items': [
      if (!empty)
        for (var i = page == 1 ? 0 : 23; i < (page == 1 ? 24 : 25); i++)
          CatalogHarness.series(id: 'series-$i', title: 'Манга $i'),
    ],
    'total': 25,
    'page': page,
    'limit': 24,
    'totalPages': 2,
    'hasNextPage': page < 2,
  };

  test(
    'preferred genres preserve slug/count and send the reader sign-in',
    () async {
      final h = harness();
      await h.auth.login();
      final groups = await Future.wait([
        h.repo.fetchGenres(),
        h.repo.fetchGenres(),
      ]);
      expect(groups.first.first.slug, 'custom-genre');
      expect(groups.first.first.count, 2);
      expect(h.calls('genres'), hasLength(1));
      expect(h.calls('genres').single.queryParameters, {'sort': 'count'});
      // A server may offer some categories, such as 18+, only to adults.
      expect(
        h.calls('genres').single.headers['Authorization'],
        'Bearer access-1',
      );
      await h.repo.fetchGenres(sort: GenreSort.name);
      expect(h.calls('genres').last.queryParameters, {'sort': 'name'});
    },
  );

  test('legacy genres stay separate and do not invent missing slugs', () async {
    final h = harness();
    final items = await h.repo.fetchLegacyGenres();
    expect(items.single.name, 'Онцгой төрөл');
    expect(items.single.count, 2);
    expect(
      h.calls('series/genres').single.headers.containsKey('Authorization'),
      isFalse,
    );
  });

  test(
    'genre page uses canonical slug, pagination, sort and the reader sign-in',
    () async {
      final h = harness();
      await h.auth.login();
      final result = await h.repo.fetchGenrePage(
        'custom-genre',
        sort: GenreSeriesSort.latest,
      );
      expect(result.items, hasLength(2));
      expect(result.total, 2);
      expect(result.hasNextPage, isFalse);
      final call = h.calls('genres/custom-genre/series').single;
      expect(call.queryParameters, {'sort': 'latest', 'page': 1, 'limit': 24});
      expect(call.headers['Authorization'], 'Bearer access-1');
    },
  );

  for (final status in [400, 404, 429]) {
    test('genre error $status retains the backend message', () async {
      final h = harness();
      h.handler = (_) =>
          authReply({'message': 'Төрөл ачаалж чадсангүй.'}, status: status);
      await expectLater(
        h.repo.fetchGenrePage('missing'),
        throwsA(
          isA<ApiFailure>()
              .having((e) => e.message, 'message', 'Төрөл ачаалж чадсангүй.')
              .having((e) => e.statusCode, 'status', status),
        ),
      );
    });
  }

  test('invalid genre pagination is rejected before HTTP', () async {
    final h = harness();
    await expectLater(
      h.repo.fetchGenrePage('custom-genre', page: 0),
      throwsA(isA<ApiFailure>()),
    );
    await expectLater(
      h.repo.fetchGenrePage('custom-genre', limit: 0),
      throwsA(isA<ApiFailure>()),
    );
    expect(h.requests, isEmpty);
  });

  test(
    'controller appends genre pages, deduplicates and retries a failed page',
    () async {
      final h = harness();
      var fail = true;
      h.handler = (r) {
        if (r.path.startsWith('genres/')) {
          final page = r.queryParameters['page'] as int;
          return page == 2 && fail
              ? authReply({'message': 'Түр хүлээнэ үү.'}, status: 429)
              : authReply(genrePage(page));
        }
        return h.respond(r);
      };
      final c = MangaCatalogController(h.repo);
      addTearDown(c.dispose);
      c.setRemoteGenre('custom-genre');
      await loaded(c);
      expect(c.visibleManga, hasLength(24));
      expect(c.hasMore, isTrue);
      await c.loadMore();
      expect(c.visibleManga, hasLength(24));
      expect(c.moreError, 'Түр хүлээнэ үү.');
      fail = false;
      await Future.wait([c.loadMore(), c.loadMore()]);
      expect(c.visibleManga, hasLength(25));
      expect(c.hasMore, isFalse);
      expect(c.visibleManga.last.id, 'series-24');
      c.setSeriesSort(GenreSeriesSort.latest);
      await loaded(c);
      expect(c.visibleManga, hasLength(24));
      expect(
        h.calls('genres/custom-genre/series').last.queryParameters['sort'],
        'latest',
      );
      expect(
        h.calls('genres/custom-genre/series').last.queryParameters['page'],
        1,
      );
    },
  );

  test('a late genre page cannot append to a new search', () async {
    final h = harness();
    final sent = Completer<void>(), reply = Completer<ResponseBody>();
    h.handler = (r) {
      if (r.path.startsWith('genres/')) {
        final page = r.queryParameters['page'] as int;
        if (page == 2) {
          if (!sent.isCompleted) sent.complete();
          return reply.future;
        }
        return authReply(genrePage(page));
      }
      return h.respond(r);
    };
    final c = MangaCatalogController(h.repo);
    addTearDown(c.dispose);
    c.setRemoteGenre('custom-genre');
    await loaded(c);
    final pending = c.loadMore();
    await sent.future;
    c.setQuery('none');
    await c.load();
    reply.complete(authReply(genrePage(2)));
    await pending;
    expect(c.visibleManga, isEmpty);
    expect(c.loadingMore, isFalse);
  });

  test(
    'chapter metadata walks 50-item pages and retains all real IDs',
    () async {
      final h = harness();
      h.handler = (r) {
        if (r.path.startsWith('episodes/series/')) {
          final page = r.queryParameters['page'] as int;
          return authReply({
            'items': [
              if (page == 1)
                for (var n = 1; n <= 50; n++)
                  CatalogHarness.episode(id: 'episode-$n', n: n),
              if (page == 2) CatalogHarness.episode(id: 'episode-zero', n: 0),
            ],
            'total': 51,
            'page': page,
            'limit': 50,
            'totalPages': 2,
            'hasNextPage': page < 2,
          });
        }
        return h.respond(r);
      };
      final detail = await h.repo.fetchDetail(CatalogHarness.seriesA);
      expect(detail.chapters, hasLength(51));
      expect(detail.chapters.last.number, 0);
      const seriesId = CatalogHarness.seriesA;
      expect(
        h.calls('episodes/series/$seriesId').map((r) => r.queryParameters),
        [
          {'page': 1, 'limit': 50},
          {'page': 2, 'limit': 50},
        ],
      );
    },
  );

  test('chapter pagination stops on malformed no-progress responses', () async {
    final h = harness();
    h.handler = (r) => r.path.startsWith('episodes/series/')
        ? authReply({
            'items': [],
            'total': 51,
            'page': 1,
            'limit': 50,
            'totalPages': 2,
            'hasNextPage': true,
          })
        : h.respond(r);
    await expectLater(
      h.repo.fetchDetail(CatalogHarness.seriesA),
      throwsA(isA<ApiFailure>()),
    );
  });

  for (final number in <num>[0, 1.5]) {
    test(
      'numeric Reader $number preserves the address and reuses its UUID cache',
      () async {
        final h = harness();
        final detail = await h.repo.fetchEpisodeByNumber(
          CatalogHarness.seriesA,
          number,
        );
        final chapter = detail.chapters.singleWhere((c) => c.number == number);
        expect(chapter.pages, isNotEmpty);
        expect(chapter.numberLabel, number.toString());
        const seriesId = CatalogHarness.seriesA;
        expect(
          h.calls('episodes/series/$seriesId/reader/$number'),
          hasLength(1),
        );
        await h.repo.fetchEpisode(seriesId, chapter.id);
        expect(h.calls('episodes/${chapter.id}'), isEmpty);
      },
    );
  }

  test('numeric Reader rejects a response for another number', () async {
    final h = harness();
    h.handler = (r) => r.path.contains('/reader/')
        ? authReply(CatalogHarness.episode(n: 2, pages: true))
        : h.respond(r);
    await expectLater(
      h.repo.fetchEpisodeByNumber(CatalogHarness.seriesA, 1.5),
      throwsA(isA<ApiFailure>()),
    );
    await expectLater(
      h.repo.fetchEpisodeByNumber(CatalogHarness.seriesA, double.infinity),
      throwsA(isA<ApiFailure>()),
    );
  });

  test(
    'reader variants are usable when the preferred reader URL is absent',
    () async {
      final h = harness();
      h.handler = (r) {
        if (r.path == 'episodes/${CatalogHarness.episodeA}') {
          final body = CatalogHarness.episode(pages: true);
          final pages = body['pages'] as List;
          (pages[1] as Map).remove('readerImageUrl');
          (pages[1] as Map)['readerVariants'] = [
            {
              'url': 'https://img.test/1440.webp',
              'width': 1440,
              'height': 2200,
              'bytes': 100,
            },
          ];
          return authReply(body);
        }
        return h.respond(r);
      };
      final detail = await h.repo.fetchEpisode(
        CatalogHarness.seriesA,
        CatalogHarness.episodeA,
      );
      expect(
        detail.chapters.first.pages.first.image.location,
        'https://img.test/1440.webp',
      );
    },
  );

  test(
    'likes PUT the desired state and use server counts without toggling POST',
    () async {
      final h = harness();
      await h.auth.login();
      await h.repo.fetchEpisode(
        CatalogHarness.seriesA,
        CatalogHarness.episodeA,
      );
      final first = await h.repo.setEpisodeLiked(
        CatalogHarness.seriesA,
        CatalogHarness.episodeA,
        true,
      );
      final repeated = await h.repo.setEpisodeLiked(
        CatalogHarness.seriesA,
        CatalogHarness.episodeA,
        true,
      );
      expect(first.likeCount, 9);
      expect(repeated.likeCount, 9);
      expect(
        h.repo.cachedDetail(CatalogHarness.seriesA)?.chapters.first.hasLiked,
        isTrue,
      );
      final unliked = await h.repo.setEpisodeLiked(
        CatalogHarness.seriesA,
        CatalogHarness.episodeA,
        false,
      );
      expect(unliked.likeCount, 8);
      final calls = h.requests.where((r) => r.path.endsWith('/like')).toList();
      expect(calls.map((r) => r.method), ['PUT', 'PUT', 'PUT']);
      expect(calls.map((r) => r.data), [
        {'liked': true},
        {'liked': true},
        {'liked': false},
      ]);
      expect(
        calls.every((r) => r.headers['Authorization'] == 'Bearer access-1'),
        isTrue,
      );
    },
  );

  test('identical pending like commits share one request', () async {
    final h = harness();
    await h.auth.login();
    final sent = Completer<void>(), reply = Completer<ResponseBody>();
    h.handler = (r) {
      if (r.path.endsWith('/like')) {
        if (!sent.isCompleted) sent.complete();
        return reply.future;
      }
      return h.respond(r);
    };
    final a = h.repo.setEpisodeLiked(
      CatalogHarness.seriesA,
      CatalogHarness.episodeA,
      true,
    );
    final b = h.repo.setEpisodeLiked(
      CatalogHarness.seriesA,
      CatalogHarness.episodeA,
      true,
    );
    await sent.future;
    expect(h.requests.where((r) => r.path.endsWith('/like')), hasLength(1));
    reply.complete(
      authReply({
        'episodeId': CatalogHarness.episodeA,
        'seriesId': CatalogHarness.seriesA,
        'liked': true,
        'hasLiked': true,
        'likeCount': 9,
      }),
    );
    expect((await Future.wait([a, b])).map((s) => s.liked), [true, true]);
  });

  test(
    '401 retry resends the same desired like state after one rotation',
    () async {
      final h = harness();
      await h.auth.login();
      h.handler = (r) =>
          r.path.endsWith('/like') &&
              r.headers['Authorization'] == 'Bearer access-1'
          ? authReply({'message': 'Expired'}, status: 401)
          : h.respond(r);
      await h.repo.setEpisodeLiked(
        CatalogHarness.seriesA,
        CatalogHarness.episodeA,
        true,
      );
      final calls = h.requests.where((r) => r.path.endsWith('/like')).toList();
      expect(calls, hasLength(2));
      expect(
        calls.every(
          (r) => r.method == 'PUT' && (r.data as Map)['liked'] == true,
        ),
        isTrue,
      );
      expect(h.auth.calls('auth/mobile/refresh'), hasLength(1));
    },
  );

  test('opposite like commits serialize and the last state wins', () async {
    final h = harness();
    await h.auth.login();
    final sent = Completer<void>(), reply = Completer<ResponseBody>();
    h.handler = (r) {
      if (r.path.endsWith('/like') && (r.data as Map)['liked'] == true) {
        if (!sent.isCompleted) sent.complete();
        return reply.future;
      }
      return h.respond(r);
    };
    final a = h.repo.setEpisodeLiked(
      CatalogHarness.seriesA,
      CatalogHarness.episodeA,
      true,
    );
    await sent.future;
    final b = h.repo.setEpisodeLiked(
      CatalogHarness.seriesA,
      CatalogHarness.episodeA,
      false,
    );
    expect(h.requests.where((r) => r.path.endsWith('/like')), hasLength(1));
    reply.complete(
      authReply({
        'episodeId': CatalogHarness.episodeA,
        'seriesId': CatalogHarness.seriesA,
        'liked': true,
        'hasLiked': true,
        'likeCount': 9,
      }),
    );
    await a;
    expect((await b).liked, isFalse);
  });

  test('like failure retains the last confirmed state and count', () async {
    final h = harness();
    await h.auth.login();
    await h.repo.fetchEpisode(CatalogHarness.seriesA, CatalogHarness.episodeA);
    h.handler = (r) => r.path.endsWith('/like')
        ? authReply({'message': 'Дараа оролдоно уу.'}, status: 429)
        : h.respond(r);
    await expectLater(
      h.repo.setEpisodeLiked(
        CatalogHarness.seriesA,
        CatalogHarness.episodeA,
        true,
      ),
      throwsA(isA<ApiFailure>()),
    );
    final chapter = h.repo.cachedDetail(CatalogHarness.seriesA)!.chapters.first;
    expect(chapter.hasLiked, isFalse);
    expect(chapter.likes, 2);
  });

  test('a like without a session fails before any request is sent', () async {
    final h = harness();
    await expectLater(
      h.repo.setEpisodeLiked(
        CatalogHarness.seriesA,
        CatalogHarness.episodeA,
        true,
      ),
      throwsA(isA<ApiFailure>().having((e) => e.statusCode, 'status', 401)),
    );
    expect(h.requests.where((r) => r.path.endsWith('/like')), isEmpty);
  });

  test('a late Reader response preserves a newer acknowledged like', () async {
    final h = harness();
    await h.auth.login();
    final sent = Completer<void>(), reply = Completer<ResponseBody>();
    h.handler = (r) {
      if (r.path == 'episodes/${CatalogHarness.episodeA}') {
        if (!sent.isCompleted) sent.complete();
        return reply.future;
      }
      return h.respond(r);
    };
    final read = h.repo.fetchEpisode(
      CatalogHarness.seriesA,
      CatalogHarness.episodeA,
    );
    await sent.future;
    await h.repo.setEpisodeLiked(
      CatalogHarness.seriesA,
      CatalogHarness.episodeA,
      true,
    );
    reply.complete(authReply(CatalogHarness.episode(pages: true)));
    final chapter = (await read).chapters.first;
    expect(chapter.hasLiked, isTrue);
    expect(chapter.likes, 9);
  });

  test('a late like response cannot revive a previous session cache', () async {
    final h = harness();
    await h.auth.login();
    final sent = Completer<void>(), reply = Completer<ResponseBody>();
    h.handler = (r) {
      if (r.path.endsWith('/like')) {
        sent.complete();
        return reply.future;
      }
      return h.respond(r);
    };
    final pending = h.repo.setEpisodeLiked(
      CatalogHarness.seriesA,
      CatalogHarness.episodeA,
      true,
    );
    final failure = expectLater(pending, throwsA(isA<ApiFailure>()));
    await sent.future;
    h.repo.resetForSession();
    reply.complete(
      authReply({
        'episodeId': CatalogHarness.episodeA,
        'seriesId': CatalogHarness.seriesA,
        'liked': true,
        'hasLiked': true,
        'likeCount': 9,
      }),
    );
    await failure;
    expect(h.repo.snapshot.manga, isEmpty);
  });
  test(
    'signed-out likes fail closed with an authentication error before HTTP',
    () async {
      final h = harness();
      await expectLater(
        h.repo.setEpisodeLiked(
          CatalogHarness.seriesA,
          CatalogHarness.episodeA,
          true,
        ),
        throwsA(isA<ApiFailure>().having((e) => e.statusCode, 'status', 401)),
      );
      expect(h.requests, isEmpty);
    },
  );
  test('three queued like choices preserve the final desired state', () async {
    final h = harness();
    await h.auth.login();
    final sent = Completer<void>(), reply = Completer<ResponseBody>();
    var held = false;
    h.handler = (r) {
      if (r.path.endsWith('/like') && !held) {
        held = true;
        sent.complete();
        return reply.future;
      }
      return h.respond(r);
    };
    final a = h.repo.setEpisodeLiked(
      CatalogHarness.seriesA,
      CatalogHarness.episodeA,
      true,
    );
    await sent.future;
    final b = h.repo.setEpisodeLiked(
      CatalogHarness.seriesA,
      CatalogHarness.episodeA,
      false,
    );
    final c = h.repo.setEpisodeLiked(
      CatalogHarness.seriesA,
      CatalogHarness.episodeA,
      true,
    );
    reply.complete(
      authReply({
        'episodeId': CatalogHarness.episodeA,
        'seriesId': CatalogHarness.seriesA,
        'liked': true,
        'hasLiked': true,
        'likeCount': 9,
      }),
    );
    expect((await Future.wait([a, b, c])).last.liked, isTrue);
    expect(
      h.requests
          .where((r) => r.path.endsWith('/like'))
          .map((r) => (r.data as Map)['liked']),
      [true, false, true],
    );
  });
}
