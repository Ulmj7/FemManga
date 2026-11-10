import 'package:dio/dio.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/network/api_json.dart';
import '../domain/ranking.dart';

/// `GET /series/trending`: this week's Top 10, a fixed preview of the ranking
/// service. It is public and ignores every query parameter, so the request is
/// built here with none. Each item is a full series row plus `rank` and
/// `periodViews`; Home needs only the identity, so the rest is left unread.
class ApiTrendingRepository {
  ApiTrendingRepository(this.client);
  final Dio client;

  /// Most views in the last seven days first, as the server ordered them.
  Future<List<RankingEntry>> week() async {
    final response = await sendApi(client, 'GET', 'series/trending');
    try {
      final json = apiObject(response.data);
      // Home labels this list "weekly"; any other period would be a lie.
      if (json['period'] != '7d') {
        throw const FormatException('Unexpected trending period');
      }
      return [for (final row in apiList(json['items'])) ?_entry(row)];
    } on FormatException catch (error) {
      throw ApiFailure.from(error);
    }
  }
}

/// A row without an id or a title cannot be shown or opened, so it is dropped
/// instead of failing the whole list.
RankingEntry? _entry(Object? row) {
  if (row is! Map) return null;
  final id = apiOptionalString(row['id']);
  final title = apiOptionalString(row['title']);
  if (id == null || title == null) return null;
  return RankingEntry(
    id: id,
    title: title,
    coverPath: apiImageUrl(row['thumbnail']) ?? '',
  );
}
