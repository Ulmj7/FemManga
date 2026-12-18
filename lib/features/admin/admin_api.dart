import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_failure.dart';
import '../../core/network/api_json.dart';
import '../../core/network/profile_cosmetic_prices.dart';

final adminApiProvider = Provider<AdminApi?>((ref) => null);

typedef AdminReel = ({
  String id,
  String seriesTitle,
  String? description,
  bool visible,
});

typedef AdminChapter = ({String id, num number, String title});
typedef AdminRelease = ({
  String id,
  String seriesId,
  String seriesTitle,
  String date,
  String description,
});
typedef AdminSeries = ({
  String title,
  String description,
  String status,
  List<AdminChapter> chapters,
});

class AdminApi {
  const AdminApi(this._client);

  final Dio _client;

  Future<MultipartFile> _file(PlatformFile file) async {
    final length = await file.length();
    if (length == null || length == 0) {
      throw ApiFailure('Could not read ${file.name}. Choose the file again.');
    }
    return MultipartFile.fromStream(
      file.readAsByteStream,
      length,
      filename: file.name,
    );
  }

  Future<void> upload({
    required String seriesId,
    required String chapterNumber,
    required String chapterTitle,
    required List<PlatformFile> pages,
    required String accountId,
    ProgressCallback? onProgress,
  }) async {
    final body = FormData();
    body.fields.addAll([
      MapEntry('seriesId', seriesId),
      MapEntry('chapterNumber', chapterNumber),
      MapEntry('chapterTitle', chapterTitle),
    ]);
    var bytes = 0;
    for (final page in pages) {
      final file = await _file(page);
      bytes += file.length;
      if (bytes > 500 * 1024 * 1024) {
        throw const ApiFailure('Chapter images cannot exceed 500 MiB.');
      }
      body.files.add(MapEntry('pages', file));
    }
    await _send(
      'POST',
      'admin/chapters',
      body,
      accountId,
      onProgress: onProgress,
    );
  }

  Future<String> createSeries({
    required String title,
    required String description,
    required String accountId,
  }) async {
    final data = await _send('POST', 'admin/series', {
      'title': title,
      'description': description,
    }, accountId);
    return apiString(apiObject(data), 'id');
  }

  Future<AdminSeries> series(String id, String accountId) async {
    final data = await _send(
      'GET',
      'admin/series/${Uri.encodeComponent(id)}',
      null,
      accountId,
    );
    final row = apiObject(data);
    return (
      title: apiString(row, 'title'),
      description: apiOptionalString(row['description']) ?? '',
      status: row['status'] is Map
          ? apiString(apiObject(row['status']), 'id')
          : 'ongoing',
      chapters: [
        for (final chapter in apiObjects(row['chapters']))
          (
            id: apiString(chapter, 'id'),
            number: chapter['number'] as num,
            title: apiString(chapter, 'title'),
          ),
      ],
    );
  }

  Future<void> deleteChapter(String id, String accountId) async {
    await _send(
      'DELETE',
      'admin/chapters/${Uri.encodeComponent(id)}',
      null,
      accountId,
    );
  }

  Future<void> deleteSeries(String id, String accountId) async {
    await _send(
      'DELETE',
      'admin/series/${Uri.encodeComponent(id)}',
      null,
      accountId,
    );
  }

  Future<void> edit({
    required String seriesId,
    required String title,
    required String description,
    required String status,
    required PlatformFile? cover,
    required String accountId,
  }) async {
    final body = FormData.fromMap({
      'title': title,
      'description': description,
      'status': status,
    });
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
    required PlatformFile video,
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

  Future<List<ProfileCosmeticPrice>> cosmeticPrices() =>
      fetchProfileCosmeticPrices(_client);

  Future<void> setCosmeticPrice(String id, int price, String accountId) async {
    await _send('PATCH', 'admin/cosmetic-prices/$id', {
      'price': price,
    }, accountId);
  }

  Future<Map<String, dynamic>> homeLayout(String accountId) async =>
      apiObject(await _send('GET', 'admin/home', null, accountId));

  Future<List<AdminRelease>> schedule(String accountId) async => [
    for (final row in apiObjects(
      await _send('GET', 'admin/schedule', null, accountId),
    ))
      (
        id: apiString(row, 'id'),
        seriesId: apiString(row, 'seriesId'),
        seriesTitle: apiString(row, 'seriesTitle'),
        date: apiString(row, 'date'),
        description: apiOptionalString(row['description']) ?? '',
      ),
  ];

  Future<void> saveRelease({
    required String accountId,
    required String seriesId,
    required String date,
    required String description,
    String? id,
  }) async {
    await _send(
      id == null ? 'POST' : 'PUT',
      id == null
          ? 'admin/schedule'
          : 'admin/schedule/${Uri.encodeComponent(id)}',
      {'seriesId': seriesId, 'date': date, 'description': description},
      accountId,
    );
  }

  Future<void> deleteRelease(String id, String accountId) async {
    await _send(
      'DELETE',
      'admin/schedule/${Uri.encodeComponent(id)}',
      null,
      accountId,
    );
  }

  Future<void> saveHomeLayout(
    Map<String, Object?> layout,
    String accountId,
  ) async {
    await _send('PUT', 'admin/home', layout, accountId);
  }

  Future<Object?> _send(
    String method,
    String path,
    Object? body,
    String accountId, {
    ProgressCallback? onProgress,
  }) async {
    try {
      final response = await _client.request<Object?>(
        path,
        data: body,
        onSendProgress: onProgress,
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
