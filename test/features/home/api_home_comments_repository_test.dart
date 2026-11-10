import 'package:dollsmanga_mobile_app/core/comments/comment_date_label.dart';
import 'package:dollsmanga_mobile_app/core/network/api_failure.dart';
import 'package:dollsmanga_mobile_app/features/home/data/api_home_comments_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/community_harness.dart';
import '../../helpers/home_comments_fixture.dart';

void main() {
  late ApiHarness server;
  late ApiHomeCommentsRepository api;
  setUp(() {
    server = ApiHarness();
    api = ApiHomeCommentsRepository(server.public);
    server.on(
      'GET',
      'comments/home',
      (_) => successReply({
        'comments': [homeCommentJson()],
        'nextCursor': null,
      }),
    );
  });
  tearDown(() => server.dispose());

  test(
    'GET is public even when signed in, with a limit and no first cursor',
    () async {
      await server.start();
      await api.fetch();
      final request = server.requests.single;
      expect(
        request.uri.toString(),
        'https://example.test/api/comments/home?limit=20',
      );
      expect(request.method, 'GET');
      expect(request.data, isNull);
      expect(request.headers.containsKey('Authorization'), isFalse);
    },
  );

  test('passes the UUID cursor and allowed page size unchanged', () async {
    await api.fetch(cursor: homeCommentA, limit: 50);
    expect(server.requests.single.queryParameters, {
      'cursor': homeCommentA,
      'limit': 50,
    });
  });

  test('maps profile avatar and series poster separately and keeps nullable images', () async {
    final row = homeCommentJson();
    (row['user'] as Map)['avatar'] = 'https://img.test/profile.webp';
    (row['series'] as Map)['posterImage'] = 'https://img.test/poster.webp';
    server.on(
      'GET',
      'comments/home',
      (_) => successReply({
        'comments': [row, homeCommentJson(id: homeCommentB, episode: true)],
        'nextCursor': homeCommentB,
      }),
    );
    final page = await api.fetch();
    expect(page.items.map((note) => note.id), [homeCommentA, homeCommentB]);
    final first = page.items.first;
    expect(first.userId, '99999999-9999-4999-8999-999999999999');
    expect(first.displayName, 'Сонгосон уншигч');
    expect(first.comment, 'Сонгосон сэтгэгдэл');
    expect(first.mangaId, ApiHarness.seriesA);
    expect(first.mangaTitle, 'Сонгосон манга');
    expect(first.avatarAssetPath, 'https://img.test/profile.webp');
    expect(first.mangaCoverAssetPath, 'https://img.test/poster.webp');
    expect(first.createdAt, DateTime.utc(2026, 10, 25, 18, 43, 51, 352));
    expect(first.chapterId, isNull);
    expect(page.items.last.chapterId, ApiHarness.episodeA);
    expect(page.items.last.avatarAssetPath, isNull);
    expect(page.items.last.mangaCoverAssetPath, isNull);
    expect(page.nextCursor, homeCommentB);
  });

  test(
    'keeps the server selection and ordering without synthesizing notes',
    () async {
      server.on(
        'GET',
        'comments/home',
        (_) => successReply({
          'comments': [homeCommentJson(id: homeCommentB), homeCommentJson()],
          'nextCursor': null,
        }),
      );
      expect((await api.fetch()).items.map((note) => note.id), [
        homeCommentB,
        homeCommentA,
      ]);
      server.on(
        'GET',
        'comments/home',
        (_) => successReply({'comments': [], 'nextCursor': null}),
      );
      final empty = await api.fetch();
      expect(empty.items, isEmpty);
      expect(empty.nextCursor, isNull);
      expect(server.requests.every((r) => r.path == 'comments/home'), isTrue);
    },
  );

  test('unusable, deleted, reply and adult rows are skipped', () async {
    server.on(
      'GET',
      'comments/home',
      (_) => successReply({
        'comments': [
          null,
          'not an object',
          {...homeCommentJson(), 'id': ' '},
          {...homeCommentJson(), 'content': ''},
          {...homeCommentJson(), 'createdAt': 'not a date'},
          {...homeCommentJson(), 'targetType': 'UNKNOWN'},
          {...homeCommentJson(), 'targetId': 'another-series'},
          {
            ...homeCommentJson(),
            'user': {'name': 'Missing identity'},
          },
          {...homeCommentJson(), 'series': null},
          {...homeCommentJson(), 'isDeleted': true},
          {...homeCommentJson(), 'parentId': homeCommentB},
          {
            ...homeCommentJson(),
            'series': {
              'id': ApiHarness.seriesA,
              'title': '18+',
              'isAdult': true,
            },
          },
          homeCommentJson(id: homeCommentB),
        ],
        'nextCursor': null,
      }),
    );
    expect((await api.fetch()).items.map((note) => note.id), [homeCommentB]);
  });

  test(
    'invalid image URLs become null and offset timestamps become UTC',
    () async {
      final row = homeCommentJson();
      row['createdAt'] = '2026-10-26T02:43:51.352+08:00';
      (row['user'] as Map)['avatar'] = 'file:///private/avatar.jpg';
      (row['series'] as Map)['posterImage'] = '/uploads/poster.jpg';
      server.on(
        'GET',
        'comments/home',
        (_) => successReply({
          'comments': [row],
          'nextCursor': null,
        }),
      );
      final note = (await api.fetch()).items.single;
      expect(note.createdAt, DateTime.utc(2026, 10, 25, 18, 43, 51, 352));
      expect(note.avatarAssetPath, isNull);
      expect(note.mangaCoverAssetPath, isNull);
    },
  );

  final invalidBodies = <String, Object?>{
    'direct data': {'comments': [], 'nextCursor': null},
    'missing status': {
      'data': {'comments': [], 'nextCursor': null},
    },
    'error status': {
      'status': 'error',
      'data': {'comments': [], 'nextCursor': null},
    },
    'non-object data': {'status': 'success', 'data': []},
    'missing comments': {
      'status': 'success',
      'data': {'nextCursor': null},
    },
    'non-list comments': {
      'status': 'success',
      'data': {'comments': {}, 'nextCursor': null},
    },
    'missing cursor': {
      'status': 'success',
      'data': {'comments': []},
    },
    'empty cursor': {
      'status': 'success',
      'data': {'comments': [], 'nextCursor': ''},
    },
    'invalid cursor': {
      'status': 'success',
      'data': {'comments': [], 'nextCursor': 'bad'},
    },
    'numeric cursor': {
      'status': 'success',
      'data': {'comments': [], 'nextCursor': 1},
    },
  };
  invalidBodies.forEach((name, body) {
    test('rejects $name rather than reporting an empty selection', () async {
      server.on('GET', 'comments/home', (_) => jsonReply(body));
      await expectLater(api.fetch(), throwsA(isA<ApiFailure>()));
    });
  });

  for (final limit in [-1, 0, 51]) {
    test('rejects limit $limit before sending', () async {
      await expectLater(api.fetch(limit: limit), throwsA(isA<ApiFailure>()));
      expect(server.requests, isEmpty);
    });
  }
  for (final cursor in ['', 'bad']) {
    test('rejects an invalid cursor "$cursor" before sending', () async {
      await expectLater(api.fetch(cursor: cursor), throwsA(isA<ApiFailure>()));
      expect(server.requests, isEmpty);
    });
  }
  for (final status in [400, 429, 503]) {
    test('preserves the backend message for $status without retry', () async {
      server.on(
        'GET',
        'comments/home',
        (_) => errorReply(status, 'Түр хүлээнэ үү.'),
      );
      await expectLater(
        api.fetch(),
        throwsA(
          isA<ApiFailure>()
              .having(
                (failure) => failure.message,
                'message',
                'Түр хүлээнэ үү.',
              )
              .having((failure) => failure.statusCode, 'status', status),
        ),
      );
      expect(server.requests, hasLength(1));
    });
  }

  test(
    'relative labels use the app clock and the existing Mongolian wording',
    () {
      final now = DateTime.utc(2026, 10, 26, 12);
      expect(commentDateLabel(now, now), 'Дөнгөж сая');
      expect(
        commentDateLabel(now.add(const Duration(minutes: 1)), now),
        'Дөнгөж сая',
      );
      expect(
        commentDateLabel(now.subtract(const Duration(minutes: 5)), now),
        '5 минутын өмнө',
      );
      expect(
        commentDateLabel(now.subtract(const Duration(hours: 2)), now),
        '2 цагийн өмнө',
      );
      expect(
        commentDateLabel(now.subtract(const Duration(days: 2)), now),
        '2 өдрийн өмнө',
      );
      expect(
        commentDateLabel(now.subtract(const Duration(days: 7)), now),
        '2026.10.19',
      );
    },
  );

  test(
    'shows the text as typed: the server escapes < and > when it saves',
    () async {
      server.on(
        'GET',
        'comments/home',
        (_) => successReply({
          'comments': [homeCommentJson(content: 'Сайхан &lt;3 &gt;_&lt;')],
          'nextCursor': null,
        }),
      );

      final page = await api.fetch();

      expect(page.items.single.comment, 'Сайхан <3 >_<');
    },
  );
}
