import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/core/network/api_client.dart';
import 'package:flutter_test/flutter_test.dart';

import 'mobile_auth_harness.dart';

typedef RouteHandler = FutureOr<ResponseBody> Function(RequestOptions request);

/// Inside `testWidgets` the fake HTTP stack runs on the test clock, so a
/// future that depends on it only completes while the test pumps.
Future<T> drive<T>(WidgetTester tester, Future<T> future) async {
  var complete = false;
  Object? error;
  StackTrace? trace;
  T? value;
  final waiting = future.then(
    (result) {
      value = result;
      complete = true;
    },
    onError: (Object e, StackTrace s) {
      error = e;
      trace = s;
      complete = true;
    },
  );
  for (var i = 0; i < 200 && !complete; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  expect(complete, isTrue, reason: 'the future did not complete while pumping');
  await waiting;
  if (error != null) Error.throwWithStackTrace(error!, trace!);
  return value as T;
}

ResponseBody jsonReply(
  Object? value, {
  int status = 200,
  Map<String, List<String>> headers = const {},
}) => ResponseBody.fromString(
  value == null ? '' : jsonEncode(value),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
    ...headers,
  },
);

/// `{ "status": "success", "data": ... }`, the envelope most newer endpoints use.
ResponseBody successReply(Object? data, {int status = 200}) =>
    jsonReply({'status': 'success', 'data': data}, status: status);

ResponseBody errorReply(
  int status,
  String message, {
  String? code,
  Map<String, List<String>> headers = const {},
}) => jsonReply(
  {'status': 'error', 'message': message, 'code': ?code},
  status: status,
  headers: headers,
);

DioException connectionDrop(RequestOptions request) => DioException(
  requestOptions: request,
  type: DioExceptionType.connectionError,
  message: 'connection closed',
);

/// Fake backend for the community-style endpoints (comments, history, audio,
/// chat). Routes are `"METHOD path"`; every request is recorded.
class ApiHarness {
  ApiHarness({this.signedIn = true});

  static const seriesA = '11111111-1111-4111-8111-111111111111';
  static const episodeA = '33333333-3333-4333-8333-333333333333';
  static const episodeB = '44444444-4444-4444-8444-444444444444';

  final bool signedIn;
  final auth = AuthHarness();
  final requests = <RequestOptions>[];
  final routes = <String, RouteHandler>{};
  RouteHandler? fallback;

  /// Optional-bearer client (reads) and required-bearer client (writes).
  late final Dio reader = _client(optional: true);
  late final Dio writer = _client(optional: false);

  /// Public client: no interceptor at all.
  late final Dio public = createApiDio('https://example.test/api')
    ..httpClientAdapter = AuthAdapter(_handle);

  Dio _client({required bool optional}) {
    final dio = createApiDio('https://example.test/api')
      ..httpClientAdapter = AuthAdapter(_handle);
    authenticateApiDio(dio, auth.auth, optional: optional);
    return dio;
  }

  String? get accountId => auth.auth.accountId;

  Future<void> start() async {
    if (signedIn) await auth.login();
  }

  void on(String method, String path, RouteHandler handler) =>
      routes['$method $path'] = handler;

  FutureOr<ResponseBody> _handle(RequestOptions request) {
    requests.add(
      request.copyWith(
        headers: Map<String, dynamic>.of(request.headers),
        data: request.data is Map
            ? Map<String, dynamic>.from(request.data as Map)
            : request.data,
      ),
    );
    final route = routes['${request.method} ${request.path}'];
    if (route != null) return route(request);
    final other = fallback;
    if (other != null) return other(request);
    return errorReply(404, 'Олдсонгүй');
  }

  List<RequestOptions> calls(String method, String path) => requests
      .where((r) => r.method == method && r.path == path)
      .toList(growable: false);

  String? bearer(RequestOptions request) {
    final value = request.headers['Authorization'];
    return value is String ? value : null;
  }

  void dispose() {
    reader.close(force: true);
    writer.close(force: true);
    public.close(force: true);
    auth.auth.dispose();
  }
}

// ---- Fixtures: field names and nesting observed on the staging API. ----

Map<String, dynamic> commentJson({
  String id = 'c1',
  String content = 'Сайн байна уу',
  String targetType = 'EPISODE',
  String targetId = ApiHarness.episodeA,
  String? parentId,
  String userId = 'user-a',
  String userName = 'Тест',
  String? avatar,
  String? replyToUserId,
  String? replyToName,
  int reactionCount = 0,
  int? replyCount,
  bool hasHearted = false,
  bool isDeleted = false,
  List<Map<String, dynamic>>? replies,
  String createdAt = '2026-10-12T15:23:26.226Z',
}) => {
  'id': id,
  'content': content,
  'targetType': targetType,
  'targetId': targetId,
  'userId': userId,
  'parentId': parentId,
  'replyToUserId': replyToUserId,
  'replyCount': ?replyCount,
  'reactionCount': reactionCount,
  'isDeleted': isDeleted,
  'createdAt': createdAt,
  'updatedAt': createdAt,
  'user': {'id': userId, 'name': userName, 'avatar': avatar},
  if (replyToName != null)
    'replyToUser': {'id': replyToUserId, 'name': replyToName},
  'hasHearted': hasHearted,
  'replies': ?replies,
};
