enum GenreSort { count, name }

enum GenreSeriesSort { popular, latest }

class CatalogGenre {
  const CatalogGenre({
    required this.id,
    required this.slug,
    required this.name,
    this.count = 0,
  });
  final String id, slug, name;
  final int count;
}

class LegacyGenre {
  const LegacyGenre({
    required this.id,
    required this.name,
    required this.count,
  });
  final String id, name;
  final int count;
}

class SeriesStatus {
  const SeriesStatus({
    required this.id,
    required this.name,
    required this.color,
    required this.sortOrder,
    required this.isDefault,
    required this.isCompleted,
  });
  final String id, name, color;
  final int sortOrder;
  final bool isDefault, isCompleted;
}
