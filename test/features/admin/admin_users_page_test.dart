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

  testWidgets(
    'admin approves an adult only after confirming, and can undo it',
    (tester) async {
      final requests = <Object?>[];
      var adult = false;
      Map<String, Object?> user(String id, String role) => {
        'id': id,
        'name': id == 'reader' ? 'Saraa' : 'Owner',
        'email': '$id@example.test',
        'role': role,
        'createdAt': '2026-12-01T00:00:00+00:00',
        'adult': role == 'ADMIN' || adult,
        'access': {
          'status': 'none',
          'from': null,
          'until': null,
          'daysLeft': null,
        },
      };
      final dio = Dio(BaseOptions(baseUrl: 'http://example.test/api/'))
        ..httpClientAdapter = AuthAdapter((request) {
          switch ((request.method, request.path)) {
            case ('GET', 'admin/users'):
              return authReply({
                'total': 2,
                'users': [user('reader', 'USER'), user('owner', 'ADMIN')],
              });
            case ('GET', 'admin/users/reader'):
              return authReply({...user('reader', 'USER'), 'passes': []});
            case ('GET', 'admin/users/owner'):
              return authReply({...user('owner', 'ADMIN'), 'passes': []});
            case ('PUT', 'admin/users/reader/adult'):
              requests.add(request.data);
              adult = (request.data as Map)['adult'] as bool;
              return authReply({...user('reader', 'USER'), 'passes': []});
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
      expect(find.textContaining('18+ approved'), findsNothing);

      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      SwitchListTile adultSwitch() => tester.widget<SwitchListTile>(
        find.byKey(const ValueKey('admin-user-adult')),
      );

      await tap(find.text('Saraa'));
      expect(adultSwitch().value, isFalse);
      expect(find.textContaining('Treated as a child'), findsOneWidget);

      await tap(find.byKey(const ValueKey('admin-user-adult')));
      expect(find.text('Approve Saraa as an adult?'), findsOneWidget);
      await tap(find.text('Cancel'));
      expect(requests, isEmpty);
      expect(adultSwitch().value, isFalse);

      await tap(find.byKey(const ValueKey('admin-user-adult')));
      await tap(find.byKey(const ValueKey('admin-user-adult-confirm')));
      expect(requests, [
        {'adult': true},
      ]);
      expect(adultSwitch().value, isTrue);
      expect(find.text('Can find and read 18+ manhwa.'), findsOneWidget);

      // Withdrawing approval needs no confirmation.
      await tap(find.byKey(const ValueKey('admin-user-adult')));
      expect(requests.last, {'adult': false});
      expect(adultSwitch().value, isFalse);

      await tap(find.byKey(const ValueKey('admin-user-adult')));
      await tap(find.byKey(const ValueKey('admin-user-adult-confirm')));
      await tap(find.byTooltip('Back'));
      expect(find.textContaining('18+ approved'), findsOneWidget);

      await tap(find.text('Owner'));
      expect(adultSwitch().value, isTrue);
      expect(adultSwitch().onChanged, isNull);
      expect(
        find.text('Administrators always see 18+ manhwa.'),
        findsOneWidget,
      );
    },
  );

  for (final approve in [false, true]) {
    testWidgets('admin reviews a pending request (approve: $approve)', (
      tester,
    ) async {
      var status = 'pending';
      var filtered = false;
      Map<String, Object?> user() => {
        'id': 'reader',
        'name': 'Saraa',
        'email': 'reader@example.test',
        'role': 'USER',
        'adult': status == 'approved',
        'adultRequest': {
          'id': 'current-request',
          'status': status,
          'requestedAt': '2026-12-19T00:00:00+00:00',
        },
        'createdAt': '2026-12-01T00:00:00+00:00',
        'access': {'status': 'none'},
      };
      final dio = Dio(BaseOptions(baseUrl: 'http://example.test/api/'))
        ..httpClientAdapter = AuthAdapter((request) {
          switch ((request.method, request.path)) {
            case ('GET', 'admin/users'):
              filtered = request.queryParameters['pendingAdult'] == true;
              final shown = !filtered || status == 'pending';
              return authReply({
                'total': shown ? 1 : 0,
                'users': [if (shown) user()],
              });
            case ('GET', 'admin/users/reader'):
              return authReply({...user(), 'passes': []});
            case ('PUT', 'admin/users/reader/adult'):
              expect(request.data, {
                'adult': approve,
                'requestId': 'current-request',
              });
              status = approve ? 'approved' : 'declined';
              return authReply({...user(), 'passes': []});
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

      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.text('18+ requests'));
      expect(filtered, isTrue);
      expect(find.text('1 pending request'), findsOneWidget);
      await tap(find.text('Saraa'));
      expect(find.text('18+ verification requested'), findsOneWidget);
      if (approve) {
        await tap(find.byKey(const ValueKey('admin-approve-adult-request')));
        await tap(find.byKey(const ValueKey('admin-user-adult-confirm')));
        expect(find.text('Can find and read 18+ manhwa.'), findsOneWidget);
      } else {
        await tap(find.byKey(const ValueKey('admin-decline-adult-request')));
        expect(
          find.text('The 18+ verification request was declined.'),
          findsOneWidget,
        );
      }
      await tap(find.byTooltip('Back'));
      expect(find.text('No pending 18+ requests'), findsOneWidget);
    });
  }
}
