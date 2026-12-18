import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_failure.dart';
import 'api_json.dart';

typedef ProfileCosmeticPrice = ({String id, String name, int price});

final profileCosmeticClientProvider = Provider<Dio?>((ref) => null);
final profileCosmeticLiveUpdatesProvider = Provider<bool>((ref) => false);

final profileCosmeticPricesProvider =
    FutureProvider.autoDispose<Map<String, int>>((ref) async {
      final client = ref.watch(profileCosmeticClientProvider);
      if (client == null) return const {};
      return _pricesById(await fetchProfileCosmeticPrices(client));
    }, retry: (_, _) => null);

final profileCosmeticPriceEventsProvider =
    StreamProvider.autoDispose<Map<String, int>>((ref) {
      final client = ref.watch(profileCosmeticClientProvider);
      if (client == null || !ref.watch(profileCosmeticLiveUpdatesProvider)) {
        return const Stream.empty();
      }
      final cancel = CancelToken();
      ref.onDispose(cancel.cancel);
      return _watchPrices(client, cancel);
    }, retry: (_, _) => null);

Stream<Map<String, int>> _watchPrices(Dio client, CancelToken cancel) async* {
  while (!cancel.isCancelled) {
    try {
      final response = await client.get<ResponseBody>(
        'profile/cosmetic-prices/stream',
        cancelToken: cancel,
        options: Options(
          responseType: ResponseType.stream,
          headers: {'Accept': 'text/event-stream'},
        ),
      );
      final lines = response.data!.stream
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter());
      await for (final line in lines) {
        if (cancel.isCancelled) return;
        if (line.startsWith('data: ')) {
          yield _pricesById(_parsePrices(jsonDecode(line.substring(6))));
        }
      }
    } on DioException {
      if (cancel.isCancelled) return;
    } on FormatException {
      if (cancel.isCancelled) return;
    }
    if (!cancel.isCancelled) {
      await Future<void>.delayed(const Duration(seconds: 1));
    }
  }
}

Map<String, int> _pricesById(List<ProfileCosmeticPrice> rows) => {
  for (final row in rows) row.id: row.price,
};

List<ProfileCosmeticPrice> _parsePrices(Object? data) => [
  for (final item in apiObjects(data))
    (
      id: apiString(item, 'id'),
      name: apiString(item, 'name'),
      price: apiInt(item, 'price'),
    ),
];

Future<List<ProfileCosmeticPrice>> fetchProfileCosmeticPrices(
  Dio client,
) async {
  try {
    final response = await client.get<Object?>('profile/cosmetic-prices');
    return _parsePrices(response.data);
  } catch (error) {
    throw ApiFailure.from(error);
  }
}
