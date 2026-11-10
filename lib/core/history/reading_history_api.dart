import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../network/api_failure.dart';
import '../network/api_json.dart';

/// A row of `GET /user/history`.
///
/// The reference documents only that this endpoint returns a bare array named
/// `History`; the item fields are not listed. Parsing therefore reads the few
/// fields a reading position needs, from either a flat row or one with nested
/// `episode`/`series` objects, and skips rows it cannot identify instead of
/// guessing. Validate against a real response before relying on it further.
@immutable
class HistoryEntry {
  const HistoryEntry({
    required this.episodeId,
    this.seriesId,
    this.progress,
    this.readAt,
  });

  factory HistoryEntry.fromJson(Object? value) {
    final json = apiObject(value);
    final episode = json['episode'] is Map
        ? apiObject(json['episode'])
        : const <String, dynamic>{};
    final series = json['series'] is Map
        ? apiObject(json['series'])
        : const <String, dynamic>{};
    final episodeId =
        apiOptionalString(json['episodeId']) ??
        apiOptionalString(episode['id']);
    if (episodeId == null || !isUuid(episodeId)) {
      throw const FormatException('History row has no episode id');
    }
    final progress = json['progress'];
    return HistoryEntry(
      episodeId: episodeId,
      seriesId:
          apiOptionalString(json['seriesId']) ??
          apiOptionalString(episode['seriesId']) ??
          apiOptionalString(series['id']),
      progress: progress is num && progress.isFinite
          ? progress.round().clamp(0, 100)
          : null,
      readAt:
          apiOptionalDate(json['readAt']) ??
          apiOptionalDate(json['updatedAt']) ??
          apiOptionalDate(json['lastReadAt']) ??
          apiOptionalDate(json['createdAt']),
    );
  }

  final String episodeId;
  final String? seriesId;

  /// Whole percent, 0–100, or null when the row does not say.
  final int? progress;
  final DateTime? readAt;
}

/// One row of `POST /user/sync/history`.
@immutable
class HistorySyncItem {
  const HistorySyncItem({
    required this.episodeId,
    required this.progress,
    required this.readAt,
  });

  final String episodeId;
  final int progress;
  final DateTime readAt;

  Map<String, Object> toJson() => {
    'episodeId': episodeId,
    'progress': progress,
    'readAt': readAt.toUtc().toIso8601String(),
  };
}

/// The three documented history endpoints.
///
/// `progress` is always whole percent of what was actually read: the server
/// rejects fractions and values outside 0–100. Opening a chapter must not
/// report 100; callers pass the real position.
class ReadingHistoryApi {
  ReadingHistoryApi({
    required this.authenticated,
    required this.optional,
    this.currentUserId,
  });

  /// Required-bearer client, for `GET` and the batch sync.
  final Dio authenticated;

  /// Optional-bearer client, for the single save. Mobile always signs in
  /// first: without a token the server would key history to a guest cookie.
  final Dio optional;
  final String? Function()? currentUserId;

  /// `POST /user/sync/history` accepts 1–50 rows per request.
  static const maxBatch = 50;

  String? _owner() {
    final id = currentUserId?.call();
    if (currentUserId != null && id == null) {
      throw const ApiFailure('Дахин нэвтэрнэ үү.', statusCode: 401);
    }
    return id;
  }

  static void _checkProgress(int progress) {
    if (progress < 0 || progress > 100) {
      throw const ApiFailure('Уншсан явц 0–100 хооронд байна.');
    }
  }

  Future<List<HistoryEntry>> fetch() async {
    final response = await sendApi(
      authenticated,
      'GET',
      'user/history',
      messages: ApiMessages.history,
      expectedUserId: _owner(),
    );
    try {
      return [for (final row in apiList(response.data)) ?_entry(row)];
    } on FormatException catch (error) {
      throw ApiFailure.from(error, messages: ApiMessages.history);
    }
  }

  HistoryEntry? _entry(Object? row) {
    try {
      return HistoryEntry.fromJson(row);
    } on FormatException {
      return null;
    }
  }

  /// Saves the position of one episode. The response has no documented body.
  Future<void> save({required String episodeId, required int progress}) async {
    if (!isUuid(episodeId)) {
      throw const ApiFailure('Бүлгийн ID буруу байна.', statusCode: 400);
    }
    _checkProgress(progress);
    await sendApi(
      optional,
      'POST',
      'user/history',
      body: {'episodeId': episodeId, 'progress': progress},
      success: const {200, 201, 204},
      messages: ApiMessages.history,
      expectedUserId: _owner(),
    );
  }

  /// Sends up to [maxBatch] rows in one request.
  Future<void> sync(List<HistorySyncItem> items) async {
    if (items.isEmpty || items.length > maxBatch) {
      throw const ApiFailure('Нэг удаад 1–50 мөр илгээнэ.', statusCode: 400);
    }
    for (final item in items) {
      if (!isUuid(item.episodeId)) {
        throw const ApiFailure('Бүлгийн ID буруу байна.', statusCode: 400);
      }
      _checkProgress(item.progress);
    }
    await sendApi(
      authenticated,
      'POST',
      'user/sync/history',
      body: {'items': items.map((item) => item.toJson()).toList()},
      messages: ApiMessages.history,
      expectedUserId: _owner(),
    );
  }
}
