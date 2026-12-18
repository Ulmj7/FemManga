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

  test('Home sends GET without parameters or a bearer for a guest', () async {
    final h = harness();
    await h.repo.refresh();
    final request = h.calls('curation/home').single;
    expect(request.method, 'GET');
    expect(request.uri.toString(), 'https://example.test/api/curation/home');
    expect(request.queryParameters, isEmpty);
    expect(request.data, isNull);
    expect(request.headers.containsKey('Authorization'), isFalse);
    expect(h.repo.homeError, isNull);
    expect(h.repo.snapshot.home.state, FeedState.ready);
  });

  test(
    'LAN Home refresh replaces the last successful catalog quietly',
    () async {
      final h = CatalogHarness(liveRefresh: true);
      addTearDown(h.dispose);
      var catalog = [CatalogHarness.series()];
      var available = true;
      h.handler = (request) => switch (request.path) {
        'series' => available ? authReply(catalog) : authReply({}, status: 503),
        'curation/home' => authReply({'sections': {}}),
        'episodes/latest' => authReply([]),
        _ => h.respond(request),
      };

      await h.repo.refresh();
      final states = <FeedState>[];
      h.repo.addListener(() => states.add(h.repo.snapshot.home.state));
      available = false;
      await h.repo.refresh(background: true);
      expect(h.repo.snapshot.find(CatalogHarness.seriesA), isNotNull);
      expect(h.repo.homeError, isNull);

      available = true;
      catalog = [
        CatalogHarness.series(title: 'Updated title'),
        CatalogHarness.series(id: CatalogHarness.seriesB),
      ];
      await h.repo.refresh(background: true);
      expect(
        h.repo.snapshot.find(CatalogHarness.seriesA)?.title,
        'Updated title',
      );
      expect(h.repo.snapshot.find(CatalogHarness.seriesB), isNotNull);

      catalog = [CatalogHarness.series(id: CatalogHarness.seriesB)];
      await h.repo.refresh(background: true);
      expect(h.repo.snapshot.find(CatalogHarness.seriesA), isNull);
      expect(states, [FeedState.ready, FeedState.ready]);
    },
  );

  test(
    'sparse curation updates artwork without erasing catalog metadata',
    () async {
      final h = harness();
      h.handler = (r) => r.path == 'curation/home'
          ? authReply({
              'sections': {
                'HERO': [
                  {
                    'position': 1,
                    'seriesId': CatalogHarness.seriesA,
                    'series': {
                      'id': CatalogHarness.seriesA,
                      'title': 'Сонгосон манга',
                      'thumbnail': 'https://img.test/curated.webp',
                    },
                  },
                ],
              },
            })
          : h.respond(r);
      await h.repo.refresh();
      final series = h.repo.snapshot.find(CatalogHarness.seriesA)!;
      expect(series.title, 'Сонгосон манга');
      expect(series.cover?.location, 'https://img.test/curated.webp');
      expect(series.chatEnabled, isFalse);
      expect(series.translator, 'Орчуулагч');
      expect(series.genres, ['Онцгой төрөл']);
    },
  );

  test('unusable curation rows do not discard valid home sections', () async {
    final h = harness();
    h.handler = (r) => r.path == 'curation/home'
        ? authReply({
            'sections': {
              'HERO': [
                null,
                {'series': null},
                {'series': CatalogHarness.series(title: ' ')},
                {
                  'seriesId': CatalogHarness.seriesB,
                  'series': CatalogHarness.series(),
                },
                {
                  'series': {
                    ...CatalogHarness.series(),
                    'status': {'id': 'broken-status'},
                  },
                },
                {
                  'series': {
                    ...CatalogHarness.series(),
                    'genres': [
                      {
                        'genre': {'id': 'broken-genre'},
                      },
                    ],
                  },
                },
                {'position': 1, 'series': CatalogHarness.series()},
              ],
              'RECOMMENDED': [
                {'series': CatalogHarness.series(id: CatalogHarness.seriesB)},
              ],
            },
          })
        : h.respond(r);
    await h.repo.refresh();
    expect(h.repo.homeError, isNull);
    expect(h.repo.snapshot.home.state, FeedState.ready);
    expect(h.repo.snapshot.featuredIds, [CatalogHarness.seriesA]);
    expect(
      h.repo.snapshot.home.recommendations.single.id,
      CatalogHarness.seriesB,
    );
  });

  test(
    'curation honors activity windows, position and unique series per section',
    () async {
      final h = harness();
      h.handler = (r) => r.path == 'curation/home'
          ? authReply({
              'sections': {
                'HERO': [
                  {
                    'position': 3,
                    'series': CatalogHarness.series(id: CatalogHarness.seriesB),
                  },
                  {
                    'isActive': false,
                    'series': CatalogHarness.series(id: 'inactive'),
                  },
                  {
                    'startsAt': '2100-01-01T00:00:00Z',
                    'series': CatalogHarness.series(id: 'future'),
                  },
                  {
                    'endsAt': '2000-01-01T00:00:00Z',
                    'series': CatalogHarness.series(id: 'expired'),
                  },
                  {
                    'startsAt': 'not-a-date',
                    'series': CatalogHarness.series(id: 'invalid-window'),
                  },
                  {
                    'position': 2,
                    'startsAt': '2000-01-01T08:00:00+08:00',
                    'endsAt': '2100-01-01T08:00:00+08:00',
                    'series': CatalogHarness.series(),
                  },
                  {'position': 5, 'series': CatalogHarness.series()},
                ],
                'NEW_RELEASE': [
                  {'series': CatalogHarness.series()},
                ],
                'COMPLETED': [
                  {'series': CatalogHarness.series(completed: true)},
                ],
              },
            })
          : h.respond(r);
      await h.repo.refresh();
      final catalog = h.repo.snapshot;
      expect(h.repo.homeError, isNull);
      expect(catalog.featuredIds, [
        CatalogHarness.seriesA,
        CatalogHarness.seriesB,
      ]);
      expect(
        catalog.manga.map((m) => m.id),
        unorderedEquals([CatalogHarness.seriesA, CatalogHarness.seriesB]),
      );
      expect(catalog.home.newReleases.single.id, CatalogHarness.seriesA);
      expect(catalog.home.completed.single.id, CatalogHarness.seriesA);
      expect(catalog.home.completed.single.status, MangaStatus.completed);
    },
  );

  for (final (name, body) in <(String, Object?)>[
    ('null', null),
    ('array', []),
    (
      'data envelope',
      {
        'data': {'sections': {}},
      },
    ),
    ('invalid sections', {'sections': []}),
    (
      'invalid section array',
      {
        'sections': {'HERO': {}},
      },
    ),
  ]) {
    test('Home rejects $name instead of reporting an empty success', () async {
      final h = harness();
      h.handler = (r) =>
          r.path == 'curation/home' ? authReply(body) : h.respond(r);
      await h.repo.refresh();
      expect(h.repo.snapshot.home.state, FeedState.error);
      expect(h.repo.homeError, isNotEmpty);
      expect(h.repo.snapshot.manga, isEmpty);
    });
  }

  test('a failed refresh cannot publish a partially updated catalog', () async {
    final h = harness();
    await h.repo.refresh();
    final before = h.repo.snapshot;
    h.handler = (r) => switch (r.path) {
      'curation/home' => authReply({
        'sections': {
          'HERO': [
            {'series': CatalogHarness.series(id: 'new-series')},
          ],
        },
      }),
      'episodes/latest' => authReply([CatalogHarness.episode(n: -1)]),
      _ => h.respond(r),
    };
    await h.repo.refresh();
    expect(h.repo.snapshot.home.state, FeedState.error);
    expect(h.repo.snapshot.find('new-series'), isNull);
    expect(h.repo.snapshot.featuredIds, before.featuredIds);
    expect(h.repo.snapshot.home.latestChapters, before.home.latestChapters);
    h.handler = null;
    await h.repo.refresh();
    expect(h.repo.homeError, isNull);
    expect(h.repo.snapshot.home.state, FeedState.ready);
  });

  test(
    'malformed catalog metadata fails before the snapshot changes',
    () async {
      final h = harness();
      await h.repo.refresh();
      final before = h.repo.snapshot;
      h.handler = (r) => switch (r.path) {
        'series' => authReply([
          {
            ...CatalogHarness.series(),
            'status': {'id': 'broken-status'},
          },
        ]),
        'curation/home' => authReply({'sections': {}}),
        'episodes/latest' => authReply([]),
        _ => h.respond(r),
      };
      await h.repo.refresh();
      expect(h.repo.homeError, isNotEmpty);
      expect(h.repo.snapshot.home.state, FeedState.error);
      expect(h.repo.snapshot.featuredIds, before.featuredIds);
      expect(
        h.repo.snapshot.manga.map((m) => m.id),
        before.manga.map((m) => m.id),
      );
    },
  );

  test(
    'Home preserves a curation 429 message and reloads on explicit retry',
    () async {
      final h = harness();
      h.handler = (r) => r.path == 'curation/home'
          ? authReply({'message': 'Түр хүлээнэ үү.'}, status: 429)
          : h.respond(r);
      await h.repo.refresh();
      expect(h.repo.homeError, 'Түр хүлээнэ үү.');
      expect(h.repo.snapshot.home.state, FeedState.error);
      expect(h.calls('curation/home'), hasLength(1));
      h.handler = null;
      await h.repo.refresh();
      expect(h.repo.homeError, isNull);
      expect(h.repo.snapshot.home.state, FeedState.ready);
      expect(h.calls('curation/home'), hasLength(2));
    },
  );

  test(
    'a rejected optional bearer rotates once and retries curation',
    () async {
      final h = harness();
      await h.auth.login();
      h.handler = (r) =>
          r.path == 'curation/home' &&
              r.headers['Authorization'] == 'Bearer access-1'
          ? authReply({'code': 'ACCESS_TOKEN_INVALID'}, status: 401)
          : h.respond(r);
      await h.repo.refresh();
      expect(h.repo.homeError, isNull);
      expect(h.repo.snapshot.home.state, FeedState.ready);
      expect(h.auth.calls('auth/mobile/refresh'), hasLength(1));
      expect(h.calls('curation/home').map((r) => r.headers['Authorization']), [
        'Bearer access-1',
        'Bearer access-2',
      ]);
      expect(h.auth.auth.authenticated, isTrue);
    },
  );

  test('concurrent home refreshes share one curation request', () async {
    final h = harness();
    final first = h.repo.refresh();
    expect(identical(first, h.repo.refresh()), isTrue);
    await first;
    expect(h.calls('curation/home'), hasLength(1));
    expect(h.calls('series'), hasLength(1));
    expect(h.calls('episodes/latest'), hasLength(1));
  });

  test(
    'a late previous-session curation cannot replace the new home',
    () async {
      final h = harness();
      final sent = Completer<void>(), response = Completer<ResponseBody>();
      h.handler = (r) {
        if (r.path == 'curation/home' && !sent.isCompleted) {
          sent.complete();
          return response.future;
        }
        return h.respond(r);
      };
      final old = h.repo.refresh();
      await sent.future;
      h.repo.resetForSession();
      await h.repo.refresh();
      response.complete(
        authReply({
          'sections': {
            'HERO': [
              {'series': CatalogHarness.series(id: 'previous-account')},
            ],
          },
        }),
      );
      await old;
      expect(h.repo.homeError, isNull);
      expect(h.repo.snapshot.home.state, FeedState.ready);
      expect(h.repo.snapshot.find('previous-account'), isNull);
      expect(h.repo.snapshot.featuredIds, [
        CatalogHarness.seriesA,
        CatalogHarness.seriesB,
      ]);
    },
  );
}
