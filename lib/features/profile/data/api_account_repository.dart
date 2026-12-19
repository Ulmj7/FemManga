import 'package:dio/dio.dart';

import '../../../core/network/api_failure.dart';
import '../domain/account_profile.dart';
import '../domain/account_repository.dart';

Dio createAvatarUploadClient() => Dio(
  BaseOptions(
    connectTimeout: const Duration(seconds: 20),
    sendTimeout: const Duration(minutes: 3),
    receiveTimeout: const Duration(seconds: 30),
    followRedirects: false,
  ),
);

class ApiAccountRepository implements AccountRepository {
  @override
  Future<AccountProfile> requestAdultVerification() async {
    throw const ApiFailure('18+ эрх хүсэх боломжгүй байна.');
  }

  ApiAccountRepository({
    required this.client,
    required this.uploadClient,
    this.currentUserId,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    if (identical(client, uploadClient)) {
      throw ArgumentError('Avatar uploads require a separate client');
    }
  }
  final Dio client, uploadClient;
  final String? Function()? currentUserId;
  final DateTime Function() _now;
  @override
  bool get isMock => false;

  Future<Object?> _request(
    String path, {
    String method = 'GET',
    Object? body,
    List<int> statuses = const [200],
  }) async {
    try {
      final owner = currentUserId?.call();
      if (currentUserId != null && owner == null) {
        throw const ApiFailure('Дахин нэвтэрнэ үү.', statusCode: 401);
      }
      final response = await client.request<Object?>(
        path,
        data: body,
        options: Options(
          method: method,
          extra: {'dolls.auth.expectedUserId': ?owner},
        ),
      );
      if (!statuses.contains(response.statusCode)) {
        throw const FormatException('Unexpected account response status');
      }
      return response.data;
    } catch (error) {
      throw ApiFailure.from(error);
    }
  }

  @override
  Future<AccountProfile> fetchProfile() async =>
      AccountProfile.fromJson(await _request('user/me'));
  @override
  Future<AccountIdentity> rename(String name) async {
    final clean = name.trim();
    if (clean.runes.length < 2 || clean.runes.length > 50) {
      throw const ApiFailure('Нэр 2–50 тэмдэгттэй байна.');
    }
    return AccountIdentity.fromJson(
      await _request('user/me', method: 'PATCH', body: {'name': clean}),
    );
  }

  @override
  Future<AvatarTicket> presignAvatar(String fileName, String mimeType) async {
    if (fileName.trim().isEmpty || !mimeType.startsWith('image/')) {
      throw const ApiFailure('Зургийн нэр болон төрлийг шалгана уу.');
    }
    final started = _now();
    final json = accountObject(
      await _request(
        'user/me/avatar/presign',
        method: 'POST',
        body: {'fileName': fileName, 'mimeType': mimeType},
      ),
    );
    final upload = accountText(json, 'uploadUrl'),
        url = accountText(json, 'url');
    for (final value in [upload, url]) {
      final uri = Uri.tryParse(value);
      if (uri == null ||
          uri.scheme != 'https' ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty) {
        throw const FormatException('Invalid avatar upload URL');
      }
    }
    return AvatarTicket(
      uploadUrl: upload,
      url: url,
      objectKey: accountText(json, 'objectKey'),
      expiresAt: started.add(const Duration(minutes: 5)),
    );
  }

  @override
  Future<void> uploadAvatar(AvatarTicket ticket, AvatarFile file) async {
    if (!ticket.expiresAt.isAfter(_now())) {
      throw const ApiFailure(
        'Зураг байршуулах хугацаа дууссан. Дахин оролдоно уу.',
      );
    }
    if (file.bytes.isEmpty) {
      throw const ApiFailure('Зургийн файл хоосон байна.');
    }
    if (uploadClient.options.headers.keys.any(
      (key) => key.toLowerCase() == 'authorization',
    )) {
      throw StateError('Storage client must not carry API credentials');
    }
    try {
      final response = await uploadClient.putUri<Object?>(
        Uri.parse(ticket.uploadUrl),
        data: file.bytes,
        options: Options(
          contentType: file.mimeType,
          responseType: ResponseType.plain,
          followRedirects: false,
          headers: {Headers.contentLengthHeader: file.bytes.length},
        ),
      );
      if (response.statusCode == null ||
          response.statusCode! < 200 ||
          response.statusCode! >= 300) {
        throw const FormatException('Avatar upload failed');
      }
    } catch (_) {
      throw const ApiFailure(
        'Аватар зургийг байршуулж чадсангүй. Дахин оролдоно уу.',
      );
    }
  }

  @override
  Future<AccountIdentity> saveAvatar(String url) async =>
      AccountIdentity.fromJson(
        await _request(
          'user/me/avatar',
          method: 'PATCH',
          body: {'avatarUrl': url},
        ),
      );
  Future<DateTime?> _age(String action) async {
    final json = accountObject(
      await _request('user/me/$action', method: 'POST'),
    );
    if (!json.containsKey('ageConfirmedAt')) {
      throw const FormatException('Missing age confirmation');
    }
    return accountDate(json['ageConfirmedAt']);
  }

  @override
  Future<DateTime?> confirmAge() => _age('confirm-age');
  @override
  Future<DateTime?> revokeAge() => _age('revoke-age');
  @override
  Future<List<AccountBookmark>> fetchBookmarks() async {
    final body = await _request('user/bookmarks');
    if (body is! List) throw const FormatException('Expected bookmarks array');
    return body.map(AccountBookmark.fromJson).toList();
  }

  static void _series(String id) {
    if (!isSeriesUuid(id)) throw const ApiFailure('Манганы ID буруу байна.');
  }

  @override
  Future<void> addBookmark(String seriesId) async {
    _series(seriesId);
    accountObject(
      await _request(
        'user/bookmarks',
        method: 'POST',
        body: {'seriesId': seriesId},
        statuses: const [200, 201],
      ),
    );
  }

  @override
  Future<void> removeBookmark(String seriesId) async {
    _series(seriesId);
    try {
      await _request(
        'user/bookmarks/${Uri.encodeComponent(seriesId)}',
        method: 'DELETE',
        statuses: const [204],
      );
    } on ApiFailure catch (error) {
      // 404 means it is already gone, which is the state that was asked for.
      if (error.statusCode == 404) return;
      // The server does not map "no such bookmark" (a database error) and
      // answers 500, so a delete sent twice fails. The list tells which.
      if (error.statusCode == 500 && !await _stillBookmarked(seriesId)) return;
      rethrow;
    }
  }

  Future<bool> _stillBookmarked(String seriesId) async {
    try {
      return (await fetchBookmarks()).any((item) => item.seriesId == seriesId);
    } on Object {
      return true;
    }
  }

  @override
  Future<void> syncBookmarks(List<String> seriesIds) async {
    if (seriesIds.isEmpty || seriesIds.length > 100) {
      throw const ApiFailure('Нэг удаад 1–100 манга синк хийнэ.');
    }
    for (final id in seriesIds) {
      _series(id);
    }
    final json = accountObject(
      await _request(
        'user/sync/bookmarks',
        method: 'POST',
        body: {'seriesIds': seriesIds},
      ),
    );
    accountText(json, 'message');
  }
}
