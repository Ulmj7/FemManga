import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/core/network/api_client.dart';
import 'package:dollsmanga_mobile_app/features/auth/application/mobile_auth_controller.dart';
import 'package:dollsmanga_mobile_app/features/auth/data/mobile_auth_api.dart';
import 'package:dollsmanga_mobile_app/features/auth/data/mobile_auth_store.dart';
import 'package:dollsmanga_mobile_app/features/auth/domain/mobile_auth.dart';

class MemoryAuthStorage implements AuthKeyValueStorage {
  final values = <String, String>{};
  final deleted = <String>[];
  String? failingWriteKey, failingDeleteKey;
  Future<void> Function(String key, String value)? beforeWrite;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    if (key == failingWriteKey) throw StateError('Storage unavailable');
    await beforeWrite?.call(key, value);
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    if (key == failingDeleteKey) throw StateError('Storage unavailable');
    deleted.add(key);
    values.remove(key);
  }
}

ResponseBody authReply(Object? value, {int status = 200}) =>
    ResponseBody.fromString(
      value == null ? '' : jsonEncode(value),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

class AuthAdapter implements HttpClientAdapter {
  AuthAdapter(this.respond);
  final FutureOr<ResponseBody> Function(RequestOptions) respond;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => respond(options);

  @override
  void close({bool force = false}) {}
}

class AuthHarness {
  AuthHarness({
    MemoryAuthStorage? memory,
    this.platform = MobilePlatform.android,
  }) : memory = memory ?? MemoryAuthStorage();

  static const accountId = '11111111-1111-4111-8111-111111111111';
  static const otherId = '22222222-2222-4222-8222-222222222222';
  final MemoryAuthStorage memory;
  final MobilePlatform? platform;
  DateTime now = DateTime.utc(2026, 10, 23, 16);
  final requests = <RequestOptions>[];
  FutureOr<ResponseBody> Function(RequestOptions)? handler;

  late final store = MobileAuthStore(memory);
  late final Dio publicDio = createApiDio('https://example.test/api')
    ..httpClientAdapter = AuthAdapter(_handle);
  late final Dio client = createApiDio('https://example.test/api/')
    ..httpClientAdapter = AuthAdapter(_handle);
  late final auth = MobileAuthController(
    api: MobileAuthApi(publicDio),
    store: store,
    client: client,
    platform: platform,
    now: () => now,
  );

  Map<String, dynamic> user({String id = accountId, String name = 'Уншигч'}) =>
      {
        'id': id,
        'email': 'reader@example.com',
        'name': name,
        'role': 'USER',
        'createdAt': DateTime.utc(2026, 1).toIso8601String(),
      };

  Map<String, dynamic> credentials({
    String access = 'access-1',
    String refresh = 'refresh-1',
    String id = accountId,
    int ttl = 900,
  }) => {
    'user': user(id: id),
    'accessToken': access,
    'refreshToken': refresh,
    'accessExpiresIn': ttl,
    'refreshExpiresAt': now.add(const Duration(days: 1)).toIso8601String(),
  };

  ResponseBody respond(RequestOptions request) => switch (request.path) {
    'auth/mobile/signup' => authReply(credentials(), status: 201),
    'auth/mobile/signin' => authReply(credentials()),
    'auth/mobile/google' => authReply(credentials()),
    'auth/mobile/google/link' => authReply(null, status: 204),
    'auth/mobile/refresh' => authReply(
      credentials(access: 'access-2', refresh: 'refresh-2'),
    ),
    'auth/mobile/logout' => authReply(null, status: 204),
    'auth/mobile/me' => authReply(user()),
    'auth/mobile/forgot-password' => authReply({
      'message': 'Хэрэв бүртгэлтэй бол код илгээнэ.',
      'challengeId': 'challenge-1',
    }),
    'auth/mobile/verify-reset-code' => authReply({
      'resetToken': 'reset-secret',
      'expiresIn': 600,
    }),
    'auth/mobile/reset-password' => authReply({'message': 'Password changed'}),
    _ => authReply({'ok': true}),
  };

  FutureOr<ResponseBody> _handle(RequestOptions request) {
    requests.add(
      request.copyWith(
        headers: Map<String, dynamic>.of(request.headers),
        data: request.data is Map
            ? Map<String, dynamic>.from(request.data as Map)
            : request.data,
      ),
    );
    return handler?.call(request) ?? respond(request);
  }

  List<RequestOptions> calls(String path) =>
      requests.where((request) => request.path == path).toList();

  Future<void> login() => auth.signIn('reader@example.com', 'ReaderPass123!');
}
