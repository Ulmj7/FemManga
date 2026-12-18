import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/features/admin/admin_api.dart';
import 'package:dollsmanga_mobile_app/features/admin/admin_users_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mobile_auth_harness.dart';

void main() {
  testWidgets('admin searches users, grants months and removes them', (
    tester,
  ) async {
    final now = DateTime.now().toUtc().add(const Duration(hours: 8));
    final month = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    final lastDay = DateTime(
      now.year,
      now.month + 3,
      0,
    ).toIso8601String().split('T').first;
    final queries = <Object?>[];
    Map<String, Object?>? period;
    Map<String, Object?> user() => {
      'id': 'reader',
      'name': 'Bold',
      'email': 'bold@example.test',
      'role': 'USER',
      'createdAt': '2026-12-01T00:00:00+00:00',
      'access': period == null
          ? {'status': 'none', 'from': null, 'until': null, 'daysLeft': null}
          : {
              'status': 'active',
              'from': period!['from'],
              'until': period!['until'],
              'daysLeft': 70,
            },
    };
    Map<String, Object?> detail() => {
      ...user(),
      'passes': [?period],
    };

    final dio = Dio(BaseOptions(baseUrl: 'http://example.test/api/'))
      ..httpClientAdapter = AuthAdapter((request) {
        switch ((request.method, request.path)) {
          case ('GET', 'admin/users'):
            queries.add(request.queryParameters['q']);
            return authReply({
              'total': 1,
              'users': [user()],
            });
          case ('GET', 'admin/users/reader'):
            return authReply(detail());
          case ('POST', 'admin/users/reader/passes'):
            final body = request.data as Map<String, Object?>;
            expect(body, {'startMonth': month, 'months': 3});
            period = {
              'id': 'pass',
              'startMonth': month,
              'months': 3,
              'from': '$month-01',
              'until': lastDay,
              'status': 'active',
              'createdAt': '2026-12-19T00:00:00+00:00',
            };
            return authReply(detail(), status: 201);
          case ('DELETE', 'admin/users/reader/passes/pass'):
            period = null;
            return authReply(null, status: 204);
          default:
            throw StateError('Unexpected ${request.method} ${request.path}');
        }
      });
    addTearDown(dio.close);

    await tester.pumpWidget(
      MaterialApp(
        home: AdminUsersPage(api: AdminApi(dio), accountId: 'admin'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Free chapters only'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'bold');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(queries, [null, 'bold']);

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Bold'));
    expect(find.text('No access periods yet'), findsOneWidget);

    await tap(find.text('Grant access'));
    await tap(find.byTooltip('More months'));
    await tap(find.byTooltip('More months'));
    expect(find.text('Access from $month-01 to $lastDay'), findsOneWidget);
    await tap(find.text('Grant'));
    expect(period?['months'], 3);
    expect(find.text('$month-01 – $lastDay'), findsOneWidget);
    expect(
      find.textContaining('Reading access until $lastDay'),
      findsOneWidget,
    );

    await tap(find.byTooltip('Remove access period'));
    await tap(find.text('Remove'));
    expect(period, isNull);
    expect(find.text('No access periods yet'), findsOneWidget);

    await tap(find.byTooltip('Back'));
    expect(queries, [null, 'bold', 'bold']);
  });
}
