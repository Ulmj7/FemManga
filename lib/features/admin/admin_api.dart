import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_failure.dart';
import '../../core/network/api_json.dart';
import '../../core/network/profile_effect_prices.dart';

final adminApiProvider = Provider<AdminApi?>((ref) => null);

typedef AdminReel = ({
  String id,
  String seriesTitle,
  String? description,
  bool visible,
});

class AdminApi {
  const AdminApi(this._client);

  final Dio _client;

  Future<MultipartFile> _file(XFile file) async => MultipartFile.fromStream(
    file.openRead,
    await file.length(),
    filename: file.name,
  );

  Future<void> upload({
    required String seriesTitle,
    required String chapterNumber,
    required String chapterTitle,
    required List<XFile> pages,
    required String accountId,
  }) async {
    final body = FormData();
    body.fields.addAll([
      MapEntry('seriesTitle', seriesTitle),
      MapEntry('chapterNumber', chapterNumber),
      MapEntry('chapterTitle', chapterTitle),
    ]);
    for (final page in pages) {
      body.files.add(MapEntry('pages', await _file(page)));
    }
    await _send('POST', 'admin/chapters', body, accountId);
  }

  Future<void> edit({
    required String seriesId,
    required String description,
    required XFile? cover,
    required String accountId,
  }) async {
    final body = FormData()..fields.add(MapEntry('description', description));
    if (cover != null) body.files.add(MapEntry('cover', await _file(cover)));
    await _send(
      'PATCH',
      'admin/series/${Uri.encodeComponent(seriesId)}',
      body,
      accountId,
    );
  }

  Future<List<AdminReel>> reels(String accountId) async {
    final data = await _send('GET', 'admin/reels', null, accountId);
    return apiList(data).map((value) {
      final item = apiObject(value);
      return (
        id: apiString(item, 'id'),
        seriesTitle: apiString(item, 'seriesTitle'),
        description: apiOptionalString(item['description']),
        visible: item['visible'] == true,
      );
    }).toList();
  }

  Future<void> uploadReel({
    required String seriesId,
    required String description,
    required XFile video,
    required String accountId,
  }) async {
    final body = FormData.fromMap({
      'seriesId': seriesId,
      'description': description,
      'video': await _file(video),
    });
    await _send('POST', 'admin/reels', body, accountId);
  }

  Future<void> setReelVisibility(
    String id,
    bool visible,
    String accountId,
  ) async {
    await _send('PATCH', 'admin/reels/$id', {'visible': visible}, accountId);
  }

  Future<List<ProfileEffectPrice>> effectPrices() =>
      fetchProfileEffectPrices(_client);

  Future<void> setEffectPrice(String id, int price, String accountId) async {
    await _send('PATCH', 'admin/effect-prices/$id', {
      'price': price,
    }, accountId);
  }

  Future<Object?> _send(
    String method,
    String path,
    Object? body,
    String accountId,
  ) async {
    try {
      final response = await _client.request<Object?>(
        path,
        data: body,
        options: Options(
          method: method,
          sendTimeout: const Duration(minutes: 10),
          receiveTimeout: const Duration(minutes: 3),
          extra: {apiExpectedUserKey: accountId},
        ),
      );
      return response.data;
    } on DioException catch (error) {
      final response = error.response?.data;
      final message = response is Map ? response['message'] : null;
      if (message is String) throw ApiFailure(message);
      throw const ApiFailure(
        'Could not save the change. Refresh the catalog before retrying.',
      );
    }
  }
}
