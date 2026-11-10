import 'package:dio/dio.dart';

import 'api_client.dart';
import 'api_failure.dart';

final _uuidPattern = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  caseSensitive: false,
);

bool isUuid(String value) => _uuidPattern.hasMatch(value);

/// Strict readers for response bodies. They throw [FormatException], which
/// `ApiFailure.from` turns into a safe "unreadable response" message, so a
/// contract mismatch is reported instead of silently producing wrong data.
Map<String, dynamic> apiObject(Object? value) {
  if (value is! Map) throw const FormatException('Expected an object');
  return Map<String, dynamic>.from(value);
}

List<Object?> apiList(Object? value) {
  if (value is! List) throw const FormatException('Expected an array');
  return value;
}

List<Map<String, dynamic>> apiObjects(Object? value) =>
    apiList(value).map(apiObject).toList();

/// The server escapes `<` and `>` in the text people write (comments and chat
/// messages) before it saves it, so "<3" comes back as "&lt;3". This shows the
/// text as it was typed; the app sends it unescaped and the server escapes it
/// again.
String unescapeServerText(String text) =>
    text.replaceAll('&lt;', '<').replaceAll('&gt;', '>');

String? apiOptionalString(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;

String apiString(Map<String, dynamic> json, String key) {
  final value = apiOptionalString(json[key]);
  if (value == null) throw FormatException('Missing field: $key');
  return value;
}

/// Only an absolute http(s) URL can be loaded; anything else is `null`, which
/// callers show as a placeholder.
String? apiImageUrl(Object? value) {
  final text = apiOptionalString(value);
  final uri = text == null ? null : Uri.tryParse(text);
  return uri != null &&
          const {'http', 'https'}.contains(uri.scheme) &&
          uri.host.isNotEmpty
      ? text
      : null;
}

int? apiOptionalInt(Object? value) =>
    value is num && value.isFinite ? value.toInt() : null;

int apiInt(Map<String, dynamic> json, String key, {int minimum = 0}) {
  final value = json[key];
  if (value is! num || !value.isFinite || value < minimum) {
    throw FormatException('Invalid field: $key');
  }
  return value.toInt();
}

DateTime? apiOptionalDate(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toUtc() : null;

DateTime apiDate(Map<String, dynamic> json, String key) {
  final value = apiOptionalDate(json[key]);
  if (value == null) throw FormatException('Invalid field: $key');
  return value;
}

/// Most newer endpoints answer `{ "status": "success", "data": ... }`; others
/// (history, catalog) return the value directly, so callers choose.
Object? apiEnvelopeData(Object? body) {
  final json = apiObject(body);
  final status = json['status'];
  if (status != null && status != 'success') {
    throw const FormatException('Unexpected response status field');
  }
  if (!json.containsKey('data')) throw const FormatException('Missing data');
  return json['data'];
}

/// Sends one request and maps every failure to [ApiFailure].
///
/// [success] lists the statuses the endpoint documents. Anything else, even
/// another 2xx, is reported as an unreadable response rather than guessed at.
/// Endpoints documented as `204 No Content` must not have their body decoded:
/// callers simply ignore [Response.data].
Future<Response<Object?>> sendApi(
  Dio dio,
  String method,
  String path, {
  Map<String, dynamic>? query,
  Object? body,
  Set<int> success = const {200},
  ApiMessages messages = ApiMessages.content,
  String? expectedUserId,
  Map<String, dynamic>? headers,
}) async {
  try {
    final response = await dio.request<Object?>(
      path,
      data: body,
      queryParameters: query,
      options: Options(
        method: method,
        headers: headers,
        extra: {apiExpectedUserKey: ?expectedUserId},
      ),
    );
    if (!success.contains(response.statusCode)) {
      throw const FormatException('Unexpected response status');
    }
    return response;
  } catch (error) {
    throw ApiFailure.from(error, messages: messages);
  }
}
