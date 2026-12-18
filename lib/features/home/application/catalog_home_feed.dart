import '../../../core/catalog.dart';
import '../../../core/home_feed_data.dart';
import '../domain/ranking.dart';

/// Resolve identity at the catalog boundary, keeping membership and ordering.
HomeFeedData resolveHomeFeed(CatalogRepository catalog) {
  final feed = catalog.home;
  List<MangaPreview> previews(List<MangaPreview> items) => [
    for (final item in items)
      if (catalog.find(item.id) case final manga?)
        MangaPreview(
          id: manga.id,
          title: manga.title,
          posterAssetPath: manga.cover?.location,
          status: item.status,
          statusName: item.statusName,
          statusColor: item.statusColor,
          chapterLabel: item.chapterLabel,
          chapterId: item.chapterId,
          publishedTimeLabel: item.publishedTimeLabel,
        ),
  ];
  return HomeFeedData(
    newReleases: previews(feed.newReleases),
    latestChapters: previews(feed.latestChapters),
    recommendations: previews(feed.recommendations),
    completed: previews(feed.completed),
    continueReading: [
      for (final item in feed.continueReading)
        if (catalog.find(item.mangaId) case final manga?)
          ContinueReadingItem(
            mangaId: manga.id,
            title: manga.title,
            posterAssetPath: manga.cover?.location,
            progress: item.progress,
            chapterId: item.chapterId,
            chapterLabel: item.chapterLabel,
          ),
    ],
    readerNotes: [
      for (final item in feed.readerNotes)
        if (catalog.find(item.mangaId) case final manga?)
          ReaderNote(
            id: item.id,
            userId: item.userId,
            displayName: item.displayName,
            comment: item.comment,
            mangaId: manga.id,
            mangaTitle: manga.title,
            mangaCoverAssetPath: manga.cover?.location,
            avatarAssetPath: item.avatarAssetPath,
            publishedTimeLabel: item.publishedTimeLabel,
            createdAt: item.createdAt,
            chapterId: item.chapterId,
          ),
    ],
    state: feed.state,
    notesState: feed.notesState,
    previewPlaceholders: feed.previewPlaceholders,
    display: feed.display,
  );
}

Map<RankingPeriod, List<RankingEntry>> resolveRankings(
  CatalogRepository catalog,
  Map<RankingPeriod, List<RankingEntry>> rankings,
) => {
  for (final period in rankings.entries)
    period.key: _rankingEntries(catalog, period.value),
};

List<RankingEntry> _rankingEntries(
  CatalogRepository catalog,
  List<RankingEntry> entries,
) {
  final seen = <String>{};
  return [
    for (final entry in entries)
      if (seen.add(entry.id))
        if (catalog.find(entry.id) case final manga?)
          RankingEntry(
            id: manga.id,
            title: manga.title,
            coverPath: manga.cover?.location ?? '',
          ),
  ];
}
