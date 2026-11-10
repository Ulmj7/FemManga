import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/core/network/api_client.dart';
import 'package:dollsmanga_mobile_app/core/network/api_failure.dart';
import 'package:dollsmanga_mobile_app/features/home/data/api_trending_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mobile_auth_harness.dart';

const _seriesA = '11111111-1111-4111-8111-111111111111';
const _seriesB = '22222222-2222-4222-8222-222222222222';
const _seriesC = '33333333-3333-4333-8333-333333333333';
const _unreadable = 'Серверийн хариуг уншиж чадсангүй.';

/// A row as api-dev sends it: the whole series record plus `rank` and
/// `periodViews`. Home reads only `id`, `title` and `thumbnail`.
Map<String, dynamic> _row(
  String id, {
  int rank = 1,
  Object? title = 'Сарны манга',
  Object? thumbnail = 'https://img.test/a.jpg',
}) => {
  'id': id,
  'title': title,
  'description': '',
  'thumbnail': thumbnail,
  'banner': 'https://img.test/banner.jpg',
  'heroImageMode': 'CHARACTER',
  'status': {'id': 'status-ongoing', 'name': 'Үргэлжилж буй'},
  'publishStatus': 'PUBLISHED',
  'isAdult': false,
  'views': 7,
  'episodes': [
    {'id': 'episode-1', 'number': 12, 'status': 'PUBLISHED'},
  ],
  'genres': [
    {
      'seriesId': id,
      'genre': {'id': 'genre-1', 'name': 'test', 'slug': 'test'},
    },
  ],
  'rank': rank,
  'periodViews': 4,
};

Map<String, dynamic> _body([List<Object?>? items]) {
  final rows = items ?? [_row(_seriesA)];
  return {
    'period': '7d',
    'windowStart': '2026-10-18T18:11:12.165Z',
    'windowEnd': '2026-10-25T18:11:12.165Z',
    'generatedAt': '2026-10-25T18:11:12.165Z',
    'items': rows,
    'total': rows.length,
    'page': 1,
    'limit': 10,
    'totalPages': rows.isEmpty ? 0 : 1,
  };
}

void main() {
  final calls = <RequestOptions>[];
  late Dio client;
  late ApiTrendingRepository api;
  late ResponseBody Function(RequestOptions) reply;

  setUp(() {
    calls.clear();
    reply = (_) => authReply(_body());
    client = createApiDio('https://example.test/api')
      ..httpClientAdapter = AuthAdapter((request) {
        calls.add(request);
        return reply(request);
      });
    api = ApiTrendingRepository(client);
  });
  tearDown(() => client.close(force: true));

  test('asks for the preview with no query and no credentials', () async {
    await api.week();
    expect(calls.single.method, 'GET');
    // The server ignores every query parameter, so none is sent.
    expect(
      calls.single.uri.toString(),
      'https://example.test/api/series/trending',
    );
    expect(calls.single.headers.containsKey('Authorization'), isFalse);
  });

  test('reads the live row shape and keeps the server order', () async {
    reply = (_) => authReply(
      _body([
        _row(_seriesB, title: 'Бета', thumbnail: 'https://img.test/b.jpg'),
        _row(_seriesA, rank: 2),
        _row(_seriesC, rank: 3, title: 'Гамма', thumbnail: null),
      ]),
    );
    final week = await api.week();
    expect(week.map((e) => e.id), [_seriesB, _seriesA, _seriesC]);
    expect(week.map((e) => e.title), ['Бета', 'Сарны манга', 'Гамма']);
    expect(week.map((e) => e.coverPath), [
      'https://img.test/b.jpg',
      'https://img.test/a.jpg',
      '',
    ]);
  });

  test('the array order wins over rank, as Home numbers by position', () async {
    reply = (_) =>
        authReply(_body([_row(_seriesA, rank: 2), _row(_seriesB, rank: 1)]));
    expect((await api.week()).map((e) => e.id), [_seriesA, _seriesB]);
  });

  test('a week with no views is an empty list', () async {
    reply = (_) => authReply(_body([]));
    expect(await api.week(), isEmpty);
  });

  test('a row Home cannot show is dropped, not the week', () async {
    reply = (_) => authReply(
      _body([
        _row(_seriesA),
        'not an object',
        <String, dynamic>{},
        _row(' '),
        {..._row(_seriesB), 'id': 5},
        {..._row(_seriesB), 'id': null},
        _row(_seriesB, title: null),
        _row(_seriesB, title: '  '),
        _row(_seriesC, rank: 2),
      ]),
    );
    expect((await api.week()).map((e) => e.id), [_seriesA, _seriesC]);
  });

  test('an unusable thumbnail leaves the row with an empty cover', () async {
    final thumbnails = <Object?>[
      null,
      '',
      '   ',
      '/uploads/c.jpg',
      'ftp://img.test/d.jpg',
      'https:///e.jpg',
      7,
      'http://img.test/g.jpg',
    ];
    reply = (_) => authReply(
      _body([
        for (final (index, thumbnail) in thumbnails.indexed)
          _row('row-$index', thumbnail: thumbnail),
      ]),
    );
    final week = await api.week();
    expect(week, hasLength(thumbnails.length));
    expect(week.map((e) => e.coverPath), [
      for (var i = 0; i < thumbnails.length - 1; i++) '',
      'http://img.test/g.jpg',
    ]);
  });

  group('a body that is not the documented one is rejected', () {
    Map<String, dynamic> shifted(void Function(Map<String, dynamic>) edit) {
      final body = _body();
      edit(body);
      return body;
    }

    final cases = <String, Object?>{
      'a list': <Object?>[],
      'a string': 'text',
      'no period': shifted((b) => b.remove('period')),
      // Home labels the list weekly; a 30-day list would be a lie.
      'a monthly period': shifted((b) => b['period'] = '30d'),
      'a period that is a number': shifted((b) => b['period'] = 7),
      'no items': shifted((b) => b.remove('items')),
      'null items': shifted((b) => b['items'] = null),
      'items that are an object': shifted((b) => b['items'] = {}),
    };
    cases.forEach((name, bad) {
      test(name, () async {
        reply = (_) => authReply(bad);
        await expectLater(
          api.week(),
          throwsA(
            isA<ApiFailure>().having((e) => e.message, 'message', _unreadable),
          ),
        );
      });
    });

    test('an HTML page answered with 200, like a captive portal', () async {
      reply = (_) => ResponseBody.fromString(
        '<!DOCTYPE html><title>Sign in to Wi-Fi</title>',
        200,
        headers: {
          Headers.contentTypeHeader: ['text/html; charset=utf-8'],
        },
      );
      await expectLater(
        api.week(),
        throwsA(
          isA<ApiFailure>().having((e) => e.message, 'message', _unreadable),
        ),
      );
    });
  });

  group('failures keep the status and the server text', () {
    test('429 is rate limited and keeps Retry-After', () async {
      reply = (_) => ResponseBody.fromString(
        jsonEncode({
          'status': 'error',
          'message': 'Хэт олон хүсэлт',
          'code': 'RATE_LIMITED',
        }),
        429,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
          'retry-after': ['30'],
        },
      );
      await expectLater(
        api.week(),
        throwsA(
          isA<ApiFailure>()
              .having((e) => e.isRateLimited, 'rate limited', isTrue)
              .having(
                (e) => e.retryAfter,
                'retry after',
                const Duration(seconds: 30),
              )
              .having((e) => e.message, 'message', 'Хэт олон хүсэлт'),
        ),
      );
    });

    test('a 429 without a body uses the common wording', () async {
      reply = (_) => authReply(null, status: 429);
      await expectLater(
        api.week(),
        throwsA(
          isA<ApiFailure>().having(
            (e) => e.message,
            'message',
            ApiMessages.content.rateLimited,
          ),
        ),
      );
    });

    test('a 503 keeps its status', () async {
      reply = (_) => authReply({
        'status': 'error',
        'message': 'Үйлчилгээ түр ажиллахгүй байна',
        'code': 'SERVICE_UNAVAILABLE',
      }, status: 503);
      await expectLater(
        api.week(),
        throwsA(
          isA<ApiFailure>()
              .having((e) => e.statusCode, 'status', 503)
              .having((e) => e.code, 'code', 'SERVICE_UNAVAILABLE'),
        ),
      );
    });

    test('another 2xx is not guessed at', () async {
      reply = (_) => authReply(null, status: 204);
      await expectLater(
        api.week(),
        throwsA(
          isA<ApiFailure>().having((e) => e.message, 'message', _unreadable),
        ),
      );
    });

    test('no connection is an unknown outcome with the common wording', () {
      reply = (request) => throw DioException(
        requestOptions: request,
        type: DioExceptionType.connectionError,
      );
      return expectLater(
        api.week(),
        throwsA(
          isA<ApiFailure>()
              .having((e) => e.outcomeUnknown, 'unknown outcome', isTrue)
              .having((e) => e.message, 'message', ApiMessages.content.generic),
        ),
      );
    });
  });
}
