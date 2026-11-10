import 'package:dio/dio.dart';

/// Fallback wording used only when the server sends no `message`. A server
/// message is always preferred because the API documents that it is meant to be
/// shown to the user.
class ApiMessages {
  const ApiMessages({
    required this.notFound,
    required this.forbidden,
    required this.unauthorized,
    required this.rateLimited,
    required this.generic,
    this.unknown,
    this.badRequest,
    this.conflict,
    this.unavailable,
  });

  final String notFound, forbidden, unauthorized, rateLimited, generic;

  /// For failures that are not HTTP errors at all. Defaults to [generic].
  final String? unknown;

  /// Statuses a feature documents beyond the common set. When absent they
  /// fall back to [generic], exactly as before they were introduced.
  final String? badRequest, conflict, unavailable;

  /// Catalog and Reader wording.
  static const content = ApiMessages(
    notFound: 'Манга эсвэл бүлэг олдсонгүй.',
    forbidden: 'Энэ контентыг унших эрх хүрэлцэхгүй байна.',
    unauthorized: 'Дахин нэвтэрнэ үү.',
    rateLimited: 'Хэт олон хүсэлт илгээлээ. Түр хүлээгээд дахин оролдоно уу.',
    generic: 'Контент ачаалж чадсангүй. Холболтоо шалгаад дахин оролдоно уу.',
    unknown: 'Контент ачаалж чадсангүй. Дахин оролдоно уу.',
  );

  static const comments = ApiMessages(
    notFound: 'Сэтгэгдэл эсвэл контент олдсонгүй.',
    forbidden: 'Энэ үйлдлийг хийх эрхгүй байна.',
    unauthorized: 'Дахин нэвтэрнэ үү.',
    rateLimited: 'Хэт олон хүсэлт илгээлээ. Түр хүлээгээд дахин оролдоно уу.',
    badRequest: 'Оруулсан мэдээллээ шалгаад дахин оролдоно уу.',
    generic: 'Сэтгэгдэлтэй холбогдож чадсангүй. Холболтоо шалгаад дахин оролдоно уу.',
  );

  static const chat = ApiMessages(
    notFound: 'Өрөө эсвэл мессеж олдсонгүй.',
    forbidden: 'Чатад Premium эсвэл staff эрхтэй хэрэглэгч оролцох боломжтой.',
    unauthorized: 'Дахин нэвтэрнэ үү.',
    rateLimited: 'Хэт олон хүсэлт илгээлээ. Түр хүлээгээд дахин оролдоно уу.',
    badRequest: 'Оруулсан мэдээллээ шалгаад дахин оролдоно уу.',
    unavailable: 'Чат түр хаалттай байна. Дараа дахин оролдоно уу.',
    generic: 'Чаттай холбогдож чадсангүй. Холболтоо шалгаад дахин оролдоно уу.',
  );

  static const audio = ApiMessages(
    notFound: 'Энэ бүлгийн дуу олдсонгүй.',
    forbidden: 'Энэ бүлгийн дууг тоглуулах эрх хүрэлцэхгүй байна.',
    unauthorized: 'Дуу сонсохын тулд нэвтэрнэ үү.',
    rateLimited: 'Хэт олон хүсэлт илгээлээ. Түр хүлээгээд дахин оролдоно уу.',
    badRequest: 'Дууны мэдээлэл буруу байна.',
    conflict: 'Дуу бэлэн болоогүй байна. Түр хүлээгээд дахин оролдоно уу.',
    unavailable: 'Дуу түр ашиглах боломжгүй байна.',
    generic: 'Дуу ачаалж чадсангүй. Холболтоо шалгаад дахин оролдоно уу.',
  );

  static const schedule = ApiMessages(
    notFound: 'Хуваарь олдсонгүй.',
    forbidden: 'Хуваарийг харах эрх хүрэлцэхгүй байна.',
    unauthorized: 'Дахин нэвтэрнэ үү.',
    rateLimited: 'Хэт олон хүсэлт илгээлээ. Түр хүлээгээд дахин оролдоно уу.',
    badRequest: 'Хуваарийн хүсэлт буруу байна.',
    generic: 'Хуваарь ачаалж чадсангүй. Холболтоо шалгаад дахин оролдоно уу.',
  );

  static const shortVideos = ApiMessages(
    notFound: 'Видео олдсонгүй.',
    forbidden: 'Энэ видеог үзэх эрх хүрэлцэхгүй байна.',
    unauthorized: 'Дахин нэвтэрнэ үү.',
    rateLimited: 'Хэт олон хүсэлт илгээлээ. Түр хүлээгээд дахин оролдоно уу.',
    badRequest: 'Видеоны хүсэлт буруу байна.',
    unavailable: 'Богино видео түр ашиглах боломжгүй байна.',
    generic:
        'Богино видео ачаалж чадсангүй. Холболтоо шалгаад дахин оролдоно уу.',
  );

  static const history = ApiMessages(
    notFound: 'Бүлэг олдсонгүй.',
    forbidden: 'Энэ бүлгийн түүхийг хадгалах эрх хүрэлцэхгүй байна.',
    unauthorized: 'Дахин нэвтэрнэ үү.',
    rateLimited: 'Хэт олон хүсэлт илгээлээ. Түр хүлээгээд дахин оролдоно уу.',
    badRequest: 'Уншсан түүхийн мэдээлэл буруу байна.',
    generic: 'Уншсан түүхтэй холбогдож чадсангүй.',
  );
}

/// Displayable API error without request headers, bodies, or credentials.
class ApiFailure implements Exception {
  const ApiFailure(
    this.message, {
    this.statusCode,
    this.code,
    this.details = const {},
    this.retryAfter,
  });
  final String message;
  final int? statusCode;
  final String? code;

  /// The server's `details` object (for validation errors). Display
  /// [message], not this, unless a feature knows what it contains.
  final Map<String, dynamic> details;

  /// A 429's `Retry-After`, when the server sent one.
  final Duration? retryAfter;

  factory ApiFailure.from(
    Object error, {
    ApiMessages messages = ApiMessages.content,
  }) {
    if (error is ApiFailure) return error;
    if (error is DioException) {
      if (error.error is ApiFailure) return error.error! as ApiFailure;
      final data = error.response?.data;
      final message = data is Map ? data['message'] : null;
      final code = data is Map ? data['code'] : null;
      final details = data is Map ? data['details'] : null;
      final status = error.response?.statusCode;
      final seconds = int.tryParse(
        error.response?.headers.value('retry-after') ?? '',
      );
      return ApiFailure(
        message is String && message.trim().isNotEmpty
            ? message.trim()
            : switch (status) {
                404 => messages.notFound,
                403 => messages.forbidden,
                401 => messages.unauthorized,
                429 => messages.rateLimited,
                400 => messages.badRequest ?? messages.generic,
                409 => messages.conflict ?? messages.generic,
                503 => messages.unavailable ?? messages.generic,
                _ => messages.generic,
              },
        statusCode: status,
        code: code is String ? code : null,
        details: details is Map ? Map<String, dynamic>.from(details) : const {},
        retryAfter: seconds != null && seconds >= 0
            ? Duration(seconds: seconds)
            : null,
      );
    }
    if (error is FormatException) {
      return const ApiFailure('Серверийн хариуг уншиж чадсангүй.');
    }
    return ApiFailure(messages.unknown ?? messages.generic);
  }

  @override
  String toString() => message;
}

/// Status helpers live in an extension because [ApiFailure] is also implemented
/// by other failure types, which would otherwise have to repeat them.
extension ApiFailureStatus on ApiFailure {
  bool get isBadRequest => statusCode == 400;
  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;
  bool get isNotFound => statusCode == 404;
  bool get isConflict => statusCode == 409;
  bool get isRateLimited => statusCode == 429;
  bool get isUnavailable => statusCode == 503;

  /// The request may or may not have been applied: no response arrived, or a
  /// gateway/server error did. Writes that toggle state must not be repeated
  /// blindly after this.
  bool get outcomeUnknown => statusCode == null || statusCode! >= 500;

  /// The server answered and refused the request itself. Repeating the same
  /// request will fail the same way, so queued work should be dropped.
  bool get isPermanentRejection =>
      const {400, 403, 404, 409, 422}.contains(statusCode);
}
