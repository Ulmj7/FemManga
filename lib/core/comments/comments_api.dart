import 'package:dio/dio.dart';

import '../network/api_failure.dart';
import '../network/api_json.dart';
import 'comment_models.dart';

/// The six documented `/comments` endpoints.
///
/// Paths are relative to the configured API base URL (which already ends in
/// `/api`). Reading uses the optional-bearer client, so a signed-in viewer gets
/// their own `hasHearted`; every write uses the required-bearer client.
class CommentsApi {
  CommentsApi({required this.reader, required this.writer, this.currentUserId});

  final Dio reader, writer;

  /// The signed-in account. A write is bound to it, so it can never pick up a
  /// different account's token if the session changes while it is in flight.
  final String? Function()? currentUserId;

  /// Documented default. The server rejects anything above 50.
  static const defaultLimit = 20;
  static const maxLimit = 50;

  static int _limit(int limit) => limit.clamp(1, maxLimit);

  /// The account a write is made for; null only when no resolver is supplied.
  String? _writer() {
    final id = currentUserId?.call();
    if (currentUserId != null && id == null) {
      throw const ApiFailure('Дахин нэвтэрнэ үү.', statusCode: 401);
    }
    return id;
  }

  Future<CommentPage> list(
    CommentTarget target, {
    String? cursor,
    int limit = defaultLimit,
  }) async {
    final response = await sendApi(
      reader,
      'GET',
      'comments',
      query: {
        'targetType': target.type.wire,
        'targetId': target.id,
        'cursor': ?cursor,
        'limit': _limit(limit),
      },
      messages: ApiMessages.comments,
    );
    return _page(response.data, 'comments');
  }

  Future<CommentPage> replies(
    String parentId, {
    String? cursor,
    int limit = defaultLimit,
  }) async {
    final response = await sendApi(
      reader,
      'GET',
      'comments/${Uri.encodeComponent(parentId)}/replies',
      query: {'cursor': ?cursor, 'limit': _limit(limit)},
      messages: ApiMessages.comments,
    );
    return _page(response.data, 'replies');
  }

  CommentPage _page(Object? body, String key) {
    try {
      return CommentPage.fromBody(body, listKey: key);
    } on FormatException catch (error) {
      throw ApiFailure.from(error, messages: ApiMessages.comments);
    }
  }

  /// Posts a comment, or a reply when [parentId] is given. A reply to a reply
  /// names its thread's top-level comment as [parentId] and the person being
  /// answered as [replyToUserId]; a reply needs both.
  Future<ApiComment> create({
    required CommentTarget target,
    required String content,
    String? parentId,
    String? replyToUserId,
  }) async {
    final text = content.trim();
    if (text.isEmpty) {
      throw const ApiFailure('Сэтгэгдлээ бичнэ үү.');
    }
    // A reply needs both; a lone `replyToUserId` is refused too. Not sent, so
    // it does not spend one of the five writes a minute the server allows.
    if ((parentId == null) != (replyToUserId == null)) {
      throw const ApiFailure('Хариу бичих хэрэглэгч тодорхойгүй байна.');
    }
    final response = await sendApi(
      writer,
      'POST',
      'comments',
      body: {
        'content': text,
        'targetType': target.type.wire,
        'targetId': target.id,
        'parentId': ?parentId,
        'replyToUserId': ?replyToUserId,
      },
      success: const {200, 201},
      messages: ApiMessages.comments,
      expectedUserId: _writer(),
    );
    return _comment(response.data);
  }

  Future<ApiComment> update(String id, String content) async {
    final text = content.trim();
    if (text.isEmpty) {
      throw const ApiFailure('Сэтгэгдлээ бичнэ үү.');
    }
    final response = await sendApi(
      writer,
      'PATCH',
      'comments/${Uri.encodeComponent(id)}',
      body: {'content': text},
      messages: ApiMessages.comments,
      expectedUserId: _writer(),
    );
    return _comment(response.data);
  }

  /// `204 No Content`: the body is never decoded.
  Future<void> delete(String id) async {
    await sendApi(
      writer,
      'DELETE',
      'comments/${Uri.encodeComponent(id)}',
      success: const {200, 204},
      messages: ApiMessages.comments,
      expectedUserId: _writer(),
    );
  }

  /// Adds the viewer's heart, or removes it if it is already there. This is a
  /// toggle: repeating it flips the state again, so it is never retried
  /// automatically (only the shared 401 re-authentication replay applies).
  Future<HeartResult> toggleHeart(String id) async {
    final response = await sendApi(
      writer,
      'POST',
      'comments/${Uri.encodeComponent(id)}/reactions/heart',
      success: const {200, 201},
      messages: ApiMessages.comments,
      expectedUserId: _writer(),
    );
    try {
      final result = HeartResult.fromBody(response.data);
      // An answer about another comment must not be applied to this one.
      if (result.commentId.toLowerCase() != id.toLowerCase()) {
        throw const FormatException('Heart result for another comment');
      }
      return result;
    } on FormatException catch (error) {
      throw ApiFailure.from(error, messages: ApiMessages.comments);
    }
  }

  ApiComment _comment(Object? body) {
    try {
      return ApiComment.fromJson(apiEnvelopeData(body));
    } on FormatException catch (error) {
      throw ApiFailure.from(error, messages: ApiMessages.comments);
    }
  }
}
