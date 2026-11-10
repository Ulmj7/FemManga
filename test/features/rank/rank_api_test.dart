import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/core/network/api_client.dart';
import 'package:dollsmanga_mobile_app/core/network/api_failure.dart';
import 'package:dollsmanga_mobile_app/features/rank/data/api_rank_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mobile_auth_harness.dart';

Map<String, dynamic> rankRow(int rank) => {
  'id': 'reader-$rank',
  'name': 'Уншигч $rank',
  'avatar': 'https://img.test/$rank.png',
  'points': rank == 1 ? 123.5 : 50,
  'level': rank == 1 ? 8 : 2,
  'rank': rank,
};

void main() {
  final calls = <RequestOptions>[];
  late Dio client;
  late ApiRankRepository api;
  Object? response;
  int status = 200;
  setUp(() {
    calls.clear();
    status = 200;
    response = {
      'success': true,
      'data': [rankRow(3), rankRow(1)],
    };
    client = createApiDio('https://example.test/api')
      ..httpClientAdapter = AuthAdapter((r) {
        calls.add(r);
        return authReply(response, status: status);
      });
    api = ApiRankRepository(client);
  });
  tearDown(() => client.close(force: true));

  test(
    'ranking parses its success/data envelope and preserves server ranks',
    () async {
      final users = await api.fetchUsers();
      expect(users.map((u) => u.rank), [1, 3]);
      expect(users.first.points, 123.5);
      expect(users.first.level, 8);
      expect(users.first.avatarAsset, 'https://img.test/1.png');
      expect(
        calls.single.uri.toString(),
        'https://example.test/api/ranking?limit=50',
      );
      expect(calls.single.headers.containsKey('Authorization'), isFalse);
    },
  );
  test('limit accepts both documented boundaries', () async {
    await api.fetchUsers(limit: 1);
    await api.fetchUsers(limit: 100);
    expect(calls.map((r) => r.queryParameters['limit']), [1, 100]);
  });
  for (final limit in [0, 101]) {
    test('limit $limit is rejected without HTTP', () async {
      await expectLater(
        api.fetchUsers(limit: limit),
        throwsA(isA<ApiFailure>()),
      );
      expect(calls, isEmpty);
    });
  }
  test('empty live ranking stays empty', () async {
    response = {'success': true, 'data': []};
    expect(await api.fetchUsers(), isEmpty);
  });
  for (final bad in [
    [rankRow(1)],
    {'success': false, 'data': []},
    {
      'success': true,
      'data': [
        {...rankRow(1), 'rank': 0},
      ],
    },
    {
      'success': true,
      'data': [rankRow(1), rankRow(1)],
    },
  ]) {
    test('invalid ranking payload is rejected: $bad', () async {
      response = bad;
      await expectLater(api.fetchUsers(), throwsA(isA<ApiFailure>()));
    });
  }
  test('ranking errors retain server message and status', () async {
    response = {'message': 'Эрэмбийг түр ачаалах боломжгүй.'};
    status = 429;
    await expectLater(
      api.fetchUsers(),
      throwsA(
        isA<ApiFailure>()
            .having(
              (e) => e.message,
              'message',
              'Эрэмбийг түр ачаалах боломжгүй.',
            )
            .having((e) => e.statusCode, 'status', 429),
      ),
    );
  });
}
