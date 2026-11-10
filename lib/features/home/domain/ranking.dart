/// Ranking domain for the weekly top-five section on Home.
/// Mock data lives in `data/mock_ranking.dart`; the backend will supply
/// these lists per period later.
enum RankingPeriod { week, month, all }

/// One ranked title. [id] matches the catalog manga id so taps open the
/// existing detail page.
class RankingEntry {
  const RankingEntry({
    required this.id,
    required this.title,
    required this.coverPath,
  });

  final String id;
  final String title;

  /// Catalog cover source: a bundled asset path or URL; empty uses a placeholder.
  final String coverPath;
}
