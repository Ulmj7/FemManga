import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/network/api_json.dart';

/// Set by `bootstrap.dart` when the Novelle server sells plans.
final premiumApiProvider = Provider<PremiumApi?>((ref) => null);

typedef PremiumPlan = ({String id, String name, int months, int price});
typedef PremiumOrder = ({
  String id,
  String planId,
  String planName,
  int months,
  int price,
  String status,
  String? accessFrom,
  String? accessUntil,
});
typedef PremiumAccess = ({
  String status,
  String? from,
  String? until,
  int? daysLeft,
});

PremiumOrder _order(Map<String, dynamic> row) => (
  id: apiString(row, 'id'),
  planId: apiString(row, 'planId'),
  planName: apiString(row, 'planName'),
  months: apiInt(row, 'months', minimum: 1),
  price: apiInt(row, 'price'),
  status: apiString(row, 'status'),
  accessFrom: apiOptionalString(row['accessFrom']),
  accessUntil: apiOptionalString(row['accessUntil']),
);

class PremiumApi {
  const PremiumApi({required this.signedIn, required this.public});

  /// Sends the reader's sign-in; used for their requests and access.
  final Dio signedIn;

  /// Plans are public so they can be shown before signing in.
  final Dio public;

  Future<Object?> _send(
    Dio client,
    String method,
    String path, [
    Object? body,
  ]) async {
    try {
      final response = await client.request<Object?>(
        path,
        data: body,
        options: Options(method: method),
      );
      return response.data;
    } catch (error) {
      throw ApiFailure.from(error);
    }
  }

  Future<List<PremiumPlan>> plans() async => [
    for (final row in apiObjects(await _send(public, 'GET', 'premium/plans')))
      (
        id: apiString(row, 'id'),
        name: apiString(row, 'name'),
        months: apiInt(row, 'months', minimum: 1),
        price: apiInt(row, 'price'),
      ),
  ];

  Future<List<PremiumOrder>> orders() async => [
    for (final row in apiObjects(
      await _send(signedIn, 'GET', 'premium/orders'),
    ))
      _order(row),
  ];

  Future<PremiumOrder> request(String planId) async => _order(
    apiObject(
      await _send(signedIn, 'POST', 'premium/orders', {'planId': planId}),
    ),
  );

  Future<void> cancel(String orderId) async {
    await _send(
      signedIn,
      'DELETE',
      'premium/orders/${Uri.encodeComponent(orderId)}',
    );
  }

  Future<PremiumAccess> access() async {
    final row = apiObject(await _send(signedIn, 'GET', 'user/reading-access'));
    return (
      status: apiString(row, 'status'),
      from: apiOptionalString(row['from']),
      until: apiOptionalString(row['until']),
      daysLeft: apiOptionalInt(row['daysLeft']),
    );
  }
}
