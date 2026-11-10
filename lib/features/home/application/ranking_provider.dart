import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/mock_ranking.dart';
import '../domain/ranking.dart';
import 'trending_provider.dart';

/// Backend seam for the "most read" lists. Serves the bundled mock lists
/// unless `bootstrap()` installs the trending repository. Then the week list
/// is the server's Top 10, and it stays empty while it loads or if it fails:
/// Home hides the section instead of breaking.
final rankingsProvider = Provider<Map<RankingPeriod, List<RankingEntry>>>((
  ref,
) {
  if (ref.watch(trendingRepositoryProvider) == null) return MockRanking.entries;
  return {RankingPeriod.week: ref.watch(trendingProvider).value ?? const []};
});
