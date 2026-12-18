import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/core/local_state.dart';
import 'package:dollsmanga_mobile_app/core/tugrik.dart';
import 'package:dollsmanga_mobile_app/features/auth/auth_session.dart';
import 'package:dollsmanga_mobile_app/features/auth/domain/mobile_auth.dart';
import 'package:dollsmanga_mobile_app/features/premium/data/premium_api.dart';
import 'package:dollsmanga_mobile_app/features/premium/presentation/premium_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mobile_auth_harness.dart';
import '../../helpers/pump_dolls_app.dart' show InMemoryStorage;

void main() {
  test('prices use tugrik with grouped digits', () {
    expect(tugrik(5000), '5,000₮');
    expect(tugrik(45000), '45,000₮');
    expect(tugrik(1250000), '1,250,000₮');
    expect(planDuration(6), '6 сар');
    expect(planDuration(12), '1 жил');
  });

  testWidgets('reader sees the plans, requests one and cancels it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final orders = <Map<String, Object?>>[];
    final dio = Dio(BaseOptions(baseUrl: 'http://example.test/api/'))
      ..httpClientAdapter = AuthAdapter((request) {
        switch ((request.method, request.path)) {
          case ('GET', 'premium/plans'):
            return authReply([
              for (final (id, name, months, price) in const [
                ('crescent', 'Хавирган сар', 1, 5000),
                ('half-moon', 'Хагас сар', 3, 13000),
                ('full-moon', 'Тэргэл сар', 6, 25000),
                ('golden-sun', 'Алтан нар', 12, 45000),
              ])
                {
                  'id': id,
                  'name': name,
                  'months': months,
                  'price': price,
                  'currency': 'MNT',
                },
            ]);
          case ('GET', 'premium/orders'):
            return authReply(orders);
          case ('GET', 'user/reading-access'):
            return authReply({
              'status': 'none',
              'from': null,
              'until': null,
              'daysLeft': null,
              'freeChapters': 3,
            });
          case ('POST', 'premium/orders'):
            expect(request.data, {'planId': 'full-moon'});
            final order = {
              'id': 'order',
              'planId': 'full-moon',
              'planName': 'Тэргэл сар',
              'months': 6,
              'price': 25000,
              'status': 'pending',
              'accessFrom': null,
              'accessUntil': null,
            };
            orders.add(order);
            return authReply(order, status: 201);
          case ('DELETE', 'premium/orders/order'):
            orders.single['status'] = 'cancelled';
            return authReply(null, status: 204);
          default:
            throw StateError('Unexpected ${request.method} ${request.path}');
        }
      });
    addTearDown(dio.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authSessionProvider.overrideWithValue(
            _ReaderSession(LocalState(InMemoryStorage())),
          ),
          premiumApiProvider.overrideWithValue(
            PremiumApi(signedIn: dio, public: dio),
          ),
        ],
        child: const MaterialApp(home: PremiumScreen()),
      ),
    );
    await tester.pumpAndSettle();

    for (final text in [
      'Хавирган сар',
      '5,000₮',
      '13,000₮',
      '25,000₮',
      '45,000₮',
      '1 жил · сард 3,750₮',
      '25% хэмнэлт',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.text('Хамгийн ашигтай'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('premium-plan-golden-sun')),
        matching: find.text('Хамгийн ашигтай'),
      ),
      findsOneWidget,
    );

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(
      find.descendant(
        of: find.byKey(const ValueKey('premium-plan-full-moon')),
        matching: find.text('Худалдаж авах'),
      ),
    );
    expect(find.text('6 сарын Premium эрх · 25,000₮'), findsOneWidget);
    await tap(find.text('Хүсэлт илгээх'));
    expect(orders, hasLength(1));
    expect(find.text('Хүсэлт хүлээгдэж байна'), findsOneWidget);
    expect(find.text('Хүлээгдэж байна'), findsOneWidget);
    final buttons = tester.widgetList<ButtonStyleButton>(
      find.descendant(
        of: find.byKey(const ValueKey('premium-plan-crescent')),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
      ),
    );
    expect(buttons.single.onPressed, isNull);

    await tap(find.text('Хүсэлт цуцлах'));
    expect(orders.single['status'], 'cancelled');
    expect(find.text('Хүсэлт хүлээгдэж байна'), findsNothing);
    expect(find.text('Худалдаж авах'), findsNWidgets(4));
  });
}

class _ReaderSession extends AuthSession {
  _ReaderSession(super.store);

  @override
  AuthUser get user => AuthUser(
    id: 'reader',
    email: 'reader@example.test',
    name: 'Reader',
    role: 'USER',
    createdAt: DateTime.utc(2026),
  );
}
