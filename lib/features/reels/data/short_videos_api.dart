import 'package:dio/dio.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/network/api_json.dart';

/// One video of `GET /short-videos/feed`.
///
/// Counts are null when the server does not say, never invented.
class ShortVideo {
  const ShortVideo({
    required this.id,
    required this.playbackUrl,
    required this.seriesId,
    required this.seriesTitle,
    this.seriesThumbnail,
    this.description,
    this.durationSeconds,
    this.width,
    this.height,
    this.likeCount,
    this.viewCount,
    this.hasLiked = false,
    this.publishedAt,
  });

  final String id, playbackUrl, seriesId, seriesTitle;
  final String? seriesThumbnail, description;
  final int? width, height, likeCount, viewCount;

  /// The probed length, which is not a whole number of seconds.
  final double? durationSeconds;

  /// The viewer's own like; always false for a guest.
  final bool hasLiked;
  final DateTime? publishedAt;

  /// The same video after a like or unlike; [likeCount] stays when unknown.
  ShortVideo withLike({required bool hasLiked, int? likeCount}) => ShortVideo(
    id: id,
    playbackUrl: playbackUrl,
    seriesId: seriesId,
    seriesTitle: seriesTitle,
    seriesThumbnail: seriesThumbnail,
    description: description,
    durationSeconds: durationSeconds,
    width: width,
    height: height,
    likeCount: likeCount ?? this.likeCount,
    viewCount: viewCount,
    hasLiked: hasLiked,
    publishedAt: publishedAt,
  );
}

typedef ShortVideoPage = ({List<ShortVideo> videos, String? nextCursor});

/// The answer to a reported view: whether this one was counted, and the total.
typedef ShortVideoView = ({bool counted, int viewCount});

/// `GET /short-videos/feed`, the guest-readable vertical video feed.
///
/// The server shuffles up to 500 recent videos once, keeps that order for 30
/// minutes and pages through it with an opaque `nextCursor`. A cursor past
/// that is a 410 `FEED_SESSION_EXPIRED`: ask again without one. The feed is
/// off (503 `SHORT_VIDEO_DISABLED`) on api-dev, so nothing here has met a real
/// payload yet. The Reel tab reads it through `ShortVideoFeed`.
/// The single-video route answers with the same video object.
class ShortVideosApi {
  ShortVideosApi({
    required this.client,
    required this.authenticated,
    this.currentUserId,
  });

  /// Optional-bearer client: `hasLiked` and the 18+ filter depend on the viewer.
  final Dio client;

  /// Required-bearer client, for the like.
  final Dio authenticated;
  final String? Function()? currentUserId;

  /// The server refuses a feed page of more than 20.
  static const maxLimit = 20;

  Future<ShortVideoPage> feed({String? cursor, int limit = 10}) async {
    if (limit < 1 || limit > maxLimit || (cursor != null && cursor.isEmpty)) {
      throw const ApiFailure('Видеоны хүсэлт буруу байна.');
    }
    final response = await sendApi(
      client,
      'GET',
      'short-videos/feed',
      query: {'cursor': ?cursor, 'limit': limit},
      messages: ApiMessages.shortVideos,
      expectedUserId: currentUserId?.call(),
    );
    try {
      final data = _data(response.data);
      final next = data['nextCursor'];
      // A missing key must not read as "the end of the feed".
      if (!data.containsKey('nextCursor') ||
          (next != null && (next is! String || next.isEmpty))) {
        throw const FormatException('Invalid short video cursor');
      }
      return (
        videos: [for (final row in apiList(data['videos'])) ?_video(row)],
        nextCursor: next as String?,
      );
    } on FormatException catch (error) {
      throw ApiFailure.from(error, messages: ApiMessages.shortVideos);
    }
  }

  /// `GET /short-videos/{id}`: one video, to open a reel by its id. A 404 means
  /// unpublished, hidden, deleted, 18+ or unknown, and does not say which.
  Future<ShortVideo> video(String id) async {
    if (!isUuid(id)) throw const ApiFailure('Видеоны хүсэлт буруу байна.');
    final response = await sendApi(
      client,
      'GET',
      'short-videos/$id',
      messages: ApiMessages.shortVideos,
      expectedUserId: currentUserId?.call(),
    );
    try {
      final video = _video(_data(response.data));
      if (video == null || video.id.toLowerCase() != id.toLowerCase()) {
        throw const FormatException('Unusable short video');
      }
      return video;
    } on FormatException catch (error) {
      throw ApiFailure.from(error, messages: ApiMessages.shortVideos);
    }
  }

  /// `PUT /short-videos/{id}/like`: idempotent, no body, adds the signed-in
  /// viewer's like. Returns the server's like count.
  Future<int> like(String id) => _setLiked(id, true);

  /// `DELETE /short-videos/{id}/like`: idempotent, no body, takes the like back.
  /// A repeat does not lower the count again.
  Future<int> unlike(String id) => _setLiked(id, false);

  /// The signed-in account a required-bearer request is made for.
  String? _owner() {
    final owner = currentUserId?.call();
    if (currentUserId != null && owner == null) {
      throw const ApiFailure('Дахин нэвтэрнэ үү.', statusCode: 401);
    }
    return owner;
  }

  /// `POST /short-videos/{id}/views`: reports [watchedMs] of playing time. The
  /// server counts a signed-in viewer once per video and UTC day, and only
  /// after 3 seconds (the whole video, when it is shorter). It is a measure
  /// the client reports, not proof.
  Future<ShortVideoView> view(String id, {required int watchedMs}) async {
    if (!isUuid(id) || watchedMs < 0) {
      throw const ApiFailure('Видеоны хүсэлт буруу байна.');
    }
    final response = await sendApi(
      authenticated,
      'POST',
      'short-videos/$id/views',
      body: {'watchedMs': watchedMs},
      messages: ApiMessages.shortVideos,
      expectedUserId: _owner(),
    );
    try {
      final data = _data(response.data);
      final count = apiInt(data, 'viewCount');
      final videoId = data['videoId'];
      if (videoId is! String ||
          videoId.toLowerCase() != id.toLowerCase() ||
          data['counted'] is! bool) {
        throw const FormatException('Invalid short video view result');
      }
      return (counted: data['counted'] as bool, viewCount: count);
    } on FormatException catch (error) {
      throw ApiFailure.from(error, messages: ApiMessages.shortVideos);
    }
  }

  Future<int> _setLiked(String id, bool liked) async {
    if (!isUuid(id)) throw const ApiFailure('Видеоны хүсэлт буруу байна.');
    final owner = _owner();
    final response = await sendApi(
      authenticated,
      liked ? 'PUT' : 'DELETE',
      'short-videos/$id/like',
      messages: ApiMessages.shortVideos,
      expectedUserId: owner,
    );
    try {
      final data = _data(response.data);
      final count = apiInt(data, 'likeCount');
      if (data['videoId'] is! String ||
          (data['videoId'] as String).toLowerCase() != id.toLowerCase() ||
          data['hasLiked'] != liked) {
        throw const FormatException('Invalid short video like acknowledgement');
      }
      return count;
    } on FormatException catch (error) {
      throw ApiFailure.from(error, messages: ApiMessages.shortVideos);
    }
  }
}

Map<String, dynamic> _data(Object? body) {
  final json = apiObject(body);
  if (json['status'] != 'success') {
    throw const FormatException('Unexpected short video status');
  }
  return apiObject(apiEnvelopeData(json));
}

ShortVideo? _video(Object? value) {
  try {
    final row = apiObject(value);
    final series = apiObject(row['series']);
    final id = apiString(row, 'id');
    final playbackUrl = apiImageUrl(row['playbackUrl']);
    if (!isUuid(id) || playbackUrl == null) {
      throw const FormatException('Unplayable short video');
    }
    return ShortVideo(
      id: id,
      playbackUrl: playbackUrl,
      seriesId: apiString(series, 'id'),
      seriesTitle: apiString(series, 'title'),
      seriesThumbnail: apiImageUrl(series['thumbnail']),
      description: apiOptionalString(row['description']),
      durationSeconds: row['durationSeconds'] is num
          ? (row['durationSeconds'] as num).toDouble()
          : null,
      width: apiOptionalInt(row['width']),
      height: apiOptionalInt(row['height']),
      likeCount: apiOptionalInt(row['likeCount']),
      viewCount: apiOptionalInt(row['viewCount']),
      hasLiked: row['hasLiked'] == true,
      publishedAt: apiOptionalDate(row['publishedAt']),
    );
  } on FormatException {
    // An unusable video must not discard the rest of the page.
    return null;
  }
}
