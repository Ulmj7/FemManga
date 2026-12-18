import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_failure.dart';
import 'api_json.dart';

typedef ProfileEffectPrice = ({String id, String name, int price});

final profileEffectClientProvider = Provider<Dio?>((ref) => null);

final profileEffectPricesProvider =
    FutureProvider.autoDispose<Map<String, int>>((ref) async {
      final client = ref.watch(profileEffectClientProvider);
      if (client == null) return const {};
      return {
        for (final entry in await fetchProfileEffectPrices(client))
          entry.id: entry.price,
      };
    }, retry: (_, _) => null);

Future<List<ProfileEffectPrice>> fetchProfileEffectPrices(Dio client) async {
  try {
    final response = await client.get<Object?>('profile/effect-prices');
    return apiList(response.data).map((value) {
      final item = apiObject(value);
      final price = apiInt(item, 'price');
      if (price < 0) throw const FormatException('Invalid price');
      return (
        id: apiString(item, 'id'),
        name: apiString(item, 'name'),
        price: price,
      );
    }).toList();
  } catch (error) {
    throw ApiFailure.from(error);
  }
}
