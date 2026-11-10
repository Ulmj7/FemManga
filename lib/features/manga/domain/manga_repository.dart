import 'manga.dart';
import 'catalog_options.dart';
import 'genre_series_page.dart';

abstract interface class MangaRepository {
  Future<List<Manga>> fetchAll();
}

/// The API supports server-side text, genre-slug, and status-ID filters.
abstract interface class SearchableMangaRepository implements MangaRepository {
  Future<List<Manga>> search({String q = '', String? genre, String? status});
  Future<List<SeriesStatus>> fetchStatuses();
  List<CatalogGenre> get genreOptions;
  Future<List<CatalogGenre>> fetchGenres({GenreSort sort = GenreSort.count});
  Future<GenreSeriesPage> fetchGenrePage(
    String slug, {
    GenreSeriesSort sort = GenreSeriesSort.popular,
    int page = 1,
    int limit = 24,
  });
}
