import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_failure.dart';

/// `RequestOptions.extra` key naming the account a request was made for. A
/// request whose owner no longer matches the signed-in account is refused
/// before it can pick up another account's token.
const apiExpectedUserKey = 'dolls.auth.expectedUserId';

/// `RequestOptions.extra` key for a request whose 401 can be about the request
/// rather than the token, such as a wrong current password. That 401 is handed
/// back as it is: no refresh, no retry and, above all, no sign-out.
const apiKeepSessionOn401Key = 'dolls.auth.keepSessionOn401';

/// Auth owns credentials; this shared HTTP layer only requests a usable token.
abstract interface class ApiTokenSource {
  bool get authenticated;
  String? get accountId;
  Future<String> readAccessToken();
  Future<String> refreshAccessToken(String rejectedToken);
  Future<void> rejectAccessToken(String rejectedToken);
}

Dio createApiDio(String baseUrl) {
  final uri = Uri.parse(baseUrl);
  if (!uri.hasAuthority ||
      !const {'http', 'https'}.contains(uri.scheme) ||
      uri.hasQuery ||
      uri.hasFragment) {
    throw ArgumentError.value(
      baseUrl,
      'baseUrl',
      'An API base URL is required',
    );
  }
  final normalized = baseUrl.replaceFirst(RegExp(r'/+$'), '');
  return Dio(
    BaseOptions(
      baseUrl: '$normalized/',
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 20),
      sendTimeout: const Duration(seconds: 20),
      contentType: Headers.jsonContentType,
      headers: {'Accept': Headers.jsonContentType},
      followRedirects: false,
    ),
  );
}

void authenticateApiDio(
  Dio dio,
  ApiTokenSource tokens, {
  bool optional = false,
}) {
  dio.interceptors.add(
    _AccessTokenInterceptor(dio, tokens, optional: optional),
  );
}

final apiDioProvider = Provider<Dio>(
  (ref) => throw StateError('The API client must be configured at startup'),
);

class _AccessTokenInterceptor extends Interceptor {
  _AccessTokenInterceptor(this.dio, this.tokens, {required this.optional})
    : base = Uri.parse(dio.options.baseUrl);

  static const _retried = 'dolls.auth.retried';
  final Dio dio;
  final bool optional;
  final ApiTokenSource tokens;
  final Uri base;

  bool _belongsToApi(Uri uri) =>
      uri.scheme == base.scheme &&
      uri.host == base.host &&
      uri.port == base.port &&
      uri.path.startsWith(base.path);

  void _checkOwner(RequestOptions request) {
    final expected = request.extra[apiExpectedUserKey];
    if (expected is String && expected != tokens.accountId) {
      throw const ApiFailure(
        'Нэвтрэх төлөв өөрчлөгдсөн. Дахин оролдоно уу.',
        statusCode: 401,
      );
    }
  }

  String? _bearer(RequestOptions request) {
    for (final header in request.headers.entries) {
      if (header.key.toLowerCase() == 'authorization' &&
          header.value is String &&
          (header.value as String).startsWith('Bearer ')) {
        return (header.value as String).substring(7);
      }
    }
    return null;
  }

  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    try {
      if (!_belongsToApi(options.uri)) {
        throw StateError(
          'Authenticated requests must target the configured API',
        );
      }
      if (optional && !tokens.authenticated) {
        options.headers.remove('Authorization');
        handler.next(options);
        return;
      }
      _checkOwner(options);
      final accessToken = await tokens.readAccessToken();
      _checkOwner(options);
      options.headers['Authorization'] = 'Bearer $accessToken';
      handler.next(options);
    } catch (error, stack) {
      handler.reject(
        DioException(
          requestOptions: options,
          error: error,
          stackTrace: stack,
          message: 'API authentication could not be completed',
        ),
      );
    }
  }

  @override
  void onError(DioException error, ErrorInterceptorHandler handler) async {
    final request = error.requestOptions;
    final rejectedToken = _bearer(request);
    if (error.response?.statusCode != 401 ||
        rejectedToken == null ||
        request.extra[apiKeepSessionOn401Key] == true ||
        !_belongsToApi(request.uri)) {
      handler.next(error);
      return;
    }
    try {
      _checkOwner(request);
      if (request.extra[_retried] == true) {
        await tokens.rejectAccessToken(rejectedToken);
        handler.next(error);
        return;
      }
      final accessToken = await tokens.refreshAccessToken(rejectedToken);
      final data = request.data;
      if (data is Stream) {
        throw StateError('A streaming request must be submitted again');
      }
      final retry = request.copyWith(
        headers: {...request.headers, 'Authorization': 'Bearer $accessToken'},
        extra: {...request.extra, _retried: true},
        data: data is FormData ? data.clone() : data,
      );
      handler.resolve(await dio.fetch<dynamic>(retry));
    } on DioException catch (failure) {
      handler.reject(failure);
    } catch (failure) {
      handler.reject(
        DioException(
          requestOptions: request,
          error: failure,
          message: 'API authentication could not be renewed',
        ),
      );
    }
  }
}
