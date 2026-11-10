import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/api_trending_repository.dart';
import '../domain/ranking.dart';

/// `null` keeps the bundled mock lists (`DOLLS_MOCK_CATALOG=true`, most tests);
/// `bootstrap()` sets it for the live catalogue.
final trendingRepositoryProvider = Provider<ApiTrendingRepository?>(
  (ref) => null,
);

/// The server keeps its answer for 60 s, so one fetch per visit is cheap. Home
/// reloads it on pull-to-refresh; nothing polls.
final trendingProvider = FutureProvider.autoDispose<List<RankingEntry>>(
  (ref) => ref.watch(trendingRepositoryProvider)!.week(),
  retry: (_, _) => null,
);
