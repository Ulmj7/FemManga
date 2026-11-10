import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/network/api_json.dart';

/// An absolute `http(s)` URL, or `null`. Nothing else is trusted as an image.
String? _absoluteUrl(Object? value) {
  final text = apiOptionalString(value)?.trim();
  final uri = text == null ? null : Uri.tryParse(text);
  return uri != null &&
          const {'http', 'https'}.contains(uri.scheme) &&
          uri.host.isNotEmpty
      ? text
      : null;
}

/// Turns a room `thumbnail` into a URL the app can load.
///
/// The API serves it relative to the **web frontend** (`/images/...`), never
/// to the API server, so a relative path is joined to [webOrigin] and, without
/// one, is left out rather than guessed at.
String? resolveChatThumbnail(Object? value, Uri? webOrigin) {
  final text = apiOptionalString(value)?.trim();
  if (text == null) return null;
  final absolute = _absoluteUrl(text);
  if (absolute != null) return absolute;
  // `//host/path` and `images/x.png` have no documented meaning.
  if (!text.startsWith('/') || text.startsWith('//')) return null;
  if (webOrigin == null) return null;
  return webOrigin.resolve(text).toString();
}

/// A room as `GET /chat/series` lists it and `GET /chat/series/{id}` describes
/// it. The API documents these only as "an object": it names `id`,
/// `thumbnail` and `memberCount`. A title is read when the server sends one;
/// otherwise the catalogue names the room.
@immutable
class ChatRoomSummary {
  const ChatRoomSummary({
    required this.id,
    this.title,
    this.thumbnailUrl,
    this.memberCount,
  });

  factory ChatRoomSummary.fromJson(
    Object? value, {
    Uri? webOrigin,
    String? fallbackId,
  }) {
    final json = apiObject(value);
    final id = apiOptionalString(json['id']) ?? fallbackId;
    if (id == null) throw const FormatException('Missing field: id');
    return ChatRoomSummary(
      id: id,
      title:
          apiOptionalString(json['title']) ?? apiOptionalString(json['name']),
      thumbnailUrl: resolveChatThumbnail(json['thumbnail'], webOrigin),
      memberCount: apiOptionalInt(json['memberCount'])?.clamp(0, 1 << 30),
    );
  }

  final String id;
  final String? title;
  final String? thumbnailUrl;
  final int? memberCount;
}

/// One message as the chat endpoints serve it. `user` and `replyTo` are
/// documented only as "an object": what is read from them is optional, and an
/// author the server does not identify stays anonymous.
@immutable
class ChatApiMessage {
  const ChatApiMessage({
    required this.id,
    required this.content,
    required this.createdAt,
    this.authorId = '',
    this.authorName = 'Хэрэглэгч',
    this.authorAvatar,
    this.replyToId,
    this.replyName,
    this.replyText,
  });

  factory ChatApiMessage.fromJson(Object? value) {
    final json = apiObject(value);
    final user = json['user'] is Map
        ? apiObject(json['user'])
        : const <String, dynamic>{};
    final reply = json['replyTo'] is Map ? apiObject(json['replyTo']) : null;
    final replyUser = reply?['user'] is Map
        ? apiObject(reply!['user'])
        : const <String, dynamic>{};
    return ChatApiMessage(
      id: apiString(json, 'id'),
      content: json['content'] is String
          ? unescapeServerText(json['content'] as String)
          : '',
      createdAt: apiDate(json, 'createdAt'),
      authorId:
          apiOptionalString(user['id']) ??
          apiOptionalString(json['userId']) ??
          '',
      authorName: apiOptionalString(user['name']) ?? 'Хэрэглэгч',
      authorAvatar: _absoluteUrl(user['avatar']),
      replyToId:
          apiOptionalString(reply?['id']) ??
          apiOptionalString(json['replyToId']),
      // The server names the author of the quoted message in `userName`.
      replyName:
          apiOptionalString(reply?['userName']) ??
          apiOptionalString(replyUser['name']),
      replyText: reply?['content'] is String
          ? unescapeServerText(reply!['content'] as String)
          : null,
    );
  }

  final String id, content, authorId, authorName;
  final DateTime createdAt;
  final String? authorAvatar, replyToId, replyName, replyText;
}

/// One page of history. `nextCursor == null` ends it.
@immutable
class ChatMessagePage {
  const ChatMessagePage(this.items, this.nextCursor);

  factory ChatMessagePage.fromBody(Object? body) {
    final data = apiObject(apiEnvelopeData(body));
    final cursor = data['nextCursor'];
    if (cursor != null && cursor is! String) {
      throw const FormatException('Invalid cursor');
    }
    return ChatMessagePage(
      apiObjects(data['messages']).map(ChatApiMessage.fromJson).toList(),
      cursor is String && cursor.isNotEmpty ? cursor : null,
    );
  }

  final List<ChatApiMessage> items;
  final String? nextCursor;
}

/// The five documented `/chat` endpoints.
///
/// Every one needs a signed-in Premium or staff account, so [client] is the
/// required-bearer client, and each request is bound to the account it was made
/// for: it can never pick up another account's token if the session changes
/// while it is in flight.
///
/// Sending is never repeated automatically: the API warns that a repeated POST
/// can create a second message. Only the shared 401 re-authentication replay
/// applies, and that request was refused before it could be saved.
class ChatApi {
  ChatApi({required this.client, this.webOrigin, this.currentUserId});

  final Dio client;

  /// Where relative room thumbnails are served from (not the API origin).
  final Uri? webOrigin;
  final String? Function()? currentUserId;

  /// `content` is 1–500 characters.
  static const maxContentLength = 500;

  /// Documented default is 30; the cap is a safe bound, not a documented one.
  static const maxPageSize = 50;

  String? _owner() {
    final id = currentUserId?.call();
    if (currentUserId != null && id == null) {
      throw const ApiFailure('Дахин нэвтэрнэ үү.', statusCode: 401);
    }
    return id;
  }

  static String _segment(String id) {
    final value = id.trim();
    if (value.isEmpty) {
      throw const ApiFailure('Өрөөний ID буруу байна.', statusCode: 400);
    }
    return Uri.encodeComponent(value);
  }

  T _parse<T>(T Function() read) {
    try {
      return read();
    } on FormatException catch (error) {
      throw ApiFailure.from(error, messages: ApiMessages.chat);
    }
  }

  /// `GET /chat/series`: the unified room (`global`) and the series rooms.
  Future<List<ChatRoomSummary>> rooms() async {
    final response = await sendApi(
      client,
      'GET',
      'chat/series',
      messages: ApiMessages.chat,
      expectedUserId: _owner(),
    );
    return _parse(
      () => [
        for (final row in apiList(apiEnvelopeData(response.data)))
          ChatRoomSummary.fromJson(row, webOrigin: webOrigin),
      ],
    );
  }

  /// `GET /chat/series/{seriesId}`: room details with `memberCount`.
  Future<ChatRoomSummary> room(String seriesId) async {
    final id = seriesId.trim();
    final response = await sendApi(
      client,
      'GET',
      'chat/series/${_segment(id)}',
      messages: ApiMessages.chat,
      expectedUserId: _owner(),
    );
    return _parse(() {
      final room = ChatRoomSummary.fromJson(
        apiEnvelopeData(response.data),
        webOrigin: webOrigin,
        fallbackId: id,
      );
      if (room.id == id) return room;
      // The details describe the room that was asked for, whatever `id` they
      // carry, and the repository keys the room by the id it asked with.
      return ChatRoomSummary(
        id: id,
        title: room.title,
        thumbnailUrl: room.thumbnailUrl,
        memberCount: room.memberCount,
      );
    });
  }

  /// `GET /chat/series/{seriesId}/messages`. The first page has no [cursor];
  /// later pages pass the previous page's `nextCursor`. [limit] is left to the
  /// server's default when omitted.
  Future<ChatMessagePage> messages(
    String seriesId, {
    String? cursor,
    int? limit,
  }) async {
    final response = await sendApi(
      client,
      'GET',
      'chat/series/${_segment(seriesId)}/messages',
      query: {'cursor': ?cursor, 'limit': ?limit?.clamp(1, maxPageSize)},
      messages: ApiMessages.chat,
      expectedUserId: _owner(),
    );
    return _parse(() => ChatMessagePage.fromBody(response.data));
  }

  /// `POST /chat/series/{seriesId}/messages`. Answers [replyToId] when given.
  /// Returns the saved message.
  Future<ChatApiMessage> send(
    String seriesId, {
    required String content,
    String? replyToId,
  }) async {
    final text = content.trim();
    if (text.isEmpty) throw const ApiFailure('Мессежээ бичнэ үү.');
    if (text.length > maxContentLength) {
      throw const ApiFailure(
        'Мессеж $maxContentLength тэмдэгтээс ихгүй байна.',
      );
    }
    if (replyToId != null && !isUuid(replyToId)) {
      throw const ApiFailure(
        'Хариулах мессежийн ID буруу байна.',
        statusCode: 400,
      );
    }
    final response = await sendApi(
      client,
      'POST',
      'chat/series/${_segment(seriesId)}/messages',
      body: {'content': text, 'replyToId': ?replyToId},
      success: const {200, 201},
      messages: ApiMessages.chat,
      expectedUserId: _owner(),
    );
    return _parse(
      () => ChatApiMessage.fromJson(apiEnvelopeData(response.data)),
    );
  }

  /// `DELETE /chat/messages/{id}`, `204 No Content`: the body is never decoded.
  Future<void> deleteMessage(String id) async {
    if (!isUuid(id)) {
      throw const ApiFailure('Мессежийн ID буруу байна.', statusCode: 400);
    }
    await sendApi(
      client,
      'DELETE',
      'chat/messages/${Uri.encodeComponent(id)}',
      success: const {200, 204},
      messages: ApiMessages.chat,
      expectedUserId: _owner(),
    );
  }
}
