import 'manga.dart';

enum MangaStatusFilter { all, completed, incomplete, ongoing }

class MangaFilter {
  const MangaFilter({
    this.query = '',
    this.status = MangaStatusFilter.all,
    this.genres = const {},
  });

  final String query;
  final MangaStatusFilter status;
  final Set<MangaGenre> genres;

  MangaFilter copyWith({
    String? query,
    MangaStatusFilter? status,
    Set<MangaGenre>? genres,
  }) {
    return MangaFilter(
      query: query ?? this.query,
      status: status ?? this.status,
      genres: genres ?? this.genres,
    );
  }

  bool matches(Manga manga) {
    final normalizedQuery = query.trim().toLowerCase();
    if (normalizedQuery.isNotEmpty &&
        !manga.title.toLowerCase().contains(normalizedQuery) &&
        !manga.subtitle.toLowerCase().contains(normalizedQuery)) {
      return false;
    }

    final statusMatches = switch (status) {
      MangaStatusFilter.all => true,
      MangaStatusFilter.completed => manga.status == MangaStatus.completed,
      MangaStatusFilter.incomplete => manga.status == MangaStatus.incomplete,
      MangaStatusFilter.ongoing => manga.status == MangaStatus.ongoing,
    };
    if (!statusMatches) {
      return false;
    }

    return genres.every(manga.genres.contains);
  }
}
