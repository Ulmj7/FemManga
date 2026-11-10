import 'catalog_options.dart';
import 'manga.dart';

class GenreSeriesPage {
  const GenreSeriesPage({
    required this.genre,
    required this.items,
    required this.total,
    required this.page,
    required this.limit,
    required this.totalPages,
  });
  final CatalogGenre genre;
  final List<Manga> items;
  final int total, page, limit, totalPages;
  bool get hasNextPage => page < totalPages;
}
