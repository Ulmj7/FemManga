import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'catalog.dart';
import 'episode_like.dart';

/// Async loading is supplied by the app; local catalog fixtures stay synchronous.
abstract interface class CatalogLoader {
  Future<void> refresh({bool background = false});
  Future<MangaDetailData> fetchDetail(String id);
  MangaDetailData? cachedDetail(String id);
  Future<MangaDetailData> fetchEpisode(String seriesId, String episodeId);
  Future<MangaDetailData> fetchEpisodeByNumber(String seriesId, num episodeNo);
  Future<EpisodeLike> setEpisodeLiked(
    String seriesId,
    String episodeId,
    bool liked,
  );
  void retryEpisodeNumber(String seriesId, num episodeNo);
  void retryDetail(String id);
  void retryEpisode(String seriesId, String episodeId);
  String? get homeError;
}

final catalogLoaderProvider = Provider<CatalogLoader?>((ref) => null);
final catalogScopeProvider = Provider<int>((ref) => 0);
final catalogAutoRefreshProvider = Provider<bool>((ref) => false);

final remoteMangaDetailProvider = FutureProvider.autoDispose
    .family<MangaDetailData, String>((ref, id) {
      ref.watch(catalogScopeProvider);
      final loader = ref.watch(catalogLoaderProvider)!;
      if (ref.watch(catalogAutoRefreshProvider)) loader.retryDetail(id);
      return loader.fetchDetail(id);
    }, retry: (_, _) => null);

typedef EpisodeLocation = ({String seriesId, String episodeId});
final remoteEpisodeProvider = FutureProvider.autoDispose
    .family<MangaDetailData, EpisodeLocation>((ref, location) {
      ref.watch(catalogScopeProvider);
      final loader = ref.watch(catalogLoaderProvider)!;
      if (ref.watch(catalogAutoRefreshProvider)) {
        loader.retryEpisode(location.seriesId, location.episodeId);
      }
      return loader.fetchEpisode(location.seriesId, location.episodeId);
    }, retry: (_, _) => null);

typedef EpisodeNumberLocation = ({String seriesId, num number});
final remoteEpisodeNumberProvider = FutureProvider.autoDispose
    .family<MangaDetailData, EpisodeNumberLocation>((ref, location) {
      ref.watch(catalogScopeProvider);
      final loader = ref.watch(catalogLoaderProvider)!;
      if (ref.watch(catalogAutoRefreshProvider)) {
        loader.retryEpisodeNumber(location.seriesId, location.number);
      }
      return loader.fetchEpisodeByNumber(location.seriesId, location.number);
    }, retry: (_, _) => null);
