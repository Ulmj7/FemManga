import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/catalog.dart';
import '../../../core/episode_like.dart';
import '../../../core/catalog_loader.dart';
import '../../../core/home_feed_data.dart' as feed;
import '../../../core/network/api_failure.dart';
import '../domain/catalog_options.dart';
import '../domain/manga.dart';
import '../domain/manga_repository.dart';
import 'series_mapper.dart';
import 'catalog_api.dart';
import '../domain/genre_series_page.dart';

/// Live catalog. This path never calls the demo catalog bridge.
class ApiMangaRepository extends ChangeNotifier
    implements SearchableMangaRepository, CatalogLoader {
  ApiMangaRepository({
    required this.client,
    required this.publicClient,
    required this.authenticatedClient,
    this.liveRefresh = false,
  });
  final bool liveRefresh;
  final Dio authenticatedClient;
  late final _api = CatalogApi(
    client: client,
    publicClient: publicClient,
    authenticatedClient: authenticatedClient,
  );
  final Map<GenreSort, Future<List<CatalogGenre>>> _genreRequests = {};
  List<CatalogGenre> _genres = const [];
  final Map<String, Future<MangaDetailData>> _numberRequests = {};
  final Map<String, EpisodeLike> _likeStates = {};
  final Map<String, ({bool liked, Future<EpisodeLike> future})> _pendingLikes =
      {};
  final Dio client, publicClient;
  final Map<String, ApiSeries> _series = {};
  final Map<String, ApiSeries> _details = {};
  final Map<String, List<ChapterSummary>> _chapters = {};
  final Map<String, Future<MangaDetailData>> _detailRequests = {},
      _episodeRequests = {};
  Future<List<SeriesStatus>>? _statusRequest;
  Future<void>? _refreshRequest;
  List<String> _featured = const [];
  feed.HomeFeedData _home = const feed.HomeFeedData(
    state: feed.FeedState.loading,
  );
  @override
  String? homeError;
  int _scope = 0;
  bool _disposed = false;
  int get scope => _scope;

  CatalogRepository get snapshot => LocalCatalog(
    manga: [
      for (final item in _series.values)
        (liveRefresh ? item : _details[item.id] ?? item).detail(
          chapters: _chapters[item.id] ?? const [],
        ),
    ],
    featuredIds: List.unmodifiable(_featured),
    home: _home,
  );

  @override
  List<CatalogGenre> get genreOptions => _genres;

  @override
  Future<List<CatalogGenre>> fetchGenres({GenreSort sort = GenreSort.count}) {
    final scope = _scope;
    return _genreRequests[sort] ??= _api
        .genres(sort: sort)
        .then((items) {
          _check(scope);
          _genres = items;
          return items;
        })
        .catchError((Object error, StackTrace stack) {
          if (scope == _scope) _genreRequests.remove(sort);
          Error.throwWithStackTrace(ApiFailure.from(error), stack);
        });
  }

  Future<List<LegacyGenre>> fetchLegacyGenres() => _api.legacyGenres();

  @override
  Future<GenreSeriesPage> fetchGenrePage(
    String slug, {
    GenreSeriesSort sort = GenreSeriesSort.popular,
    int page = 1,
    int limit = 24,
  }) async {
    final scope = _scope;
    final result = await _api.genreSeries(
      slug,
      sort: sort,
      page: page,
      limit: limit,
    );
    _check(scope);
    // Page records are used by the catalog tiles; a deep link loads full detail.
    return result;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _check(int scope) {
    if (_disposed || scope != _scope) {
      throw const ApiFailure(
        'Нэвтрэх төлөв өөрчлөгдсөн. Дахин ачаална уу.',
        code: 'STALE_CATALOG',
      );
    }
  }

  Future<Object?> _get(
    Dio dio,
    String path, [
    Map<String, dynamic>? query,
  ]) async {
    try {
      final response = await dio.get<Object?>(path, queryParameters: query);
      if (response.statusCode != 200) {
        throw const FormatException('Invalid catalog status');
      }
      return response.data;
    } catch (error) {
      throw ApiFailure.from(error);
    }
  }

  @override
  Future<List<Manga>> fetchAll() => search();

  @override
  Future<List<Manga>> search({
    String q = '',
    String? genre,
    String? status,
  }) async {
    final scope = _scope;
    final body = await _get(client, 'series', {
      if (q.trim().isNotEmpty) 'q': q.trim(),
      if (genre != null && genre.isNotEmpty) 'genre': genre,
      if (status != null && status.isNotEmpty) 'status': status,
    });
    final records = catalogArray(body).map(ApiSeries.new).toList();
    final manga = records.map((item) => item.manga).toList();
    _check(scope);
    for (final item in records) {
      _series[item.id] = item;
    }
    _notify();
    return manga;
  }

  @override
  Future<List<SeriesStatus>> fetchStatuses() {
    final pending = _statusRequest;
    if (pending != null) return pending;
    final scope = _scope;
    late final Future<List<SeriesStatus>> request;
    request = _get(publicClient, 'series-statuses')
        .then((body) {
          final statuses = catalogArray(body).map(parseSeriesStatus).toList()
            ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
          _check(scope);
          return statuses;
        })
        .catchError((Object error, StackTrace stack) {
          if (identical(_statusRequest, request)) _statusRequest = null;
          Error.throwWithStackTrace(ApiFailure.from(error), stack);
        });
    return _statusRequest = request;
  }

  /// Discard all content with the previous session's entitlement context.
  void resetForSession() {
    _scope++;
    _series.clear();
    _details.clear();
    _chapters.clear();
    _detailRequests.clear();
    _episodeRequests.clear();
    _statusRequest = null;
    _genreRequests.clear();
    _genres = const [];
    _numberRequests.clear();
    _likeStates.clear();
    _pendingLikes.clear();
    _refreshRequest = null;
    _featured = const [];
    _home = const feed.HomeFeedData(state: feed.FeedState.loading);
    homeError = null;
    _notify();
  }

  @override
  Future<void> refresh({bool background = false}) {
    final pending = _refreshRequest;
    if (pending != null) return pending;
    late final Future<void> request;
    request = _refresh(background: background).whenComplete(() {
      if (identical(_refreshRequest, request)) _refreshRequest = null;
    });
    return _refreshRequest = request;
  }

  Future<void> _refresh({required bool background}) async {
    final scope = _scope;
    final keepVisible = background && _home.state == feed.FeedState.ready;
    if (!keepVisible) {
      _home = _home.copyWith(state: feed.FeedState.loading);
      homeError = null;
      _notify();
    }
    try {
      final responses = await Future.wait([
        _get(client, 'curation/home'),
        _get(client, 'series'),
        _get(publicClient, 'episodes/latest'),
      ]);
      final home = catalogObject(responses[0]);
      final sections = catalogObject(home['sections']);
      final display = home['display'] is Map
          ? catalogObject(home['display'])
          : null;
      final hidden = display?['hiddenSections'];
      final manualLatest = display?['manualLatest'] == true;
      final records = {
        for (final item in catalogArray(responses[1]).map(ApiSeries.new))
          item.id: item,
      };
      final latest = catalogArray(responses[2])
          .where(
            (e) =>
                e['isDeleted'] != true &&
                (e['status'] == null || e['status'] == 'PUBLISHED'),
          )
          .toList();
      for (final episode in latest) {
        final seriesId = requiredText(catalogObject(episode['series']), 'id');
        if (episode['seriesId'] != null && episode['seriesId'] != seriesId) {
          throw const FormatException(
            'Latest episode series identity mismatch',
          );
        }
        episode['seriesId'] = seriesId;
      }
      final selected = <String, List<ApiSeries>>{};
      final now = DateTime.now();
      for (final key in [
        'HERO',
        'NEW_RELEASE',
        'LATEST_CHAPTER',
        'RECOMMENDED',
        'COMPLETED',
        'TOP_PICKS',
        'MANHWA_RANK',
      ]) {
        final value = sections[key] ?? const [];
        if (value is! List) {
          throw const FormatException('Expected curation section array');
        }
        final rows = value.whereType<Map>().map(catalogObject).toList();
        rows.sort(
          (a, b) => number(a['position']).compareTo(number(b['position'])),
        );
        selected[key] = [];
        final seen = <String>{};
        for (final row in rows) {
          if (row['isActive'] == false) continue;
          try {
            final startsAt = row['startsAt'] == null
                ? null
                : DateTime.parse(requiredText(row, 'startsAt'));
            final endsAt = row['endsAt'] == null
                ? null
                : DateTime.parse(requiredText(row, 'endsAt'));
            if ((startsAt != null && startsAt.isAfter(now)) ||
                (endsAt != null && !endsAt.isAfter(now))) {
              continue;
            }
            final series = ApiSeries(row['series']);
            if (row['seriesId'] != null && row['seriesId'] != series.id) {
              throw const FormatException('Curation series identity mismatch');
            }
            // Curation omits fields such as chatEnabled and translator.
            final item = ApiSeries({
              ...?records[series.id]?.json,
              ...series.json,
            });
            // Validate nested metadata before accepting it into the snapshot.
            item.detail();
            if (seen.add(item.id)) {
              selected[key]!.add(item);
              records[item.id] = item;
            }
          } on FormatException {
            // One unusable display row must not discard the other sections.
            continue;
          }
        }
      }
      final latestPreviews = <feed.MangaPreview>[];
      final usedEpisodes = <String>{};
      for (final curated in selected['LATEST_CHAPTER']!) {
        final configured = curated.json['homeChapter'];
        final episodes = manualLatest && configured is Map
            ? [catalogObject(configured)]
            : latest.where((e) => e['seriesId'] == curated.id);
        if (episodes.isEmpty && display == null) {
          latestPreviews.add(curated.preview());
        }
        for (final episode in episodes) {
          if (usedEpisodes.add(requiredText(episode, 'id'))) {
            latestPreviews.add(curated.preview(episode: episode));
          }
        }
      }
      for (final episode in latest) {
        final series = ApiSeries(episode['series']);
        records.putIfAbsent(series.id, () => series);
        if (!manualLatest && usedEpisodes.add(requiredText(episode, 'id'))) {
          latestPreviews.add(series.preview(episode: episode));
        }
      }
      final announcement = display?['announcement'];
      final note = announcement is Map ? catalogObject(announcement) : null;
      final noteId = optionalText(note?['seriesId']);
      final noteText = optionalText(note?['text']);
      final homeFeed = feed.HomeFeedData(
        display: display == null
            ? null
            : feed.HomeDisplay(
                hiddenSections: hidden is List
                    ? hidden.whereType<String>().toSet()
                    : const {},
                continueReading: display['continueReading'] != false,
                readerNotes: display['readerNotes'] != false,
                topPicks: selected['TOP_PICKS']!
                    .map((s) => s.preview())
                    .toList(),
                manhwaRanks: selected['MANHWA_RANK']!
                    .map((s) => s.preview())
                    .toList(),
                announcement: noteId == null || noteText == null
                    ? null
                    : (seriesId: noteId, text: noteText),
              ),
        newReleases: selected['NEW_RELEASE']!.map((s) => s.preview()).toList(),
        latestChapters: latestPreviews,
        recommendations: selected['RECOMMENDED']!
            .map((s) => s.preview())
            .toList(),
        completed: selected['COMPLETED']!.map((s) => s.preview()).toList(),
      );
      // A lazy metadata parse must not turn a successful refresh into a UI crash.
      for (final item in records.values) {
        item.detail();
      }
      _check(scope);
      if (liveRefresh) _series.clear();
      _series.addAll(records);
      _featured = selected['HERO']!.map((s) => s.id).toList();
      _home = homeFeed;
      homeError = null;
    } catch (error) {
      if (_disposed || scope != _scope || keepVisible) return;
      homeError = ApiFailure.from(error).message;
      _home = _home.copyWith(state: feed.FeedState.error);
    }
    _notify();
  }

  @override
  MangaDetailData? cachedDetail(String id) =>
      _details[id]?.detail(chapters: _chapters[id] ?? const []);

  @override
  Future<MangaDetailData> fetchDetail(String id) =>
      _detailRequests[id] ??= _fetchDetail(id);

  Future<MangaDetailData> _fetchDetail(String id) async {
    final scope = _scope;
    try {
      final encoded = Uri.encodeComponent(id);
      final results = await Future.wait([
        _get(client, 'series/$encoded'),
        _api.allChapterRows(id),
      ]);
      final series = ApiSeries(results[0]);
      if (series.id != id) {
        throw const FormatException('Series identity mismatch');
      }
      final episodes = catalogArray(results[1]);
      for (final episode in episodes) {
        if (episode['seriesId'] != null && episode['seriesId'] != id) {
          throw const FormatException('Episode identity mismatch');
        }
      }
      final loadedPages = {
        if (liveRefresh)
          for (final previous in _chapters[id] ?? const <ChapterSummary>[])
            if (previous.pages.isNotEmpty) previous.id: previous,
      };
      final chapters = [
        for (final row in episodes)
          if (row['isDeleted'] != true &&
              (row['status'] == null || row['status'] == 'PUBLISHED'))
            (row['hasAccess'] == false || row['isLocked'] == true
                    ? null
                    : loadedPages[row['id']]) ??
                parseEpisode(row),
      ];
      final detail = series.detail(chapters: chapters);
      _check(scope);
      _series[id] = _details[id] = series;
      _chapters[id] = chapters;
      _notify();
      return detail;
    } catch (error) {
      if (scope == _scope) _detailRequests.remove(id);
      throw ApiFailure.from(error);
    }
  }

  @override
  Future<MangaDetailData> fetchEpisode(String seriesId, String episodeId) {
    final key = '$seriesId/$episodeId';
    final scope = _scope;
    final request = _episodeRequests[key] ??= _fetchEpisode(
      seriesId,
      episodeId,
    );
    return request.then((value) {
      _check(scope);
      return cachedDetail(seriesId) ?? value;
    });
  }

  Future<MangaDetailData> _fetchEpisode(
    String seriesId,
    String episodeId,
  ) async {
    final scope = _scope;
    try {
      await fetchDetail(seriesId);
      _check(scope);
      final encoded = Uri.encodeComponent(episodeId);
      final body = catalogObject(await _get(client, 'episodes/$encoded'));
      if (requiredText(body, 'id') != episodeId ||
          requiredText(body, 'seriesId') != seriesId) {
        throw const FormatException('Episode identity mismatch');
      }
      var chapter = parseEpisode(body, withPages: true);
      final reaction = _likeStates['$seriesId/$episodeId'];
      if (reaction != null) chapter = chapter.withLike(reaction);
      _check(scope);
      final chapters = [
        for (final previous in _chapters[seriesId]!)
          if (previous.id != episodeId) previous,
        chapter,
      ]..sort((a, b) => a.number.compareTo(b.number));
      _chapters[seriesId] = chapters;
      _notify();
      return _details[seriesId]!.detail(chapters: chapters);
    } catch (error) {
      if (scope == _scope) _episodeRequests.remove('$seriesId/$episodeId');
      throw ApiFailure.from(error);
    }
  }

  @override
  Future<MangaDetailData> fetchEpisodeByNumber(String seriesId, num episodeNo) {
    if (!episodeNo.isFinite || episodeNo < 0) {
      return Future.error(const ApiFailure('Бүлгийн дугаар буруу байна.'));
    }
    final key = '$seriesId/${chapterNumberLabel(episodeNo)}';
    return _numberRequests[key] ??= _fetchNumber(seriesId, episodeNo, key);
  }

  Future<MangaDetailData> _fetchNumber(
    String seriesId,
    num episodeNo,
    String key,
  ) async {
    final scope = _scope;
    try {
      if (!episodeNo.isFinite || episodeNo < 0) {
        throw const ApiFailure('Бүлгийн дугаар буруу байна.');
      }
      final results = await Future.wait<Object>([
        fetchDetail(seriesId),
        _api.readerNumber(seriesId, episodeNo),
      ]);
      final body = catalogObject(results[1]);
      if (requiredText(body, 'seriesId') != seriesId ||
          episodeNumber(body['number']) != episodeNo) {
        throw const FormatException('Episode number identity mismatch');
      }
      var chapter = parseEpisode(body, withPages: true);
      _check(scope);
      final reaction = _likeStates['$seriesId/${chapter.id}'];
      if (reaction != null) chapter = chapter.withLike(reaction);
      _chapters[seriesId] = [
        for (final existing in _chapters[seriesId]!)
          if (existing.id != chapter.id && existing.number != chapter.number)
            existing,
        chapter,
      ]..sort((a, b) => a.number.compareTo(b.number));
      final data = _details[seriesId]!.detail(chapters: _chapters[seriesId]!);
      _episodeRequests['$seriesId/${chapter.id}'] = Future.value(data);
      _notify();
      return data;
    } catch (error) {
      if (scope == _scope) _numberRequests.remove(key);
      throw ApiFailure.from(error);
    }
  }

  @override
  void retryEpisodeNumber(String seriesId, num episodeNo) {
    _numberRequests.remove('$seriesId/${chapterNumberLabel(episodeNo)}');
  }

  @override
  Future<EpisodeLike> setEpisodeLiked(
    String seriesId,
    String episodeId,
    bool liked,
  ) {
    final key = '$seriesId/$episodeId';
    final pending = _pendingLikes[key];
    if (pending != null && pending.liked == liked) return pending.future;
    late final Future<EpisodeLike> operation;
    operation = _queuedLike(pending?.future, _scope, seriesId, episodeId, liked)
        .whenComplete(() {
          if (identical(_pendingLikes[key]?.future, operation)) {
            _pendingLikes.remove(key);
          }
        });
    _pendingLikes[key] = (liked: liked, future: operation);
    return operation;
  }

  Future<EpisodeLike> _queuedLike(
    Future<EpisodeLike>? pending,
    int scope,
    String seriesId,
    String episodeId,
    bool liked,
  ) async {
    if (pending != null) {
      try {
        await pending;
      } catch (_) {}
    }
    _check(scope);
    return _performLike(seriesId, episodeId, liked);
  }

  Future<EpisodeLike> _performLike(
    String seriesId,
    String episodeId,
    bool liked,
  ) async {
    final scope = _scope;
    try {
      final result = await _api.like(seriesId, episodeId, liked);
      _check(scope);
      _likeStates['$seriesId/$episodeId'] = result;
      final chapters = _chapters[seriesId];
      if (chapters != null) {
        _chapters[seriesId] = [
          for (final chapter in chapters)
            chapter.id == episodeId ? chapter.withLike(result) : chapter,
        ];
      }
      _notify();
      return result;
    } catch (error) {
      throw ApiFailure.from(error);
    }
  }

  @override
  void retryDetail(String id) {
    _detailRequests.remove(id);
  }

  @override
  void retryEpisode(String seriesId, String episodeId) {
    _episodeRequests.remove('$seriesId/$episodeId');
  }

  @override
  void dispose() {
    _disposed = true;
    _scope++;
    client.close(force: true);
    publicClient.close(force: true);
    super.dispose();
  }
}
