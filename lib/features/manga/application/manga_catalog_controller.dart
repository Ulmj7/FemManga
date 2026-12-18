import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/network/api_failure.dart';
import '../domain/catalog_options.dart';
import '../domain/genre_series_page.dart';
import '../domain/manga.dart';
import '../domain/manga_filter.dart';
import '../domain/manga_repository.dart';

class MangaCatalogController extends ChangeNotifier {
  MangaCatalogController(this.repository);
  final MangaRepository repository;
  List<Manga> _manga = const [];
  MangaFilter _filter = const MangaFilter();
  bool _isLoading = false, _isDisposed = false, _loadingMore = false;
  bool _refreshing = false;
  String? _error, _remoteGenre, _remoteStatus, _moreError;
  List<SeriesStatus> _statuses = const [];
  List<CatalogGenre> _genres = const [];
  GenreSort _genreSort = GenreSort.count;
  GenreSeriesSort _seriesSort = GenreSeriesSort.popular;
  int _page = 0, _pages = 0, _total = 0;
  Timer? _debounce;
  int _generation = 0;

  MangaFilter get filter => _filter;
  bool get isLoading => _isLoading;
  bool get isRemote => repository is SearchableMangaRepository;
  bool get genreBrowsing =>
      isRemote &&
      _remoteGenre != null &&
      _filter.query.isEmpty &&
      _remoteStatus == null;
  bool get hasMore => genreBrowsing && _page < _pages;
  bool get loadingMore => _loadingMore;
  String? get moreError => _moreError;
  GenreSort get genreSort => _genreSort;
  GenreSeriesSort get seriesSort => _seriesSort;
  String? get error => _error;
  int get totalCount => _manga.length;
  int get serverTotal => _total;
  String? get remoteGenre => _remoteGenre;
  String? get remoteStatus => _remoteStatus;
  List<SeriesStatus> get statuses => _statuses;
  List<CatalogGenre> get genreOptions => _genres;
  bool get hasRemoteFilters =>
      _filter.query.isNotEmpty || _remoteGenre != null || _remoteStatus != null;
  List<Manga> get visibleManga =>
      isRemote ? _manga : _manga.where(_filter.matches).toList(growable: false);

  Future<void> refresh() async {
    if (_isLoading || _loadingMore || _refreshing) return;
    _refreshing = true;
    try {
      await _load(keepResults: true);
    } finally {
      _refreshing = false;
    }
  }

  Future<void> load() => _load(keepResults: false);

  Future<void> _load({required bool keepResults}) async {
    _debounce?.cancel();
    final generation = ++_generation;
    if (!keepResults) {
      _isLoading = true;
      _loadingMore = false;
      _moreError = null;
      _error = null;
      _page = _pages = 0;
      _notify();
    }
    try {
      final source = repository;
      if (source is SearchableMangaRepository) {
        final results = await Future.wait<Object>([
          genreBrowsing
              ? _loadGenrePages(source, generation)
              : source.search(
                  q: _filter.query,
                  genre: _remoteGenre,
                  status: _remoteStatus,
                ),
          source.fetchStatuses(),
          source.fetchGenres(sort: _genreSort),
        ]);
        if (_isDisposed || generation != _generation) return;
        final result = results[0];
        if (result is GenreSeriesPage) {
          _manga = result.items;
          _page = result.page;
          _pages = result.totalPages;
          _total = result.total;
        } else {
          _manga = result as List<Manga>;
          _total = _manga.length;
        }
        _statuses = results[1] as List<SeriesStatus>;
        _genres = results[2] as List<CatalogGenre>;
      } else {
        final manga = await source.fetchAll();
        if (_isDisposed || generation != _generation) return;
        _manga = manga;
        _total = manga.length;
      }
      _error = null;
      _moreError = null;
    } catch (error) {
      if (_isDisposed || generation != _generation || keepResults) return;
      _manga = const [];
      _error = error is ApiFailure
          ? error.message
          : 'Манганы жагсаалтыг ачаалж чадсангүй.';
    } finally {
      if (!_isDisposed && generation == _generation) {
        _isLoading = false;
        _notify();
      }
    }
  }

  Future<GenreSeriesPage> _loadGenrePages(
    SearchableMangaRepository source,
    int generation,
  ) async {
    final slug = _remoteGenre!;
    final sort = _seriesSort;
    final lastPage = _page;
    var result = await source.fetchGenrePage(slug, sort: sort);
    final items = {for (final item in result.items) item.id: item};
    while (!_isDisposed &&
        generation == _generation &&
        result.page < lastPage &&
        result.hasNextPage) {
      result = await source.fetchGenrePage(
        slug,
        sort: sort,
        page: result.page + 1,
      );
      for (final item in result.items) {
        items.putIfAbsent(item.id, () => item);
      }
    }
    return GenreSeriesPage(
      genre: result.genre,
      items: items.values.toList(),
      total: result.total,
      page: result.page,
      limit: result.limit,
      totalPages: result.totalPages,
    );
  }

  Future<void> loadMore() async {
    if (!hasMore || _isLoading || _loadingMore || _refreshing) return;
    final source = repository as SearchableMangaRepository;
    final generation = _generation;
    _loadingMore = true;
    _moreError = null;
    _notify();
    try {
      final result = await source.fetchGenrePage(
        _remoteGenre!,
        sort: _seriesSort,
        page: _page + 1,
      );
      if (_isDisposed || generation != _generation) return;
      final seen = _manga.map((m) => m.id).toSet();
      _manga = [
        ..._manga,
        for (final item in result.items)
          if (seen.add(item.id)) item,
      ];
      _page = result.page;
      _pages = result.totalPages;
      _total = result.total;
    } catch (error) {
      if (_isDisposed || generation != _generation) return;
      _moreError = ApiFailure.from(error).message;
    } finally {
      if (!_isDisposed && generation == _generation) {
        _loadingMore = false;
        _notify();
      }
    }
  }

  void _changed({bool debounce = false}) {
    if (!isRemote) {
      _notify();
      return;
    }
    _generation++;
    _debounce?.cancel();
    _isLoading = true;
    _loadingMore = false;
    _moreError = null;
    _page = _pages = 0;
    _error = null;
    _notify();
    if (debounce) {
      _debounce = Timer(const Duration(milliseconds: 300), load);
    } else {
      unawaited(load());
    }
  }

  void setQuery(String query) {
    _filter = _filter.copyWith(query: query);
    _changed(debounce: true);
  }

  void setRemoteGenre(String? slug) {
    _remoteGenre = slug;
    _changed();
  }

  void setRemoteStatus(String? id) {
    _remoteStatus = id;
    _changed();
  }

  void setGenreSort(GenreSort sort) {
    _genreSort = sort;
    _changed();
  }

  void setSeriesSort(GenreSeriesSort sort) {
    _seriesSort = sort;
    _changed();
  }

  void setStatus(MangaStatusFilter status) {
    _filter = _filter.copyWith(status: status);
    _notify();
  }

  void setGenre(MangaGenre? genre) {
    _filter = _filter.copyWith(
      genres: genre == null ? const <MangaGenre>{} : <MangaGenre>{genre},
    );
    _notify();
  }

  void toggleGenre(MangaGenre genre) {
    final genres = {..._filter.genres};
    if (!genres.add(genre)) genres.remove(genre);
    _filter = _filter.copyWith(genres: genres);
    _notify();
  }

  void clearFilters() {
    _filter = const MangaFilter();
    _remoteGenre = _remoteStatus = null;
    _changed();
  }

  void resetFilters() {
    _filter = _filter.copyWith(
      status: MangaStatusFilter.all,
      genres: const <MangaGenre>{},
    );
    _remoteGenre = _remoteStatus = null;
    _changed();
  }

  void _notify() {
    if (!_isDisposed) notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _generation++;
    _debounce?.cancel();
    super.dispose();
  }
}
