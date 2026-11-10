import 'package:dio/dio.dart';

import '../../../core/network/api_failure.dart';

/// Safe UI error. Request bodies and credentials are never included.
class AuthFailure implements Exception, ApiFailure {
  const AuthFailure(
    this.message, {
    this.code,
    this.statusCode,
    this.details = const {},
    this.retryAfter,
  });

  @override
  final String message;
  @override
  final String? code;
  @override
  final int? statusCode;
  @override
  final Map<String, dynamic> details;
  @override
  final Duration? retryAfter;

  static const expired = AuthFailure(
    'Нэвтрэх хугацаа дууссан. Дахин нэвтэрнэ үү.',
    code: 'SESSION_EXPIRED',
    statusCode: 401,
  );
  static const protocol = AuthFailure(
    'Серверийн хариуг уншиж чадсангүй. Дахин оролдоно уу.',
    code: 'INVALID_RESPONSE',
  );
  static const storage = AuthFailure(
    'Нэвтрэх мэдээллийг төхөөрөмж дээр хадгалж чадсангүй. Дахин оролдоно уу.',
    code: 'SECURE_STORAGE_FAILED',
  );

  factory AuthFailure.from(Object error) {
    if (error is AuthFailure) return error;
    if (error is DioException) {
      if (error.error is AuthFailure) return error.error! as AuthFailure;
      final status = error.response?.statusCode;
      final data = error.response?.data;
      final message = data is Map ? data['message'] : null;
      final code = data is Map ? data['code'] : null;
      final rawDetails = data is Map ? data['details'] : null;
      final details = rawDetails is Map<String, dynamic>
          ? rawDetails
          : const <String, dynamic>{};
      // A validation 400 has only a generic `message`; the reason is in `issues`.
      final issues = details['issues'];
      final issue = issues is List && issues.isNotEmpty ? issues.first : null;
      final reason = issue is Map ? issue['message'] : null;
      final seconds = int.tryParse(
        error.response?.headers.value('retry-after') ?? '',
      );
      return AuthFailure(
        reason is String && reason.trim().isNotEmpty
            ? reason.trim()
            : message is String && message.trim().isNotEmpty
            ? message.trim()
            : switch (status) {
                400 => 'Оруулсан мэдээллээ шалгаад дахин оролдоно уу.',
                401 => 'Нэвтрэх мэдээлэл эсвэл session хүчингүй байна.',
                429 =>
                  'Хэт олон хүсэлт илгээлээ. Түр хүлээгээд дахин оролдоно уу.',
                _ => 'Сервертэй холбогдож чадсангүй. Интернэтээ шалгаад дахин оролдоно уу.',
              },
        statusCode: status,
        code: code is String ? code : null,
        details: details,
        retryAfter: seconds != null && seconds >= 0
            ? Duration(seconds: seconds)
            : null,
      );
    }
    if (error is FormatException) return AuthFailure.protocol;
    return const AuthFailure('Алдаа гарлаа. Дахин оролдоно уу.');
  }

  @override
  String toString() => message;
}

String authErrorMessage(Object error, String fallback) =>
    error is AuthFailure ? error.message : fallback;
