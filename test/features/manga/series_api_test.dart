import 'package:dollsmanga_mobile_app/core/network/api_failure.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/catalog_api_harness.dart';
import '../../helpers/mobile_auth_harness.dart';

void main() {
  CatalogHarness harness() {
    final h = CatalogHarness();
    addTearDown(h.dispose);
    return h;
  }

  for (final field in ['status', 'genres']) {
    test('malformed $field cannot partially update the search cache', () async {
      final h = harness();
      await h.repo.search();
      var notifications = 0;
      h.repo.addListener(() => notifications++);
      h.handler = (r) => r.path == 'series'
          ? authReply([
              CatalogHarness.series(title: 'Unconfirmed change'),
              CatalogHarness.series(id: 'unconfirmed-series'),
              {
                ...CatalogHarness.series(id: CatalogHarness.seriesB),
                field: field == 'status'
                    ? {'id': 'broken-status'}
                    : [
                        {
                          'genre': {'id': 'broken-genre'},
                        },
                      ],
              },
            ])
          : h.respond(r);
      await expectLater(h.repo.search(), throwsA(isA<FormatException>()));
      expect(notifications, 0);
      final snapshot = h.repo.snapshot;
      expect(snapshot.find(CatalogHarness.seriesA)?.title, 'Сарны манга');
      expect(snapshot.find('unconfirmed-series'), isNull);
      expect(snapshot.manga, hasLength(2));
    });
  }

  test(
    'the documented slim array maps artwork and flags without inventing totals',
    () async {
      final h = harness();
      h.handler = (_) => authReply([
        {
          'id': CatalogHarness.seriesA,
          'title': 'Серверийн манга',
          'description': 'Серверийн тайлбар',
          'thumbnail': 'https://img.test/thumbnail.webp',
          'banner': 'https://img.test/banner.webp',
          'heroImageMode': 'THUMBNAIL',
          'characterImageUrl': 'https://img.test/legacy-character.png',
          'heroArtwork': {
            'revision': 'revision-1',
            'mode': 'CHARACTER',
            'background': {
              'sourceUrl': 'https://img.test/background.jpg',
              'variants': [
                {'url': 'https://img.test/background-1400.webp', 'width': 1400},
              ],
            },
            'character': {
              'sourceUrl': 'https://img.test/character.png',
              'variants': [],
            },
            'palette': {
              'background': '#7FbA59',
              'surface': '#fB0E13',
              'accent': '#6CC3e0',
              'foreground': '#4afB8a',
            },
          },
          'views': 123,
          'followers': 9,
          'isAdult': true,
          'chatEnabled': false,
        },
      ]);
      final row = (await h.repo.fetchAll()).single;
      expect(row.description, 'Серверийн тайлбар');
      expect(row.coverPath, 'https://img.test/thumbnail.webp');
      expect(row.heroBackgroundPath, 'https://img.test/background-1400.webp');
      expect(row.heroForegroundPath, 'https://img.test/character.png');
      expect(row.views, '123');
      expect(row.followers, 9);
      expect(row.isAdult, isTrue);
      expect(row.chatEnabled, isFalse);
      expect(row.chapterCount, 0);
      expect(row.rating, 0);
      expect(row.catalogGenres, isEmpty);
      final cached = h.repo.snapshot.find(row.id)!;
      expect(cached.heroForeground?.location, row.heroForegroundPath);
      expect(cached.detailThemeOverride?.background.toARGB32(), 0xff7fba59);
      expect(cached.detailThemeOverride?.accent.toARGB32(), 0xff6cc3e0);
      expect(cached.chatEnabled, isFalse);
      expect(cached.adult, isTrue);
      expect(cached.chapters, isEmpty);
    },
  );

  test(
    'a rejected bearer retries the exact search filters once after rotation',
    () async {
      final h = harness();
      await h.auth.login();
      h.handler = (r) =>
          r.path == 'series' && r.headers['Authorization'] == 'Bearer access-1'
          ? authReply({
              'message': 'Токен хүчингүй байна',
              'code': 'ACCESS_TOKEN_INVALID',
            }, status: 401)
          : h.respond(r);
      final result = await h.repo.search(
        q: '  Moon & 星  ',
        genre: 'custom-genre',
        status: 'status-ongoing',
      );
      expect(result, hasLength(2));
      expect(h.auth.calls('auth/mobile/refresh'), hasLength(1));
      final requests = h.calls('series');
      expect(requests.map((r) => r.headers['Authorization']), [
        'Bearer access-1',
        'Bearer access-2',
      ]);
      for (final request in requests) {
        expect(request.queryParameters, {
          'q': 'Moon & 星',
          'genre': 'custom-genre',
          'status': 'status-ongoing',
        });
        expect(request.data, isNull);
      }
    },
  );

  test(
    'a second 401 does not silently retry the same search as a guest',
    () async {
      final h = harness();
      await h.auth.login();
      h.handler = (_) => authReply({
        'message': 'Токен хүчингүй байна',
        'code': 'ACCESS_TOKEN_INVALID',
      }, status: 401);
      await expectLater(
        h.repo.search(),
        throwsA(isA<ApiFailure>().having((e) => e.statusCode, 'status', 401)),
      );
      expect(h.calls('series'), hasLength(2));
      expect(h.auth.calls('auth/mobile/refresh'), hasLength(1));
      expect(
        h.calls('series').every((r) => r.headers.containsKey('Authorization')),
        isTrue,
      );
      expect(h.auth.auth.authenticated, isFalse);
    },
  );

  for (final status in [403, 503]) {
    test(
      'a search $status preserves the server message without changing cached content',
      () async {
        final h = harness();
        await h.repo.search();
        h.handler = (_) => authReply({
          'message': 'Серверийн тайлбарласан алдаа',
        }, status: status);
        await expectLater(
          h.repo.search(),
          throwsA(
            isA<ApiFailure>()
                .having((e) => e.statusCode, 'status', status)
                .having(
                  (e) => e.message,
                  'message',
                  'Серверийн тайлбарласан алдаа',
                ),
          ),
        );
        expect(h.calls('series'), hasLength(2));
        expect(h.repo.snapshot.manga, hasLength(2));
      },
    );
  }
}
