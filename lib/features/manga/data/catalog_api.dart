import 'package:dio/dio.dart';

import '../../../core/catalog.dart';
import '../../../core/episode_like.dart';
import '../../../core/network/api_failure.dart';
import '../domain/catalog_options.dart';
import '../domain/genre_series_page.dart';
import 'series_mapper.dart';

int catalogInteger(Map<String, dynamic> json, String key, {int minimum = 0}) {
  final value = json[key];
  if (value is! int || value < minimum) {
    throw const FormatException('Invalid catalog integer');
  }
  return value;
}

CatalogGenre parseGenre(Object? value, {bool requireCount = true}) {
  final json = catalogObject(value);
  return CatalogGenre(
    id: requiredText(json, 'id'),
    slug: requiredText(json, 'slug'),
    name: requiredText(json, 'name'),
    count: requireCount ? catalogInteger(json, 'count') : 0,
  );
}

/// Genre requests use the session-bound client because a server may offer a
/// category, such as 18+, only to readers it knows are adults.
class CatalogApi {
  CatalogApi({
    required this.client,
    required this.publicClient,
    required this.authenticatedClient,
  });
  final Dio client, publicClient, authenticatedClient;

  Future<Object?> _request(
    Dio dio,
    String path, {
    String method = 'GET',
    Map<String, dynamic>? query,
    Object? body,
  }) async {
    try {
      final response = await dio.request<Object?>(
        path,
        data: body,
        queryParameters: query,
        options: Options(method: method),
      );
      if (response.statusCode != 200) {
        throw const FormatException('Unexpected catalog status');
      }
      return response.data;
    } catch (error) {
      throw ApiFailure.from(error);
    }
  }

  Future<List<CatalogGenre>> genres({GenreSort sort = GenreSort.count}) async =>
      catalogArray(
        await _request(client, 'genres', query: {'sort': sort.name}),
      ).map(parseGenre).toList();

  Future<List<LegacyGenre>> legacyGenres() async => [
    for (final json in catalogArray(
      await _request(publicClient, 'series/genres'),
    ))
      LegacyGenre(
        id: requiredText(json, 'id'),
        name: requiredText(json, 'name'),
        count: catalogInteger(json, 'count'),
      ),
  ];

  Future<GenreSeriesPage> genreSeries(
    String slug, {
    GenreSeriesSort sort = GenreSeriesSort.popular,
    int page = 1,
    int limit = 24,
  }) async {
    if (slug.trim().isEmpty || page < 1 || limit < 1) {
      throw const ApiFailure('Төрөл болон хуудасны утгаа шалгана уу.');
    }
    final encoded = Uri.encodeComponent(slug);
    final json = catalogObject(
      await _request(
        client,
        'genres/$encoded/series',
        query: {'sort': sort.name, 'page': page, 'limit': limit},
      ),
    );
    final genre = parseGenre(json['genre'], requireCount: false);
    final items = catalogArray(json['items']).map(ApiSeries.new).toList();
    final returnedPage = catalogInteger(json, 'page', minimum: 1);
    final returnedLimit = catalogInteger(json, 'limit', minimum: 1);
    final total = catalogInteger(json, 'total');
    final pages = catalogInteger(json, 'totalPages');
    if (genre.slug != slug ||
        returnedPage != page ||
        returnedLimit != limit ||
        items.length > limit ||
        (json['hasNextPage'] != null &&
            json['hasNextPage'] != (page < pages))) {
      throw const FormatException('Invalid genre page');
    }
    return GenreSeriesPage(
      genre: genre,
      items: items.map((s) => s.manga).toList(),
      total: total,
      page: page,
      limit: limit,
      totalPages: pages,
    );
  }

  /// Complete metadata keeps previous/next navigation accurate, including
  /// direct links to chapter 0 or a fractional chapter outside the first page.
  Future<List<Map<String, dynamic>>> allChapterRows(String seriesId) async {
    final encoded = Uri.encodeComponent(seriesId);
    final byId = <String, Map<String, dynamic>>{};
    for (var page = 1; ; page++) {
      final body = await _request(
        client,
        'episodes/series/$encoded',
        query: {'page': page, 'limit': 50},
      );
      if (body is List) {
        // Older servers retain the unpaginated array contract.
        if (page != 1) {
          throw const FormatException('Changed chapter pagination shape');
        }
        for (final row in catalogArray(body)) {
          byId[requiredText(row, 'id')] = row;
        }
        break;
      }
      final json = catalogObject(body);
      final rows = catalogArray(json['items']);
      final pages = catalogInteger(json, 'totalPages');
      catalogInteger(json, 'total');
      if (catalogInteger(json, 'page', minimum: 1) != page ||
          catalogInteger(json, 'limit', minimum: 1) != 50 ||
          json['hasNextPage'] is! bool ||
          json['hasNextPage'] != (page < pages)) {
        throw const FormatException('Invalid chapter pagination');
      }
      final before = byId.length;
      for (final row in rows) {
        byId[requiredText(row, 'id')] = row;
      }
      if (json['hasNextPage'] == false) break;
      if (byId.length == before || rows.isEmpty) {
        throw const FormatException('Chapter pagination made no progress');
      }
    }
    return byId.values.toList();
  }

  Future<Map<String, dynamic>> readerNumber(
    String seriesId,
    num episodeNo,
  ) async {
    if (!episodeNo.isFinite || episodeNo < 0) {
      throw const ApiFailure('Бүлгийн дугаар буруу байна.');
    }
    final encoded = Uri.encodeComponent(seriesId);
    final label = chapterNumberLabel(episodeNo);
    return catalogObject(
      await _request(client, 'episodes/series/$encoded/reader/$label'),
    );
  }

  Future<EpisodeLike> like(
    String seriesId,
    String episodeId,
    bool liked,
  ) async {
    final encoded = Uri.encodeComponent(episodeId);
    final json = catalogObject(
      await _request(
        authenticatedClient,
        'episodes/$encoded/like',
        method: 'PUT',
        body: {'liked': liked},
      ),
    );
    final count = catalogInteger(json, 'likeCount');
    if (json['episodeId'] != episodeId ||
        json['seriesId'] != seriesId ||
        json['liked'] != liked ||
        json['hasLiked'] != liked) {
      throw const FormatException('Invalid like acknowledgement');
    }
    return EpisodeLike(
      episodeId: episodeId,
      seriesId: seriesId,
      liked: liked,
      likeCount: count,
    );
  }
}
