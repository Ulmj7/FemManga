import 'dart:async';

import 'package:dio/dio.dart';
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

  const detailPath = 'series/${CatalogHarness.seriesA}';
  const chapterPath = 'episodes/series/${CatalogHarness.seriesA}';

  for (final field in ['status', 'genres']) {
    test(
      'malformed detail $field cannot replace confirmed cached metadata',
      () async {
        final h = harness();
        final before = await h.repo.fetchDetail(CatalogHarness.seriesA);
        h.repo.retryDetail(CatalogHarness.seriesA);
        var notifications = 0;
        h.repo.addListener(() => notifications++);
        h.handler = (r) => r.path == detailPath
            ? authReply({
                ...CatalogHarness.series(title: 'Unconfirmed detail'),
                field: field == 'status'
                    ? {'id': 'broken-status'}
                    : [
                        {
                          'genre': {'id': 'broken-genre'},
                        },
                      ],
              })
            : h.respond(r);
        await expectLater(
          h.repo.fetchDetail(CatalogHarness.seriesA),
          throwsA(isA<ApiFailure>()),
        );
        expect(notifications, 0);
        expect(
          h.repo.cachedDetail(CatalogHarness.seriesA)?.title,
          before.title,
        );
        expect(
          h.repo.snapshot.find(CatalogHarness.seriesA)?.title,
          before.title,
        );
        expect(
          h.repo
              .cachedDetail(CatalogHarness.seriesA)
              ?.chapters
              .map((c) => c.id),
          before.chapters.map((c) => c.id),
        );
        h.handler = null;
        expect(
          (await h.repo.fetchDetail(CatalogHarness.seriesA)).title,
          before.title,
        );
        expect(h.calls(detailPath), hasLength(3));
      },
    );
  }

  test('guest metadata is a direct object and chapters come only from their own endpoint', () async {
    final h = harness();
    h.handler = (r) => switch (r.path) {
      detailPath => authReply({
        ...CatalogHarness.series(),
        '_count': {'episodes': 999},
        'episodes': [
          CatalogHarness.episode(id: 'embedded-only', n: 999, pages: true),
        ],
      }),
      chapterPath => authReply([
        CatalogHarness.episode(n: 0),
        CatalogHarness.episode(id: CatalogHarness.episodeB, n: 1.5),
        {...CatalogHarness.episode(id: 'deleted'), 'isDeleted': true},
        {...CatalogHarness.episode(id: 'draft'), 'status': 'DRAFT'},
      ]),
      _ => h.respond(r),
    };
    final detail = await h.repo.fetchDetail(CatalogHarness.seriesA);
    expect(detail.chapters.map((c) => c.id), [
      CatalogHarness.episodeA,
      CatalogHarness.episodeB,
    ]);
    expect(detail.chapters.map((c) => c.number), [0, 1.5]);
    expect(
      detail.chapters.every((c) => c.pages.isEmpty && c.requiresAccessCheck),
      isTrue,
    );
    final request = h.calls(detailPath).single;
    expect(request.method, 'GET');
    expect(request.uri.toString(), 'https://example.test/api/$detailPath');
    expect(request.queryParameters, isEmpty);
    expect(request.data, isNull);
    expect(request.headers.containsKey('Authorization'), isFalse);
    expect(h.calls(chapterPath).single.queryParameters, {
      'page': 1,
      'limit': 50,
    });
    expect(
      h.calls(chapterPath).single.headers.containsKey('Authorization'),
      isFalse,
    );
    expect(detail.comments, isEmpty);
    expect(detail.ranking, isNull);
  });

  test('an empty chapter response stays empty regardless of embedded data or count', () async {
    final h = harness();
    h.handler = (r) => switch (r.path) {
      detailPath => authReply({
        ...CatalogHarness.series(),
        '_count': {'episodes': 999},
        'episodes': [CatalogHarness.episode(pages: true)],
      }),
      chapterPath => authReply([]),
      _ => h.respond(r),
    };
    final detail = await h.repo.fetchDetail(CatalogHarness.seriesA);
    expect(detail.chapters, isEmpty);
    expect(h.repo.cachedDetail(detail.id)?.chapters, isEmpty);
  });

  test(
    'a response for a different series is rejected before caching',
    () async {
      final h = harness();
      h.handler = (r) => r.path == detailPath
          ? authReply(CatalogHarness.series(id: CatalogHarness.seriesB))
          : h.respond(r);
      await expectLater(
        h.repo.fetchDetail(CatalogHarness.seriesA),
        throwsA(isA<ApiFailure>()),
      );
      expect(h.repo.cachedDetail(CatalogHarness.seriesA), isNull);
      expect(h.repo.snapshot.manga, isEmpty);
    },
  );

  for (final (name, body) in <(String, Object)>[
    ('wrapped object', {'data': CatalogHarness.series()}),
    ('array', [CatalogHarness.series()]),
  ]) {
    test('a detail $name is an error rather than an empty success', () async {
      final h = harness();
      h.handler = (r) => r.path == detailPath ? authReply(body) : h.respond(r);
      await expectLater(
        h.repo.fetchDetail(CatalogHarness.seriesA),
        throwsA(isA<ApiFailure>()),
      );
      expect(h.repo.snapshot.manga, isEmpty);
    });
  }

  test('concurrent metadata and chapter 401s share one rotation and keep their request shapes', () async {
    final h = harness();
    await h.auth.login();
    h.handler = (r) =>
        [detailPath, chapterPath].contains(r.path) &&
            r.headers['Authorization'] == 'Bearer access-1'
        ? authReply({
            'message': 'Токен хүчингүй байна',
            'code': 'ACCESS_TOKEN_INVALID',
          }, status: 401)
        : h.respond(r);
    final detail = await h.repo.fetchDetail(CatalogHarness.seriesA);
    expect(detail.id, CatalogHarness.seriesA);
    expect(h.auth.calls('auth/mobile/refresh'), hasLength(1));
    for (final path in [detailPath, chapterPath]) {
      final calls = h.calls(path);
      expect(calls.map((r) => r.headers['Authorization']), [
        'Bearer access-1',
        'Bearer access-2',
      ]);
      expect(calls.every((r) => r.method == 'GET' && r.data == null), isTrue);
      expect(
        calls.last.queryParameters,
        path == detailPath ? isEmpty : {'page': 1, 'limit': 50},
      );
    }
  });

  for (final status in [403, 404, 429, 503]) {
    test(
      'detail $status preserves backend text, is not cached and can be requested again',
      () async {
        final h = harness();
        final message = status == 404
            ? 'Series not found'
            : 'Серверийн тайлбарласан алдаа';
        h.handler = (r) => r.path == detailPath
            ? authReply({'message': message}, status: status)
            : h.respond(r);
        await expectLater(
          h.repo.fetchDetail(CatalogHarness.seriesA),
          throwsA(
            isA<ApiFailure>()
                .having((failure) => failure.message, 'message', message)
                .having((failure) => failure.statusCode, 'status', status),
          ),
        );
        expect(h.repo.cachedDetail(CatalogHarness.seriesA), isNull);
        expect(h.calls(detailPath), hasLength(1));
        h.handler = null;
        expect(
          (await h.repo.fetchDetail(CatalogHarness.seriesA)).id,
          CatalogHarness.seriesA,
        );
        expect(h.calls(detailPath), hasLength(2));
      },
    );
  }

  test(
    'a failed chapter request cannot publish a successful metadata-only detail',
    () async {
      final h = harness();
      h.handler = (r) => r.path == chapterPath
          ? authReply({'message': 'Бүлэг ачаалж чадсангүй.'}, status: 503)
          : h.respond(r);
      await expectLater(
        h.repo.fetchDetail(CatalogHarness.seriesA),
        throwsA(
          isA<ApiFailure>().having(
            (e) => e.message,
            'message',
            'Бүлэг ачаалж чадсангүй.',
          ),
        ),
      );
      expect(h.repo.cachedDetail(CatalogHarness.seriesA), isNull);
      expect(h.repo.snapshot.manga, isEmpty);
    },
  );

  test(
    'a delayed previous-session detail cannot restore old metadata or chapters',
    () async {
      final h = harness();
      final sent = Completer<void>(), reply = Completer<ResponseBody>();
      h.handler = (r) {
        if (r.path == detailPath && !sent.isCompleted) {
          sent.complete();
          return reply.future;
        }
        return r.path == detailPath
            ? authReply(CatalogHarness.series(title: 'Шинэ эрхийн дэлгэрэнгүй'))
            : h.respond(r);
      };
      final old = h.repo.fetchDetail(CatalogHarness.seriesA);
      final rejected = expectLater(
        old,
        throwsA(
          isA<ApiFailure>().having((e) => e.code, 'code', 'STALE_CATALOG'),
        ),
      );
      await sent.future;
      h.repo.resetForSession();
      await h.repo.fetchDetail(CatalogHarness.seriesA);
      reply.complete(
        authReply(CatalogHarness.series(title: 'Хуучин эрхийн дэлгэрэнгүй')),
      );
      await rejected;
      expect(
        h.repo.cachedDetail(CatalogHarness.seriesA)?.title,
        'Шинэ эрхийн дэлгэрэнгүй',
      );
      await h.repo.fetchDetail(CatalogHarness.seriesA);
      expect(h.calls(detailPath), hasLength(2));
    },
  );
}
