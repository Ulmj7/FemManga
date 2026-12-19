import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/catalog.dart';
import '../../../core/catalog_loader.dart';
import '../../../core/local_state.dart';
import '../../../core/widgets/catalog_auto_refresh.dart';
import '../../reader/reader_routes.dart';
import '../../../core/home_feed_data.dart';
import '../../calendar/calendar_routes.dart';
import '../../manga_detail/manga_detail_routes.dart';
import '../../chat/chat_navigation.dart';
import '../../profile/profile_navigation.dart';
import '../application/ranking_provider.dart';
import '../application/home_reading_progress.dart';
import '../application/catalog_home_feed.dart';
import '../application/trending_provider.dart';
import '../application/home_comments_controller.dart';
import '../data/static_reader_notes.dart';
import '../domain/ranking.dart';
import '../home_routes.dart';
import '../home_screen.dart';
import '../theater/theater_item.dart';
import 'weekly_top_manga_overlay.dart';

/// Connects [HomeScreen] to the catalog and to app navigation.
class CatalogHome extends ConsumerStatefulWidget {
  const CatalogHome({super.key, this.searchLocation, this.profileLocation});

  /// Pushed by the header search button; `null` keeps the built-in sheet.
  final String? searchLocation;

  /// Pushed by the header profile button; `null` keeps the built-in sheet.
  final String? profileLocation;

  @override
  ConsumerState<CatalogHome> createState() => _CatalogHomeState();
}

class _CatalogHomeState extends ConsumerState<CatalogHome> {
  bool _introVisible = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _showWeeklyTop());
  }

  Future<void> _showWeeklyTop() async {
    if (!mounted) return;
    final rankings = resolveRankings(
      ref.read(catalogProvider),
      ref.read(rankingsProvider),
    );
    final items = (rankings[RankingPeriod.week] ?? const <RankingEntry>[])
        .take(3)
        .toList(growable: false);
    if (items.isEmpty) {
      setState(() => _introVisible = false);
      return;
    }
    final selectedId = await showGeneralDialog<String>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      barrierColor: Colors.transparent,
      transitionDuration: Duration(
        milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 300,
      ),
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          FadeTransition(opacity: animation, child: child),
      pageBuilder: (context, animation, secondaryAnimation) =>
          WeeklyTopMangaOverlay(items: items),
    );
    if (!mounted) return;
    setState(() => _introVisible = false);
    if (selectedId != null) _openManga(selectedId);
  }

  /// Each feed reloads independently; a comment failure cannot fail the catalog.
  Future<void> _reload(CatalogLoader? loader) async {
    ref.invalidate(trendingProvider);
    final comments = ref.read(homeCommentsControllerProvider);
    await Future.wait([
      if (loader != null) loader.refresh(),
      if (comments != null) comments.refresh(),
    ]);
  }

  void _openManga(String id, [String? heroTag]) => context.push(
    MangaDetailRoutes.location(HomeRoutes.home, id, heroTag: heroTag),
  );

  void _openMangaComments(String id) => context.push(
    MangaDetailRoutes.location(HomeRoutes.home, id, comments: true),
  );

  /// The fixed comments have no thread; they lead to their title instead.
  void _openStaticNote(ReaderNote note) {
    if (note.mangaId.isNotEmpty) _openManga(note.mangaId);
  }

  void _openNote(ReaderNote note) {
    final chapterId = note.chapterId;
    if (chapterId == null) {
      _openMangaComments(note.mangaId);
    } else {
      context.push(ReaderRoutes.location(note.mangaId, chapterId));
    }
  }

  void _openSection(HomeSection section) {
    final target = switch (section) {
      HomeSection.latestChapters => CalendarSection.latestChapters,
      HomeSection.completed => CalendarSection.completed,
      HomeSection.recommendations => CalendarSection.recommended,
      HomeSection.newReleases => CalendarSection.newReleases,
      _ => CalendarSection.all,
    };
    context.go(CalendarRoutes.location(target));
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    final loader = ref.watch(catalogLoaderProvider);
    final comments = ref.watch(homeCommentsControllerProvider);
    final profileChanges = watchProfileChanges(ref);
    final account = ref.watch(currentAccountChatUserProvider);
    final currentUser = account ?? readChatUser(ref, readCurrentUserId(ref));
    final display = catalog.home.display;
    final local = ref.watch(localStateProvider);
    final rankings = display == null
        ? resolveRankings(catalog, ref.watch(rankingsProvider))
        : {
            RankingPeriod.week: [
              for (final item in display.topPicks)
                RankingEntry(
                  id: item.id,
                  title: item.title,
                  coverPath: item.posterAssetPath ?? '',
                ),
            ],
          };
    final heroHidden = display?.hiddenSections.contains('HERO') ?? false;
    final manga = heroHidden
        ? const <MangaDetailData>[]
        : _theaterTitles(catalog);
    final search = widget.searchLocation, profile = widget.profileLocation;
    final screen = ListenableBuilder(
      listenable: Listenable.merge([profileChanges, ?comments, local]),
      builder: (context, _) {
        // Once the server answers with no Home comments, the fixed ones stand in.
        final staticNotes =
            comments != null &&
            !comments.loading &&
            comments.error == null &&
            comments.items.isEmpty;
        return HomeScreen(
          avatarPath:
              readProfileAvatarPath(ref, readCurrentUserId(ref)) ??
              currentUser?.avatarPath,
          profileName: currentUser?.name ?? '',
          // An empty library keeps the cinema up until the first title lands.
          items: manga.isEmpty && !heroHidden
              ? homeTheaterItems
              : manga
                    .map(
                      (m) => TheaterItem(
                        id: m.id,
                        title: m.title,
                        posterAssetPath: m.cover?.location,
                      ),
                    )
                    .toList(),
          feed: resolveHomeFeed(catalog).copyWith(
            continueReading: display == null
                ? null
                : display.continueReading
                ? _continueReading(homeProgress(local, account?.id), catalog)
                : const [],
            readerNotes: staticNotes
                ? staticReaderNotes([
                    for (final title in manga)
                      (
                        id: title.id,
                        title: title.title,
                        cover: title.cover?.location,
                      ),
                  ])
                : comments?.items,
            notesState: comments == null
                ? null
                : staticNotes
                ? FeedState.ready
                : comments.loading && comments.items.isEmpty
                ? FeedState.loading
                : comments.error != null
                ? FeedState.error
                : FeedState.ready,
          ),
          notesErrorMessage: staticNotes
              ? null
              : comments?.error ?? comments?.moreError,
          onNotesRetry: staticNotes ? null : comments?.retry,
          onMoreNotes: comments != null && comments.hasMore
              ? comments.loadMore
              : null,
          notesLoadingMore: comments?.loadingMore ?? false,
          onReaderNoteSelected: comments == null
              ? null
              : staticNotes
              ? _openStaticNote
              : _openNote,
          errorMessage: loader?.homeError,
          onRetry: loader == null ? null : () => _reload(loader),
          onRefresh: loader == null && comments == null
              ? null
              : () => _reload(loader),
          onLatestChapterSelected: loader == null
              ? null
              : (item) {
                  final chapter = item.chapterId;
                  if (chapter == null) {
                    _openManga(item.id);
                    return;
                  }
                  context.push(ReaderRoutes.location(item.id, chapter));
                },
          rankings: rankings,
          autoplayEnabled: !_introVisible,
          onItemSelected: (item) => _openManga(item.id),
          onMangaSelected: _openManga,
          onMangaCommentsSelected: _openMangaComments,
          onMangaHeroSelected: _openManga,
          onContinueReading: (item) {
            if (item.chapterId case final chapter?) {
              context.push(ReaderRoutes.location(item.mangaId, chapter));
            } else {
              _openManga(item.mangaId);
            }
          },
          onSectionPressed: _openSection,
          onUserSelected: comments == null
              ? (id) => context.openChatUser(HomeRoutes.home, id)
              : null,
          onSearchPressed: search == null ? null : () => context.push(search),
          onProfilePressed: profile == null
              ? null
              : () => context.push(profile),
        );
      },
    );
    return ref.watch(catalogAutoRefreshProvider) && loader != null
        ? CatalogAutoRefresh(
            onRefresh: () => loader.refresh(background: true),
            child: screen,
          )
        : screen;
  }
}

/// Every title in the library: Admin's featured picks first, then the rest.
List<MangaDetailData> _theaterTitles(CatalogRepository catalog) {
  final seen = <String>{};
  return [
    for (final id in catalog.featuredIds)
      if (catalog.find(id) case final manga? when seen.add(manga.id)) manga,
    for (final manga in catalog.manga)
      if (seen.add(manga.id)) manga,
  ];
}

List<ContinueReadingItem> _continueReading(
  Iterable<ReadingCheckpoint> progress,
  CatalogRepository catalog,
) {
  final history = progress.toList()
    ..sort((first, second) => second.updatedAt.compareTo(first.updatedAt));
  return [
    for (final entry in history)
      if (entry.progress < 1)
        if (catalog.find(entry.mangaId) case final manga?)
          ContinueReadingItem(
            mangaId: manga.id,
            title: manga.title,
            posterAssetPath: manga.cover?.location,
            chapterId: entry.chapterId,
            progress: entry.progress.clamp(0.0, 1.0),
          ),
  ].take(10).toList();
}
