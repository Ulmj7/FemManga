import 'package:flutter/foundation.dart';

import '../network/api_json.dart';

/// `targetType` of `GET /comments` and `POST /comments`.
enum CommentTargetType {
  series('SERIES'),
  episode('EPISODE');

  const CommentTargetType(this.wire);
  final String wire;

  static CommentTargetType parse(Object? value) {
    for (final type in values) {
      if (type.wire == value) return type;
    }
    throw const FormatException('Unknown comment target type');
  }
}

/// What a thread of comments is attached to: a series, or one chapter of it.
@immutable
class CommentTarget {
  const CommentTarget(this.type, this.id);
  const CommentTarget.series(String id) : this(CommentTargetType.series, id);
  const CommentTarget.episode(String id) : this(CommentTargetType.episode, id);

  final CommentTargetType type;
  final String id;

  String get key => '${type.wire}:$id';

  @override
  bool operator ==(Object other) =>
      other is CommentTarget && other.type == type && other.id == id;

  @override
  int get hashCode => Object.hash(type, id);

  @override
  String toString() => key;
}

@immutable
class CommentAuthor {
  const CommentAuthor({required this.id, required this.name, this.avatar});

  /// Both fields are documented only as "an object". These are the ones the
  /// API returns; anything missing degrades to an anonymous author.
  factory CommentAuthor.fromJson(Object? value, {String? fallbackId}) {
    final json = value is Map ? Map<String, dynamic>.from(value) : const {};
    return CommentAuthor(
      id: apiOptionalString(json['id']) ?? fallbackId ?? '',
      name: apiOptionalString(json['name']) ?? 'Хэрэглэгч',
      avatar: apiOptionalString(json['avatar']),
    );
  }

  final String id, name;
  final String? avatar;
}

/// One comment or reply as served by the API.
@immutable
class ApiComment {
  const ApiComment({
    required this.id,
    required this.content,
    required this.targetType,
    required this.targetId,
    required this.createdAt,
    required this.author,
    this.parentId,
    this.replyToUserId,
    this.replyToName,
    this.reactionCount = 0,
    this.replyCount = 0,
    this.hasHearted = false,
    this.isDeleted = false,
    this.updatedAt,
    this.replies = const [],
  });

  factory ApiComment.fromJson(Object? value) {
    final json = apiObject(value);
    final userId = apiOptionalString(json['userId']);
    final replies = json['replies'] is List
        ? apiObjects(json['replies']).map(ApiComment.fromJson).toList()
        : const <ApiComment>[];
    final replyTo = json['replyToUser'];
    final author = CommentAuthor.fromJson(json['user'], fallbackId: userId);
    return ApiComment(
      id: apiString(json, 'id'),
      // A soft-deleted comment may arrive with no text at all.
      content: json['content'] is String
          ? unescapeServerText(json['content'] as String)
          : '',
      targetType: CommentTargetType.parse(json['targetType']),
      targetId: apiString(json, 'targetId'),
      createdAt: apiDate(json, 'createdAt'),
      updatedAt: apiOptionalDate(json['updatedAt']),
      author: CommentAuthor(
        id: userId ?? author.id,
        name: author.name,
        avatar: author.avatar,
      ),
      parentId: apiOptionalString(json['parentId']),
      replyToUserId:
          apiOptionalString(json['replyToUserId']) ??
          (replyTo is Map ? apiOptionalString(replyTo['id']) : null),
      replyToName: replyTo is Map ? apiOptionalString(replyTo['name']) : null,
      reactionCount:
          apiOptionalInt(json['reactionCount'])?.clamp(0, 1 << 30) ?? 0,
      replyCount:
          apiOptionalInt(json['replyCount'])?.clamp(0, 1 << 30) ??
          replies.length,
      hasHearted: json['hasHearted'] == true,
      isDeleted: json['isDeleted'] == true,
      replies: replies,
    );
  }

  final String id, content, targetId;
  final CommentTargetType targetType;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final CommentAuthor author;

  /// Set on replies: the top-level comment they belong to.
  final String? parentId;

  /// Set on a reply to a specific person in the thread.
  final String? replyToUserId, replyToName;
  final int reactionCount, replyCount;
  final bool hasHearted, isDeleted;

  /// The preview of replies that comes with a top-level comment.
  final List<ApiComment> replies;

  bool get isReply => parentId != null;

  /// The person who wrote it, which is how ownership is decided. The API does
  /// not say who may edit, so the UI offers it only on the viewer's own text.
  String get authorId => author.id;

  ApiComment copyWith({
    String? content,
    int? reactionCount,
    int? replyCount,
    bool? hasHearted,
    bool? isDeleted,
    DateTime? updatedAt,
    List<ApiComment>? replies,
  }) => ApiComment(
    id: id,
    content: content ?? this.content,
    targetType: targetType,
    targetId: targetId,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    author: author,
    parentId: parentId,
    replyToUserId: replyToUserId,
    replyToName: replyToName,
    reactionCount: reactionCount ?? this.reactionCount,
    replyCount: replyCount ?? this.replyCount,
    hasHearted: hasHearted ?? this.hasHearted,
    isDeleted: isDeleted ?? this.isDeleted,
    replies: replies ?? this.replies,
  );
}

/// One page of comments or replies. `nextCursor == null` ends the list.
@immutable
class CommentPage {
  const CommentPage(this.items, this.nextCursor);

  factory CommentPage.fromBody(Object? body, {required String listKey}) {
    final data = apiObject(apiEnvelopeData(body));
    final cursor = data['nextCursor'];
    if (cursor != null && cursor is! String) {
      throw const FormatException('Invalid cursor');
    }
    return CommentPage(
      apiObjects(data[listKey]).map(ApiComment.fromJson).toList(),
      cursor is String && cursor.isNotEmpty ? cursor : null,
    );
  }

  final List<ApiComment> items;
  final String? nextCursor;
}

/// `POST /comments/{id}/reactions/heart`: the state after the toggle.
@immutable
class HeartResult {
  const HeartResult({
    required this.commentId,
    required this.reactionCount,
    required this.hasHearted,
    this.targetId,
    this.parentId,
  });

  factory HeartResult.fromBody(Object? body) {
    final data = apiObject(apiEnvelopeData(body));
    if (data['hasHearted'] is! bool) {
      throw const FormatException('Missing hasHearted');
    }
    return HeartResult(
      commentId: apiString(data, 'commentId'),
      reactionCount: apiInt(data, 'reactionCount'),
      hasHearted: data['hasHearted'] as bool,
      targetId: apiOptionalString(data['targetId']),
      parentId: apiOptionalString(data['parentId']),
    );
  }

  final String commentId;
  final int reactionCount;
  final bool hasHearted;
  final String? targetId, parentId;
}
