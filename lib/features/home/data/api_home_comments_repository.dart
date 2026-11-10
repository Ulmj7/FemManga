import 'package:dio/dio.dart';

import '../../../core/comments/comment_models.dart';
import '../../../core/home_feed_data.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/api_json.dart';

typedef HomeCommentsPage = ({List<ReaderNote> items, String? nextCursor});

/// Admin-selected public comments. This client must never attach credentials.
class ApiHomeCommentsRepository {
  ApiHomeCommentsRepository(this.client);
  final Dio client;

  Future<HomeCommentsPage> fetch({String? cursor, int limit = 20}) async {
    if (limit < 1 || limit > 50 || (cursor != null && !isUuid(cursor))) {
      throw const ApiFailure('Хуудасны зааг болон хэмжээг шалгана уу.');
    }
    final response = await sendApi(
      client,
      'GET',
      'comments/home',
      query: {'cursor': ?cursor, 'limit': limit},
      messages: ApiMessages.comments,
    );
    try {
      final body = apiObject(response.data);
      if (body['status'] != 'success') {
        throw const FormatException('Unexpected home comments status');
      }
      final data = apiObject(apiEnvelopeData(body));
      final next = data['nextCursor'];
      if (!data.containsKey('nextCursor') ||
          (next != null && (next is! String || !isUuid(next)))) {
        throw const FormatException('Invalid home comments cursor');
      }
      return (
        items: [for (final row in apiList(data['comments'])) ?_note(row)],
        nextCursor: next as String?,
      );
    } on FormatException catch (error) {
      throw ApiFailure.from(error, messages: ApiMessages.comments);
    }
  }
}

ReaderNote? _note(Object? value) {
  try {
    final row = apiObject(value);
    final series = apiObject(row['series']);
    if (row['isDeleted'] == true ||
        row['parentId'] != null ||
        series['isAdult'] == true) {
      return null;
    }
    final user = apiObject(row['user']);
    final target = CommentTargetType.parse(row['targetType']);
    final targetId = apiString(row, 'targetId');
    final seriesId = apiString(series, 'id');
    if (target == CommentTargetType.series && targetId != seriesId) {
      throw const FormatException('Home comment series identity mismatch');
    }
    return ReaderNote(
      id: apiString(row, 'id'),
      userId: apiString(user, 'id'),
      displayName: apiString(user, 'name'),
      comment: unescapeServerText(apiString(row, 'content')),
      mangaId: seriesId,
      mangaTitle: apiString(series, 'title'),
      avatarAssetPath: apiImageUrl(user['avatar']),
      mangaCoverAssetPath: apiImageUrl(series['posterImage']),
      createdAt: apiDate(row, 'createdAt'),
      chapterId: target == CommentTargetType.episode ? targetId : null,
    );
  } on FormatException {
    // An unusable display row must not discard other selected comments.
    return null;
  }
}
