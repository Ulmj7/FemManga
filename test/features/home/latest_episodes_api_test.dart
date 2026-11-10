import 'dart:async';

import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/core/home_feed_data.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/catalog_api_harness.dart';
import '../../helpers/mobile_auth_harness.dart';

void main() {
  CatalogHarness harness() {
    final h = CatalogHarness();
    addTearDown(h.dispose);
    return h;
  }

  for (final signedIn in [false, true]) {
    test(
      'latest uses a public parameterless GET (signed in: $signedIn)',
      () async {
        final h = harness();
        if (signedIn) await h.auth.login();
        await h.repo.refresh();
        final request = h.calls('episodes/latest').single;
        expect(request.method, 'GET');
        expect(
          request.uri.toString(),
          'https://example.test/api/episodes/latest',
        );
        expect(request.queryParameters, isEmpty);
        expect(request.data, isNull);
        expect(request.headers.containsKey('Authorization'), isFalse);
        expect(h.repo.homeError, isNull);
        if (signedIn) {
          expect(h.calls('series').single.headers['Authorization'], isNotEmpty);
        }
      },
    );
  }

  test('explicit deleted and unpublished episodes are excluded', () async {
    final h = harness();
    h.handler = (r) => r.path == 'episodes/latest'
        ? authReply([
            {...CatalogHarness.episode(), 'isDeleted': true},
            {...CatalogHarness.episode(id: 'draft'), 'status': 'DRAFT'},
            CatalogHarness.episode(id: CatalogHarness.episodeB),
          ])
        : h.respond(r);
    await h.repo.refresh();
    expect(h.repo.homeError, isNull);
    expect(h.repo.snapshot.home.latestChapters.map((c) => c.chapterId), [
      CatalogHarness.episodeB,
    ]);
  });

  test(
    'contradictory series identities cannot replace confirmed home data',
    () async {
      final h = harness();
      await h.repo.refresh();
      final before = h.repo.snapshot;
      h.handler = (r) => r.path == 'episodes/latest'
          ? authReply([
              {
                ...CatalogHarness.episode(),
                'series': CatalogHarness.series(id: 'unrelated-series'),
              },
            ])
          : h.respond(r);
      await h.repo.refresh();
      expect(h.repo.homeError, isNotEmpty);
      expect(h.repo.snapshot.home.state, FeedState.error);
      expect(h.repo.snapshot.home.latestChapters, before.home.latestChapters);
      expect(h.repo.snapshot.find('unrelated-series'), isNull);
    },
  );

  test(
    'an omitted seriesId uses embedded identity without a duplicate fallback',
    () async {
      final h = harness();
      final episode = CatalogHarness.episode()..remove('seriesId');
      h.handler = (r) =>
          r.path == 'episodes/latest' ? authReply([episode]) : h.respond(r);
      await h.repo.refresh();
      expect(h.repo.homeError, isNull);
      final latest = h.repo.snapshot.home.latestChapters.single;
      expect(latest.id, CatalogHarness.seriesA);
      expect(latest.chapterId, CatalogHarness.episodeA);
    },
  );

  test('uncurated rows preserve server order, distinct chapters and fractional numbers', () async {
    final h = harness();
    final fractional = CatalogHarness.episode(
      id: CatalogHarness.episodeB,
      n: 1.5,
    );
    h.handler = (r) => switch (r.path) {
      'curation/home' => authReply({'sections': {}}),
      'episodes/latest' => authReply([
        fractional,
        CatalogHarness.episode(n: 0),
        fractional,
      ]),
      _ => h.respond(r),
    };
    await h.repo.refresh();
    expect(h.repo.homeError, isNull);
    final latest = h.repo.snapshot.home.latestChapters;
    expect(latest.map((c) => c.chapterId), [
      CatalogHarness.episodeB,
      CatalogHarness.episodeA,
    ]);
    expect(latest.map((c) => c.chapterLabel), ['Бүлэг 1.5', 'Бүлэг 0']);
  });

  test('curation keeps its priority and falls back to detail when no episode exists', () async {
    final h = harness();
    h.handler = (r) => r.path == 'curation/home'
        ? authReply({
            'sections': {
              'LATEST_CHAPTER': [
                {
                  'position': 1,
                  'series': CatalogHarness.series(id: CatalogHarness.seriesB),
                },
                {'position': 2, 'series': CatalogHarness.series()},
              ],
            },
          })
        : h.respond(r);
    await h.repo.refresh();
    final latest = h.repo.snapshot.home.latestChapters;
    expect(h.repo.homeError, isNull);
    expect(latest.map((c) => c.id), [
      CatalogHarness.seriesB,
      CatalogHarness.seriesA,
      CatalogHarness.seriesA,
    ]);
    expect(latest.map((c) => c.chapterId), [
      null,
      CatalogHarness.episodeB,
      CatalogHarness.episodeA,
    ]);
  });

  test('an empty latest array stays empty without curated rows', () async {
    final h = harness();
    h.handler = (r) => switch (r.path) {
      'curation/home' => authReply({'sections': {}}),
      'episodes/latest' => authReply([]),
      _ => h.respond(r),
    };
    await h.repo.refresh();
    expect(h.repo.homeError, isNull);
    expect(h.repo.snapshot.home.state, FeedState.ready);
    expect(h.repo.snapshot.home.latestChapters, isEmpty);
  });

  for (final (name, body) in <(String, Object)>[
    (
      'data envelope',
      {
        'data': [CatalogHarness.episode()],
      },
    ),
    (
      'null embedded series',
      [
        {...CatalogHarness.episode(), 'series': null},
      ],
    ),
  ]) {
    test('latest rejects $name and preserves the previous snapshot', () async {
      final h = harness();
      await h.repo.refresh();
      final before = h.repo.snapshot;
      h.handler = (r) =>
          r.path == 'episodes/latest' ? authReply(body) : h.respond(r);
      await h.repo.refresh();
      expect(h.repo.homeError, isNotEmpty);
      expect(h.repo.snapshot.home.state, FeedState.error);
      expect(h.repo.snapshot.home.latestChapters, before.home.latestChapters);
    });
  }

  for (final status in [429, 503]) {
    test(
      'latest $status keeps backend text and recovers on explicit retry',
      () async {
        final h = harness();
        await h.repo.refresh();
        final before = h.repo.snapshot;
        h.handler = (r) => r.path == 'episodes/latest'
            ? authReply({'message': 'Түр хүлээнэ үү.'}, status: status)
            : h.respond(r);
        await h.repo.refresh();
        expect(h.repo.homeError, 'Түр хүлээнэ үү.');
        expect(h.repo.snapshot.home.state, FeedState.error);
        expect(h.repo.snapshot.home.latestChapters, before.home.latestChapters);
        expect(h.calls('episodes/latest'), hasLength(2));
        h.handler = null;
        await h.repo.refresh();
        expect(h.repo.homeError, isNull);
        expect(h.repo.snapshot.home.state, FeedState.ready);
        expect(h.calls('episodes/latest'), hasLength(3));
      },
    );
  }

  test(
    'a late previous-session latest response cannot restore old home data',
    () async {
      final h = harness();
      final sent = Completer<void>(), response = Completer<ResponseBody>();
      h.handler = (r) {
        if (r.path == 'episodes/latest' && !sent.isCompleted) {
          sent.complete();
          return response.future;
        }
        return h.respond(r);
      };
      final old = h.repo.refresh();
      await sent.future;
      h.repo.resetForSession();
      await h.repo.refresh();
      final before = h.repo.snapshot;
      response.complete(
        authReply([
          {
            ...CatalogHarness.episode(),
            'seriesId': 'previous-account',
            'series': CatalogHarness.series(id: 'previous-account'),
          },
        ]),
      );
      await old;
      expect(h.repo.homeError, isNull);
      expect(h.repo.snapshot.home.latestChapters, before.home.latestChapters);
      expect(h.repo.snapshot.find('previous-account'), isNull);
    },
  );
}
