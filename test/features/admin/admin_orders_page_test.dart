import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/features/admin/admin_api.dart';
import 'package:dollsmanga_mobile_app/features/admin/admin_orders_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mobile_auth_harness.dart';

void main() {
  testWidgets('admin approves one request with a month and rejects another', (
    tester,
  ) async {
    final now = DateTime.now().toUtc().add(const Duration(hours: 8));
    final month = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    final orders = {
      for (final (id, plan, months, price) in const [
        ('full', 'Тэргэл сар', 6, 25000),
        ('sun', 'Алтан нар', 12, 45000),
      ])
        id: <String, Object?>{
          'id': id,
          'planId': id,
          'planName': plan,
          'months': months,
          'price': price,
          'status': 'pending',
          'createdAt': '2026-12-19T03:00:00+00:00',
          'decidedAt': null,
          'accessFrom': null,
          'accessUntil': null,
          'user': {
            'id': 'reader-$id',
            'name': 'Reader $id',
            'email': '$id@example.test',
          },
        },
    };
    List<Map<String, Object?>> waiting() => [
      for (final order in orders.values)
        if (order['status'] == 'pending') order,
    ];

    final dio = Dio(BaseOptions(baseUrl: 'http://example.test/api/'))
      ..httpClientAdapter = AuthAdapter((request) {
        switch ((request.method, request.path)) {
          case ('GET', 'admin/premium-orders'):
            return authReply({
              'pendingCount': waiting().length,
              'orders': waiting(),
            });
          case ('GET', 'admin/users/reader-full'):
            return authReply({
              'id': 'reader-full',
              'name': 'Reader full',
              'email': 'full@example.test',
              'role': 'USER',
              'createdAt': '2026-12-01T00:00:00+00:00',
              'access': {'status': 'none'},
              'passes': [],
            });
          case ('POST', 'admin/premium-orders/full/approve'):
            expect(request.data, {'startMonth': month});
            orders['full']!['status'] = 'approved';
            return authReply(orders['full']);
          case ('POST', 'admin/premium-orders/sun/reject'):
            orders['sun']!['status'] = 'rejected';
            return authReply(orders['sun']);
          default:
            throw StateError('Unexpected ${request.method} ${request.path}');
        }
      });
    addTearDown(dio.close);

    await tester.pumpWidget(
      MaterialApp(
        home: AdminOrdersPage(api: AdminApi(dio), accountId: 'admin'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Waiting (2)'), findsOneWidget);
    expect(find.text('Тэргэл сар · 6 months · 25,000₮'), findsOneWidget);

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Approve').first);
    expect(find.text('Approve Тэргэл сар'), findsOneWidget);
    expect(find.text('6 months'), findsOneWidget);
    await tap(find.widgetWithText(FilledButton, 'Approve').last);
    expect(orders['full']!['status'], 'approved');
    expect(find.text('Waiting (1)'), findsOneWidget);

    await tap(find.text('Reject'));
    await tap(find.widgetWithText(FilledButton, 'Reject'));
    expect(orders['sun']!['status'], 'rejected');
    expect(find.text('No requests are waiting'), findsOneWidget);
  });
}
