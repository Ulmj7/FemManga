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
  bool adult,
  List<AdminChapter> chapters,
});

typedef AdminAccess = ({
  String status,
  String? from,
  String? until,
  int? daysLeft,
});
typedef AdminAdultRequest = ({String id, String status, String requestedAt});
typedef AdminUser = ({
  String id,
  String name,
  String email,
  String role,
  String createdAt,
  bool adult,
  AdminAdultRequest? adultRequest,
  AdminAccess access,
});
typedef AdminPass = ({
  String id,
  String startMonth,
  int months,
  String from,
  String until,
  String status,
});

typedef AdminUserDetail = ({AdminUser user, List<AdminPass> passes});

AdminUser _user(Map<String, dynamic> row) {
  final access = apiObject(row['access']);
  final request = row['adultRequest'] == null
      ? null
      : apiObject(row['adultRequest']);
  return (
    id: apiString(row, 'id'),
    name: apiString(row, 'name'),
    email: apiString(row, 'email'),
    role: apiString(row, 'role'),
    createdAt: apiString(row, 'createdAt'),
    adult: row['adult'] == true,
    adultRequest: request == null
        ? null
        : (
            id: apiString(request, 'id'),
            status: apiString(request, 'status'),
            requestedAt: apiString(request, 'requestedAt'),
          ),
    access: (
      status: apiString(access, 'status'),
      from: apiOptionalString(access['from']),
      until: apiOptionalString(access['until']),
      daysLeft: apiOptionalInt(access['daysLeft']),
    ),
  );
}

AdminUserDetail _userDetail(Object? data) {
  final row = apiObject(data);
  return (
    user: _user(row),
    passes: [
      for (final item in apiObjects(row['passes']))
        (
          id: apiString(item, 'id'),
          startMonth: apiString(item, 'startMonth'),
          months: apiInt(item, 'months', minimum: 1),
          from: apiString(item, 'from'),
          until: apiString(item, 'until'),
          status: apiString(item, 'status'),
        ),
    ],
  );
}

typedef AdminOrder = ({
  String id,
  String planName,
  int months,
  int price,
  String status,
  String createdAt,
  String? accessFrom,
  String? accessUntil,
  String userId,
  String userName,
  String userEmail,
});

AdminOrder _adminOrder(Map<String, dynamic> row) {
  final user = apiObject(row['user']);
  return (
    id: apiString(row, 'id'),
    planName: apiString(row, 'planName'),
    months: apiInt(row, 'months', minimum: 1),
    price: apiInt(row, 'price'),
    status: apiString(row, 'status'),
    createdAt: apiString(row, 'createdAt'),
    accessFrom: apiOptionalString(row['accessFrom']),
    accessUntil: apiOptionalString(row['accessUntil']),
    userId: apiString(user, 'id'),
    userName: apiString(user, 'name'),
    userEmail: apiString(user, 'email'),
  );
}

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
    bool adult = false,
  }) async {
    final data = await _send('POST', 'admin/series', {
      'title': title,
      'description': description,
      'adult': adult,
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
      adult: row['isAdult'] == true,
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
    required bool adult,
    required PlatformFile? cover,
    required String accountId,
  }) async {
    final body = FormData.fromMap({
      'title': title,
      'description': description,
      'status': status,
      'adult': '$adult',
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

  Future<({int total, List<AdminUser> users})> users(
    String accountId, {
    String query = '',
    int offset = 0,
    bool pendingAdult = false,
  }) async {
    final row = apiObject(
      await _send(
        'GET',
        'admin/users',
        null,
        accountId,
        query: {
          if (query.trim().isNotEmpty) 'q': query.trim(),
          if (offset > 0) 'offset': offset,
          if (pendingAdult) 'pendingAdult': true,
        },
      ),
    );
    return (
      total: apiInt(row, 'total'),
      users: [for (final user in apiObjects(row['users'])) _user(user)],
    );
  }

  Future<AdminUserDetail> user(String id, String accountId) async =>
      _userDetail(
        await _send(
          'GET',
          'admin/users/${Uri.encodeComponent(id)}',
          null,
          accountId,
        ),
      );

  Future<AdminUserDetail> grantAccess({
    required String userId,
    required String startMonth,
    required int months,
    required String accountId,
  }) async => _userDetail(
    await _send('POST', 'admin/users/${Uri.encodeComponent(userId)}/passes', {
      'startMonth': startMonth,
      'months': months,
    }, accountId),
  );

  /// Only approved adults (and administrators) are sent 18+ manhwa.
  Future<AdminUserDetail> setAdult({
    required String userId,
    required bool adult,
    required String accountId,
    String? requestId,
  }) async => _userDetail(
    await _send('PUT', 'admin/users/${Uri.encodeComponent(userId)}/adult', {
      'adult': adult,
      'requestId': ?requestId,
    }, accountId),
  );

  Future<void> revokeAccess({
    required String userId,
    required String passId,
    required String accountId,
  }) async {
    await _send(
      'DELETE',
      'admin/users/${Uri.encodeComponent(userId)}/passes/'
          '${Uri.encodeComponent(passId)}',
      null,
      accountId,
    );
  }

  Future<({int pendingCount, List<AdminOrder> orders})> orders(
    String accountId, {
    bool all = false,
  }) async {
    final row = apiObject(
      await _send(
        'GET',
        'admin/premium-orders',
        null,
        accountId,
        query: {if (all) 'status': 'all'},
      ),
    );
    return (
      pendingCount: apiInt(row, 'pendingCount'),
      orders: [
        for (final order in apiObjects(row['orders'])) _adminOrder(order),
      ],
    );
  }

  Future<AdminOrder> approveOrder({
    required String id,
    required String startMonth,
    required String accountId,
  }) async => _adminOrder(
    apiObject(
      await _send(
        'POST',
        'admin/premium-orders/${Uri.encodeComponent(id)}/approve',
        {'startMonth': startMonth},
        accountId,
      ),
    ),
  );

  Future<void> rejectOrder(String id, String accountId) async {
    await _send(
      'POST',
      'admin/premium-orders/${Uri.encodeComponent(id)}/reject',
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
    Map<String, Object?>? query,
  }) async {
    try {
      final response = await _client.request<Object?>(
        path,
        data: body,
        queryParameters: query,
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
