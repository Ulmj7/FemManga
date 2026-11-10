import 'dart:async';

import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/core/home_feed_data.dart';
import 'package:dollsmanga_mobile_app/core/network/api_failure.dart';
import 'package:dollsmanga_mobile_app/features/manga/application/manga_catalog_controller.dart';
import 'package:dollsmanga_mobile_app/features/manga/data/series_mapper.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/catalog_api_harness.dart';
import '../../helpers/mobile_auth_harness.dart';

void main() {
  CatalogHarness harness() {
    final h = CatalogHarness();
    addTearDown(h.dispose);
    return h;
  }

  test(
    'guest catalog requests work without bearer and use direct arrays',
    () async {
      final h = harness();
      final manga = await h.repo.fetchAll();
      expect(manga, hasLength(2));
      expect(
        h.requests.single.uri.toString(),
        'https://example.test/api/series',
      );
      expect(h.requests.single.headers.containsKey('Authorization'), isFalse);
      expect(manga.first.title, 'Сарны манга');
      expect(manga.first.catalogGenres.single.slug, 'custom-genre');
      expect(manga.first.serverStatus?.id, 'status-ongoing');
      expect(manga.first.followers, 9);
      expect(manga.first.isAdult, isTrue);
      expect(manga.first.chatEnabled, isFalse);
    },
  );

  test(
    'signed-in catalog uses bearer; statuses and latest stay public',
    () async {
      final h = harness();
      await h.auth.login();
      await h.repo.refresh();
      await h.repo.fetchStatuses();
      for (final path in ['series', 'curation/home']) {
        expect(
          h.calls(path).single.headers['Authorization'],
          'Bearer access-1',
        );
      }
      for (final path in ['series-statuses', 'episodes/latest']) {
        expect(
          h.calls(path).single.headers.containsKey('Authorization'),
          isFalse,
        );
      }
    },
  );

  test(
    'optional bearer refreshes once for concurrent content requests',
    () async {
      final h = harness();
      await h.auth.login();
      h.auth.now = h.auth.now.add(const Duration(minutes: 15));
      await Future.wait([h.repo.search(), h.repo.refresh()]);
      expect(h.auth.calls('auth/mobile/refresh'), hasLength(1));
      for (final call in h.requests.where(
        (r) => ['series', 'curation/home'].contains(r.path),
      )) {
        expect(call.headers['Authorization'], 'Bearer access-2');
      }
    },
  );

  test('search forwards q, genre slug and exact backend status ID', () async {
    final h = harness();
    await h.repo.search(
      q: '  Moon & 星  ',
      genre: 'custom-genre',
      status: 'status-ongoing',
    );
    expect(h.requests.single.queryParameters, {
      'q': 'Moon & 星',
      'genre': 'custom-genre',
      'status': 'status-ongoing',
    });
    expect(h.requests.single.uri.queryParameters['q'], 'Moon & 星');
  });

  test(
    'a list row is never counted from its embedded latest episode',
    () async {
      final h = harness();
      // Shape captured from api-dev: a list row embeds only its latest episode.
      h.handler = (r) => r.path == 'series'
          ? authReply([
              {
                ...CatalogHarness.series(),
                'episodes': [CatalogHarness.episode(n: 15)],
              },
              {
                ...CatalogHarness.series(id: CatalogHarness.seriesB),
                '_count': {'episodes': 7},
              },
            ])
          : h.respond(r);
      final manga = await h.repo.search();
      expect(manga.map((m) => m.chapterCount), [0, 7]);
    },
  );

  test(
    'statuses use server labels, order, colors and cache one request',
    () async {
      final h = harness();
      final groups = await Future.wait([
        h.repo.fetchStatuses(),
        h.repo.fetchStatuses(),
      ]);
      expect(groups.first.map((s) => s.id), [
        'status-completed',
        'status-ongoing',
      ]);
      expect(groups.first.first.isCompleted, isTrue);
      expect(groups.first.last.isDefault, isTrue);
      expect(groups.first.last.color, '#555B5F');
      expect(h.calls('series-statuses'), hasLength(1));
    },
  );

  test(
    'Home maps sections, order and actual episode IDs without demo rows',
    () async {
      final h = harness();
      await h.repo.refresh();
      final catalog = h.repo.snapshot;
      expect(catalog.featuredIds, [
        CatalogHarness.seriesA,
        CatalogHarness.seriesB,
      ]);
      expect(catalog.home.recommendations.single.id, CatalogHarness.seriesB);
      expect(catalog.home.latestChapters.map((m) => m.chapterId), [
        CatalogHarness.episodeB,
        CatalogHarness.episodeA,
      ]);
      expect(catalog.home.latestChapters.first.chapterLabel, 'Бүлэг 15');
      expect(catalog.home.readerNotes, isEmpty);
      expect(catalog.home.continueReading, isEmpty);
      expect(catalog.manga.every((m) => m.chapters.isEmpty), isTrue);
      expect(catalog.home.previewPlaceholders, isFalse);
      expect(catalog.home.state, FeedState.ready);
    },
  );

  test('detail fetches metadata and actual chapter IDs separately, coalescing callers', () async {
    final h = harness();
    final details = await Future.wait(
      List.generate(4, (_) => h.repo.fetchDetail(CatalogHarness.seriesA)),
    );
    expect(h.calls('series/${CatalogHarness.seriesA}'), hasLength(1));
    expect(h.calls('episodes/series/${CatalogHarness.seriesA}'), hasLength(1));
    final detail = details.first;
    expect(detail.description, 'Серверийн тайлбар');
    expect(detail.translator, 'Орчуулагч');
    expect(detail.chapters.map((c) => c.id), [
      CatalogHarness.episodeA,
      CatalogHarness.episodeB,
    ]);
    expect(
      detail.chapters.every((c) => c.pages.isEmpty && c.requiresAccessCheck),
      isTrue,
    );
    expect(detail.comments, isEmpty);
    expect(detail.ranking, isNull);
  });

  test('episode URL uses row ID and preserves server page order, image URL and dimensions', () async {
    final h = harness();
    final manga = await h.repo.fetchEpisode(
      CatalogHarness.seriesA,
      CatalogHarness.episodeB,
    );
    final chapter = manga.chapters.last;
    expect(h.calls('episodes/${CatalogHarness.episodeB}'), hasLength(1));
    expect(chapter.id, CatalogHarness.episodeB);
    expect(chapter.pages.map((p) => p.id), ['page-1', 'page-2']);
    expect(chapter.pages.first.image.asset, isFalse);
    expect(
      chapter.pages.first.image.location,
      'https://img.example.test/reader-1.webp',
    );
    expect(chapter.pages.first.aspectRatio, 720 / 1100);
    expect(chapter.requiresAccessCheck, isFalse);
  });

  test('hero artwork maps variants, palette and CHARACTER mode', () {
    final series = ApiSeries({
      ...CatalogHarness.series(),
      'heroImageMode': 'THUMBNAIL',
      'heroArtwork': {
        'mode': 'CHARACTER',
        'revision': 'r1',
        'background': {
          'sourceUrl': 'https://img.test/source.jpg',
          'variants': [
            {'url': 'https://img.test/small.webp', 'width': 400},
            {'url': 'https://img.test/large.webp', 'width': 1400},
          ],
        },
        'character': {
          'sourceUrl': 'https://img.test/character.png',
          'variants': [],
        },
        'palette': {
          'background': '#102030',
          'surface': '#203040',
          'accent': '#c5a059',
          'foreground': '#ffffff',
        },
      },
    });
    final detail = series.detail();
    expect(detail.heroBackground?.location, 'https://img.test/large.webp');
    expect(detail.heroForeground?.location, 'https://img.test/character.png');
    expect(detail.detailThemeOverride?.surface?.toARGB32(), 0xff203040);
    expect(
      ApiSeries({
        ...CatalogHarness.series(),
        'characterImageUrl': 'https://img.test/a.png',
      }).character,
      isNull,
    );
  });

  for (final status in [400, 404, 429]) {
    test(
      'backend error $status is visible and never replaced by mocks',
      () async {
        final h = harness();
        h.handler = (_) => authReply({
          'message': 'Серверийн алдаа',
          'code': 'FAIL',
        }, status: status);
        await h.repo.refresh();
        expect(h.repo.homeError, 'Серверийн алдаа');
        expect(h.repo.snapshot.home.state, FeedState.error);
        expect(h.repo.snapshot.manga, isEmpty);
        await expectLater(
          h.repo.search(),
          throwsA(
            isA<ApiFailure>().having((e) => e.statusCode, 'status', status),
          ),
        );
      },
    );
  }

  test(
    'wrapped catalog and Home payloads are rejected rather than silently empty',
    () async {
      final h = harness();
      h.handler = (r) => r.path == 'series'
          ? authReply({
              'data': [CatalogHarness.series()],
            })
          : h.respond(r);
      await expectLater(h.repo.search(), throwsA(isA<FormatException>()));
      await h.repo.refresh();
      expect(h.repo.snapshot.home.state, FeedState.error);
    },
  );

  test(
    'failed detail retries and wrong-series episodes cannot enter the cache',
    () async {
      final h = harness();
      var fail = true;
      h.handler = (r) => r.path == 'series/${CatalogHarness.seriesA}' && fail
          ? authReply({'message': 'Дахин оролдоно уу.'}, status: 429)
          : h.respond(r);
      await expectLater(
        h.repo.fetchDetail(CatalogHarness.seriesA),
        throwsA(isA<ApiFailure>()),
      );
      fail = false;
      expect(
        (await h.repo.fetchDetail(CatalogHarness.seriesA)).id,
        CatalogHarness.seriesA,
      );
      h.handler = (r) => r.path == 'episodes/${CatalogHarness.episodeA}'
          ? authReply({
              ...CatalogHarness.episode(pages: true),
              'seriesId': CatalogHarness.seriesB,
            })
          : h.respond(r);
      await expectLater(
        h.repo.fetchEpisode(CatalogHarness.seriesA, CatalogHarness.episodeA),
        throwsA(isA<ApiFailure>()),
      );
      expect(
        h.repo.snapshot.find(CatalogHarness.seriesA)?.chapters.first.pages,
        isEmpty,
      );
    },
  );

  test('session change clears cached content and ignores a delayed previous response', () async {
    final h = harness();
    await h.repo.refresh();
    final sent = Completer<void>(), response = Completer<ResponseBody>();
    h.handler = (r) {
      if (r.path == 'series') {
        sent.complete();
        return response.future;
      }
      return h.respond(r);
    };
    final pending = h.repo.search();
    final failure = expectLater(pending, throwsA(isA<ApiFailure>()));
    await sent.future;
    h.repo.resetForSession();
    expect(h.repo.snapshot.manga, isEmpty);
    response.complete(authReply([CatalogHarness.series()]));
    await failure;
    expect(h.repo.snapshot.manga, isEmpty);
    expect(h.repo.scope, 1);
  });

  test(
    'empty responses stay empty and never synthesize catalog content',
    () async {
      final h = harness();
      h.handler = (r) => r.path == 'curation/home'
          ? authReply({'sections': {}})
          : authReply([]);
      await h.repo.refresh();
      expect(h.repo.snapshot.home.state, FeedState.ready);
      expect(h.repo.snapshot.manga, isEmpty);
      expect(h.repo.snapshot.featuredIds, isEmpty);
      expect(h.repo.snapshot.home.latestChapters, isEmpty);
    },
  );

  test(
    'controller uses backend search results without a second title filter',
    () async {
      final h = harness();
      final controller = MangaCatalogController(h.repo);
      addTearDown(controller.dispose);
      controller.setQuery('description-only match');
      await controller.load();
      expect(controller.visibleManga, hasLength(2));
      expect(
        h.calls('series').last.queryParameters['q'],
        'description-only match',
      );
      controller.setRemoteStatus('status-completed');
      await controller.load();
      expect(controller.visibleManga, isEmpty);
      expect(controller.statuses, hasLength(2));
    },
  );

  test('an older search response cannot overwrite the new query', () async {
    final h = harness();
    final controller = MangaCatalogController(h.repo);
    addTearDown(controller.dispose);
    final sent = Completer<void>(), response = Completer<ResponseBody>();
    h.handler = (r) {
      if (r.path == 'series' && r.queryParameters['q'] == 'old') {
        if (!sent.isCompleted) sent.complete();
        return response.future;
      }
      return h.respond(r);
    };
    controller.setQuery('old');
    final old = controller.load();
    await sent.future;
    controller.setQuery('none');
    await controller.load();
    response.complete(authReply([CatalogHarness.series()]));
    await old;
    expect(controller.filter.query, 'none');
    expect(controller.visibleManga, isEmpty);
    expect(controller.isLoading, isFalse);
  });
  test('custom backend statuses retain their actual Home label and color', () {
    final record = ApiSeries({
      ...CatalogHarness.series(),
      'status': {
        ...CatalogHarness.status(),
        'id': 'status-hiatus',
        'name': 'Завсарласан',
        'color': '#123456',
        'isDefault': false,
      },
    });
    expect(record.preview().statusName, 'Завсарласан');
    expect(record.preview().statusColor?.toARGB32(), 0xff123456);
    expect(record.detail().status, 'Завсарласан');
  });

  test('a response denying access cannot expose its page payload', () async {
    final h = harness();
    const episodeId = CatalogHarness.episodeA;
    h.handler = (r) => r.path == 'episodes/$episodeId'
        ? authReply({
            ...CatalogHarness.episode(pages: true),
            'hasAccess': false,
          })
        : h.respond(r);
    final manga = await h.repo.fetchEpisode(CatalogHarness.seriesA, episodeId);
    final denied = manga.chapters.first;
    expect(denied.readable, isFalse);
    expect(denied.pages, isEmpty);
    expect(denied.requiresAccessCheck, isFalse);
  });
}
