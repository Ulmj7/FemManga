import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/core/network/api_client.dart';
import 'package:dollsmanga_mobile_app/core/network/api_failure.dart';
import 'package:dollsmanga_mobile_app/features/calendar/data/api_schedule_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mobile_auth_harness.dart';

const _seriesA = '11111111-1111-4111-8111-111111111111';
const _seriesB = '22222222-2222-4222-8222-222222222222';
const _unreadable = 'Серверийн хариуг уншиж чадсангүй.';

Map<String, dynamic> _row({
  String id = 'row-1',
  Object? description = '15–17-р бүлэг',
  Object? series,
}) => {'id': id, 'description': description, 'series': series ?? _series()};

Map<String, dynamic> _series({
  String id = _seriesA,
  Object? title = 'Сарны манга',
  Object? thumbnail = 'https://img.test/a.jpg',
  Object? isAdult = false,
  Object? isAvailable = true,
}) => {
  'id': id,
  'title': title,
  'thumbnail': thumbnail,
  'isAdult': isAdult,
  'isAvailable': isAvailable,
};

String _date(int offset, {int month = 10, int day = 25}) =>
    DateTime.utc(2026, month, day + offset).toIso8601String().substring(0, 10);

/// What the server sends: [days] consecutive dates from 2026-10-25, with
/// [items] by day index.
Map<String, dynamic> _body({
  int days = 7,
  Map<int, List<Object?>> items = const {},
}) => {
  'timezone': 'Asia/Ulaanbaatar',
  'from': _date(0),
  'to': _date(days - 1),
  'days': <Object?>[
    for (var i = 0; i < days; i++) {'date': _date(i), 'items': items[i] ?? []},
  ],
};

void main() {
  final calls = <RequestOptions>[];
  late Dio client;
  late ApiScheduleRepository api;
  late ResponseBody Function(RequestOptions) reply;

  setUp(() {
    calls.clear();
    reply = (_) => authReply(_body());
    client = createApiDio('https://example.test/api')
      ..httpClientAdapter = AuthAdapter((request) {
        calls.add(request);
        return reply(request);
      });
    api = ApiScheduleRepository(client);
  });
  tearDown(() => client.close(force: true));

  test(
    'asks for the schedule with an explicit days and no credentials',
    () async {
      await api.fetch();
      expect(calls.single.method, 'GET');
      expect(
        calls.single.uri.toString(),
        'https://example.test/api/schedule?days=7',
      );
      expect(calls.single.headers.containsKey('Authorization'), isFalse);
    },
  );

  test('days accepts both documented boundaries', () async {
    reply = (request) => authReply(
      _body(days: int.parse(request.queryParameters['days'].toString())),
    );
    expect(await api.fetch(days: 7), hasLength(7));
    expect(await api.fetch(days: 30), hasLength(30));
    expect(calls.map((r) => r.queryParameters['days']), [7, 30]);
  });

  for (final days in [-1, 0, 6, 31]) {
    test('days $days is rejected without HTTP', () async {
      await expectLater(api.fetch(days: days), throwsA(isA<ApiFailure>()));
      expect(calls, isEmpty);
    });
  }

  test('parses days as calendar dates and keeps the server order', () async {
    reply = (_) => authReply(
      _body(
        items: {
          0: [
            _row(
              id: 'row-b',
              description: ' 3-р бүлэг ',
              series: _series(
                id: _seriesB,
                title: 'Бета',
                isAdult: true,
                isAvailable: false,
              ),
            ),
            _row(id: 'row-a'),
          ],
          6: [_row(id: 'row-c')],
        },
      ),
    );
    final days = await api.fetch();
    // Midnight UTC, so a device in any time zone reads the same date.
    expect(days.first.date, DateTime.utc(2026, 10, 25));
    expect(days.first.date.isUtc, isTrue);
    expect(days.first.date.weekday, DateTime.sunday);
    expect(days.last.date, DateTime.utc(2026, 10, 31));
    expect([for (final d in days) d.items.length], [2, 0, 0, 0, 0, 0, 1]);
    // `sortOrder` is not in the response; the order must be left alone.
    final first = days.first.items;
    expect(first.map((i) => i.id), ['row-b', 'row-a']);
    expect(first.first.description, '3-р бүлэг');
    expect(first.first.series.id, _seriesB);
    expect(first.first.series.title, 'Бета');
    expect(first.first.series.isAdult, isTrue);
    expect(first.first.series.isAvailable, isFalse);
    expect(first.last.series.thumbnail, 'https://img.test/a.jpg');
    expect(first.last.series.isAvailable, isTrue);
  });

  test('crosses a month end', () async {
    reply = (_) => authReply({
      'timezone': 'Asia/Ulaanbaatar',
      'from': '2026-10-30',
      'to': '2026-11-05',
      'days': [
        for (final d in [
          '2026-10-30',
          '2026-10-31',
          '2026-11-01',
          '2026-11-02',
          '2026-11-03',
          '2026-11-04',
          '2026-11-05',
        ])
          {'date': d, 'items': []},
      ],
    });
    expect((await api.fetch()).map((d) => d.date.day), [30, 31, 1, 2, 3, 4, 5]);
  });

  test('a series may appear on several days and several times a day', () async {
    reply = (_) => authReply(
      _body(
        items: {
          0: [_row(id: 'row-1'), _row(id: 'row-2', description: '16-р бүлэг')],
          3: [_row(id: 'row-3')],
        },
      ),
    );
    final days = await api.fetch();
    expect(days[0].items.map((i) => i.series.id), [_seriesA, _seriesA]);
    expect(days[3].items.single.series.id, _seriesA);
    expect({
      for (final d in days)
        for (final i in d.items) i.id,
    }, hasLength(3));
  });

  test('a row the screen cannot show is dropped, not the schedule', () async {
    reply = (_) => authReply(
      _body(
        items: {
          0: [
            _row(id: 'kept'),
            'not an object',
            _row(id: ' '),
            {'id': 'no-series'},
            _row(id: 'series-text', series: 'text'),
            _row(id: 'no-title', series: _series(title: null)),
            _row(
              id: 'blank-title',
              series: _series(title: '  '),
            ),
            _row(
              id: 'adult-text',
              series: _series(isAdult: 'false'),
            ),
            _row(id: 'available-null', series: _series(isAvailable: null)),
            _row(id: 'no-series-id', series: {..._series(), 'id': null}),
          ],
        },
      ),
    );
    final items = (await api.fetch()).first.items;
    expect(items.map((i) => i.id), ['kept']);
  });

  test('cosmetic fields are optional', () async {
    reply = (_) => authReply(
      _body(
        items: {
          0: [
            _row(id: 'a', description: null, series: _series(thumbnail: null)),
            _row(
              id: 'b',
              description: '   ',
              series: _series(thumbnail: ''),
            ),
            _row(
              id: 'c',
              description: 5,
              series: _series(thumbnail: '/uploads/c.jpg'),
            ),
            _row(
              id: 'd',
              series: _series(thumbnail: 'ftp://img.test/d.jpg'),
            ),
            _row(
              id: 'e',
              series: _series(thumbnail: 'https:///e.jpg'),
            ),
            _row(id: 'f', series: _series(thumbnail: 7)),
            _row(
              id: 'g',
              series: _series(thumbnail: 'http://img.test/g.jpg'),
            ),
          ],
        },
      ),
    );
    final items = (await api.fetch()).first.items;
    expect(items.map((i) => i.id), ['a', 'b', 'c', 'd', 'e', 'f', 'g']);
    expect(items.map((i) => i.description), [
      null,
      null,
      null,
      '15–17-р бүлэг',
      '15–17-р бүлэг',
      '15–17-р бүлэг',
      '15–17-р бүлэг',
    ]);
    expect(items.map((i) => i.series.thumbnail), [
      null,
      null,
      null,
      null,
      null,
      null,
      'http://img.test/g.jpg',
    ]);
  });

  group('an envelope that is not the documented one is rejected', () {
    Map<String, dynamic> shifted(void Function(Map<String, dynamic>) edit) {
      final body = _body();
      edit(body);
      return body;
    }

    final cases = <String, Object?>{
      'a list': <Object?>[],
      'no days': shifted((b) => b.remove('days')),
      'days not a list': shifted((b) => b['days'] = {}),
      'six days for seven': _body(days: 6),
      'eight days for seven': _body(days: 8),
      'a skipped date': shifted(
        (b) => (b['days'] as List)[3] = {'date': _date(4), 'items': []},
      ),
      'a repeated date': shifted(
        (b) => (b['days'] as List)[1] = {'date': _date(0), 'items': []},
      ),
      'descending dates': shifted((b) {
        b['days'] = (b['days'] as List).reversed.toList();
      }),
      'a last day that is not to': shifted((b) => b['to'] = _date(7)),
      'a first day that is not from': shifted((b) => b['from'] = _date(1)),
      'no from': shifted((b) => b.remove('from')),
      'a day that is not an object': shifted(
        (b) => (b['days'] as List)[0] = 'x',
      ),
      'items that are not a list': shifted(
        (b) => (b['days'] as List)[0] = {'date': _date(0), 'items': {}},
      ),
      'a missing items': shifted(
        (b) => (b['days'] as List)[0] = {'date': _date(0)},
      ),
      'a date without zero padding': shifted((b) => b['from'] = '2026-10-5'),
      'a date without dashes': shifted((b) => b['from'] = '20261025'),
      'a date with a time': shifted((b) => b['from'] = '2026-10-25T00:00:00Z'),
      'a date that does not exist': shifted((b) => b['from'] = '2026-02-31'),
      'a date that is a number': shifted((b) => b['from'] = 20261025),
    };
    cases.forEach((name, bad) {
      test(name, () async {
        reply = (_) => authReply(bad);
        await expectLater(
          api.fetch(),
          throwsA(
            isA<ApiFailure>().having((e) => e.message, 'message', _unreadable),
          ),
        );
      });
    });
  });

  group('failures keep the status and the server text', () {
    test('400 carries the validation code and issues', () async {
      reply = (_) => authReply({
        'status': 'error',
        'message': 'Оруулсан мэдээллийг шалгана уу',
        'code': 'VALIDATION_ERROR',
        'details': {
          'issues': [
            {
              'path': ['days'],
              'message': 'Too small: expected number to be >=7',
            },
          ],
        },
      }, status: 400);
      await expectLater(
        api.fetch(),
        throwsA(
          isA<ApiFailure>()
              .having((e) => e.statusCode, 'status', 400)
              .having((e) => e.code, 'code', 'VALIDATION_ERROR')
              .having(
                (e) => e.message,
                'message',
                'Оруулсан мэдээллийг шалгана уу',
              )
              .having((e) => (e.details['issues'] as List).length, 'issues', 1),
        ),
      );
    });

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
        api.fetch(),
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

    test('a 429 without a body uses the schedule wording', () async {
      reply = (_) => authReply(null, status: 429);
      await expectLater(
        api.fetch(),
        throwsA(
          isA<ApiFailure>().having(
            (e) => e.message,
            'message',
            ApiMessages.schedule.rateLimited,
          ),
        ),
      );
    });

    test('an HTML 404 from a server without the route says the schedule is missing', () async {
      reply = (_) => ResponseBody.fromString(
        '<!DOCTYPE html><pre>Cannot GET /api/schedule</pre>',
        404,
        headers: {
          Headers.contentTypeHeader: ['text/html; charset=utf-8'],
        },
      );
      await expectLater(
        api.fetch(),
        throwsA(
          isA<ApiFailure>()
              .having((e) => e.statusCode, 'status', 404)
              .having((e) => e.message, 'message', 'Хуваарь олдсонгүй.'),
        ),
      );
    });

    test('a 304 is an error: the app never sends validators', () async {
      reply = (_) => ResponseBody.fromString('', 304);
      await expectLater(
        api.fetch(),
        throwsA(isA<ApiFailure>().having((e) => e.statusCode, 'status', 304)),
      );
    });

    test('another 2xx is not guessed at', () async {
      reply = (_) => authReply(null, status: 204);
      await expectLater(
        api.fetch(),
        throwsA(
          isA<ApiFailure>().having((e) => e.message, 'message', _unreadable),
        ),
      );
    });

    test(
      'no connection is an unknown outcome with the schedule wording',
      () async {
        reply = (request) => throw DioException(
          requestOptions: request,
          type: DioExceptionType.connectionError,
        );
        await expectLater(
          api.fetch(),
          throwsA(
            isA<ApiFailure>()
                .having((e) => e.outcomeUnknown, 'unknown outcome', isTrue)
                .having(
                  (e) => e.message,
                  'message',
                  ApiMessages.schedule.generic,
                ),
          ),
        );
      },
    );
  });
}
