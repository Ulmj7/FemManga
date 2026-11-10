import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/core/local_state.dart';
import 'package:dollsmanga_mobile_app/core/network/api_client.dart';
import 'package:dollsmanga_mobile_app/features/profile/data/api_account_repository.dart';

import 'mobile_auth_harness.dart';

class AccountMemoryStorage implements LocalStorage {
  String? value;
  bool failWrites = false;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String next) async {
    if (failWrites) throw StateError('Device storage unavailable');
    value = next;
  }
}

class StorageAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  final bodies = <List<int>>[];
  FutureOr<ResponseBody> Function(RequestOptions)? handler;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options.copyWith(headers: Map.of(options.headers)));
    final bytes = <int>[];
    if (requestStream != null) {
      await for (final chunk in requestStream) {
        bytes.addAll(chunk);
      }
    }
    bodies.add(bytes);
    return handler?.call(options) ?? authReply(null);
  }

  @override
  void close({bool force = false}) {}
}

class AccountHarness {
  AccountHarness({AccountMemoryStorage? memory})
    : memory = memory ?? AccountMemoryStorage();
  static const seriesA = '33333333-3333-4333-8333-333333333333';
  static const seriesB = '44444444-4444-4444-8444-444444444444';
  static const episodeA = '55555555-5555-4555-8555-555555555555';
  static const uploadUrl =
      'https://storage.example.test/avatars/file?signature=signed%2Bvalue&expires=300';
  static const avatarUrl = 'https://cdn.example.test/avatars/file';
  final AccountMemoryStorage memory;
  final auth = AuthHarness();
  final requests = <RequestOptions>[];
  final storage = StorageAdapter();
  final bookmarks = <String, Map<String, Object?>>{};
  FutureOr<ResponseBody> Function(RequestOptions)? handler;
  String name = 'Уншигч', avatar = 'https://cdn.example.test/old.png';
  DateTime? age;
  DateTime now = DateTime.utc(2026, 10, 24, 12);
  late final local = LocalState(memory);
  late final uploadClient = createAvatarUploadClient()
    ..httpClientAdapter = storage;
  late final client = createApiDio('https://example.test/api')
    ..httpClientAdapter = AuthAdapter(_handle);
  late final repo = _repository();
  ApiAccountRepository _repository() {
    authenticateApiDio(client, auth.auth);
    return ApiAccountRepository(
      client: client,
      uploadClient: uploadClient,
      currentUserId: () => auth.auth.accountId,
      now: () => now,
    );
  }

  Map<String, Object?> identity() => {
    'id': auth.auth.accountId ?? AuthHarness.accountId,
    'name': name,
    'avatar': avatar,
  };
  Map<String, Object?> profile() => {
    ...identity(),
    'email': 'reader@example.com',
    'points': 123,
    'level': 3,
    'rank': 18,
    'premiumUntil': '2026-11-01T12:00:00Z',
    'premiumDaysLeft': 8,
    'ageConfirmedAt': age?.toIso8601String(),
    'bookmarkPreview': [bookmark(seriesA)],
    'historyPreview': [
      {
        'seriesId': seriesA,
        'series': {'id': seriesA, 'title': 'Сарны манга'},
        'episode': {'id': episodeA, 'number': 1.5},
      },
    ],
  };
  Map<String, Object?> bookmark(String id) => {
    'id': 'bookmark-row-$id',
    'seriesId': id,
    'series': {'id': id, 'title': id == seriesA ? 'Сарны манга' : 'Хоёр дахь'},
  };

  ResponseBody respond(RequestOptions request) {
    final path = request.path;
    final body = request.data is Map ? request.data as Map : const {};
    if (path == 'user/me') {
      if (request.method == 'PATCH') {
        name = body['name'] as String;
        return authReply(identity());
      }
      return authReply(profile());
    }
    if (path == 'user/me/avatar/presign') {
      return authReply({
        'uploadUrl': uploadUrl,
        'url': avatarUrl,
        'objectKey': 'avatars/file',
      });
    }
    if (path == 'user/me/avatar') {
      avatar = body['avatarUrl'] as String;
      return authReply(identity());
    }
    if (path == 'user/me/confirm-age' || path == 'user/me/revoke-age') {
      age = path.endsWith('/confirm-age') ? now : null;
      return authReply({'ageConfirmedAt': age?.toIso8601String()});
    }
    if (path == 'user/bookmarks') {
      if (request.method == 'POST') {
        final id = body['seriesId'] as String,
            exists = bookmarks.containsKey(body['seriesId']);
        bookmarks[id] = bookmark(id);
        return authReply(bookmarks[id], status: exists ? 200 : 201);
      }
      return authReply(bookmarks.values.toList());
    }
    if (path.startsWith('user/bookmarks/')) {
      bookmarks.remove(path.split('/').last);
      return authReply(null, status: 204);
    }
    if (path == 'user/sync/bookmarks') {
      for (final id in (body['seriesIds'] as List).cast<String>()) {
        bookmarks[id] = bookmark(id);
      }
      return authReply({'message': 'Bookmarks synchronized'});
    }
    return authReply({'message': 'Олдсонгүй'}, status: 404);
  }

  FutureOr<ResponseBody> _handle(RequestOptions request) {
    requests.add(request.copyWith(headers: Map.of(request.headers)));
    return handler?.call(request) ?? respond(request);
  }

  List<RequestOptions> calls(String path, {String? method}) => requests
      .where((r) => r.path == path && (method == null || r.method == method))
      .toList();
  Future<void> start() async {
    await local.restore();
    await auth.login();
  }

  void dispose() {
    client.close(force: true);
    uploadClient.close(force: true);
    auth.auth.dispose();
    local.dispose();
  }
}
