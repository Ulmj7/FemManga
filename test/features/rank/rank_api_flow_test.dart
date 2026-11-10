import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/core/network/api_client.dart';
import 'package:dollsmanga_mobile_app/features/rank/application/rank_providers.dart';
import 'package:dollsmanga_mobile_app/features/rank/data/api_rank_repository.dart';
import 'package:dollsmanga_mobile_app/features/rank/presentation/rank_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mobile_auth_harness.dart';
import '../../helpers/pump_dolls_app.dart';

void main() {
  final calls = <RequestOptions>[];
  Object? response;
  int status = 200;
  late Dio client;
  setUp(() {
    calls.clear();
    status = 200;
    response = {
      'success': true,
      'data': [
        for (final rank in [4, 1, 3])
          {
            'id': 'r$rank',
            'name': 'Уншигч $rank',
            'avatar': null,
            'points': rank == 4 ? 99 : 200,
            'level': 2,
            'rank': rank,
          },
      ],
    };
    client = createApiDio('https://example.test/api')
      ..httpClientAdapter = AuthAdapter((r) {
        calls.add(r);
        return authReply(response, status: status);
      });
  });
  tearDown(() => client.close(force: true));
  Future<void> mount(WidgetTester tester) => pumpDollsApp(
    tester,
    initialLocation: '/ranking',
    extraOverrides: [
      rankRepositoryProvider.overrideWithValue(ApiRankRepository(client)),
      rankAccountIdProvider.overrideWithValue('r4'),
    ],
  );

  testWidgets(
    'live ranking uses server IDs, points, ranks and current account',
    (tester) async {
      await mount(tester);
      expect(calls.single.queryParameters, {'limit': 50});
      expect(calls.single.headers.containsKey('Authorization'), isFalse);
      final podium = tester.widget<RankPodium>(find.byType(RankPodium));
      expect(podium.users.map((u) => u.rank), [1, 3]);
      final own = tester.widget<RankOwnCard>(find.byType(RankOwnCard));
      expect(own.user.id, 'r4');
      expect(own.user.points, 99);
      expect(own.user.rank, 4);
      expect(find.text('Hi'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'an empty ranking shows no demo readers or fabricated own points',
    (tester) async {
      response = {'success': true, 'data': []};
      await mount(tester);
      expect(find.text('Эрэмбийн мэдээлэл одоогоор алга.'), findsOneWidget);
      expect(find.byType(RankOwnCard), findsNothing);
      expect(find.byType(RankPodium), findsNothing);
      expect(find.text('Hi'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('ranking displays backend errors and can retry', (tester) async {
    status = 429;
    response = {'message': 'Дараа дахин оролдоно уу.'};
    await mount(tester);
    expect(find.text('Дараа дахин оролдоно уу.'), findsOneWidget);
    expect(find.text('Таны байр энэ жагсаалтад алга.'), findsNothing);
    status = 200;
    response = {'success': true, 'data': []};
    await tester.tap(find.text('Дахин оролдох'));
    await tester.pumpAndSettle();
    expect(find.text('Эрэмбийн мэдээлэл одоогоор алга.'), findsOneWidget);
    expect(calls, hasLength(2));
    await tester.pumpWidget(const SizedBox());
  });
}
