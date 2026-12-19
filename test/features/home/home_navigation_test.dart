import 'package:dollsmanga_mobile_app/app/catalog/manga_catalog_bridge.dart';
import 'package:dollsmanga_mobile_app/app/shell/app_shell.dart';
import 'package:dollsmanga_mobile_app/core/local_state.dart';
import 'package:dollsmanga_mobile_app/core/comments/comment_sheet.dart';
import 'package:dollsmanga_mobile_app/features/home/home_routes.dart';
import 'package:dollsmanga_mobile_app/core/widgets/user_avatar.dart';
import 'package:dollsmanga_mobile_app/features/chat/chat_navigation.dart';
import 'package:dollsmanga_mobile_app/features/home/home_screen.dart';
import 'package:dollsmanga_mobile_app/features/home/presentation/sections/home_header.dart';
import 'package:dollsmanga_mobile_app/features/home/presentation/sections/home_poster_section.dart';
import 'package:dollsmanga_mobile_app/features/home/presentation/sections/reader_notes_section.dart';
import 'package:dollsmanga_mobile_app/features/manga/data/mock_manga_repository.dart';
import 'package:dollsmanga_mobile_app/features/manga_detail/manga_detail_screen.dart';
import 'package:dollsmanga_mobile_app/features/manga_detail/manga_detail_routes.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:dollsmanga_mobile_app/features/profile/application/profile_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_dolls_app.dart';

import 'package:dollsmanga_mobile_app/core/catalog.dart';
import 'package:dollsmanga_mobile_app/core/home_feed_data.dart';
import 'package:dollsmanga_mobile_app/features/home/application/catalog_home_feed.dart';
import 'package:dollsmanga_mobile_app/features/home/domain/ranking.dart';
import 'package:dollsmanga_mobile_app/features/calendar/calendar_screen.dart';
import 'package:dollsmanga_mobile_app/features/home/application/ranking_provider.dart';
import 'package:dollsmanga_mobile_app/features/home/data/mock_ranking.dart';
import 'package:dollsmanga_mobile_app/features/home/presentation/edge_compressing_carousel.dart';
import 'package:dollsmanga_mobile_app/features/home/presentation/sections/ranking_section.dart';
import 'package:dollsmanga_mobile_app/features/home/presentation/weekly_top_manga_overlay.dart';
import 'package:dollsmanga_mobile_app/features/home/theater/theater_stage.dart';
import 'package:dollsmanga_mobile_app/features/home/theater/theater_item.dart';

void main() {
  catalogHomeFeedTests();
  homeCatalogNavigationTests();
  final catalog = catalogFromManga(MockMangaRepository.items);

  test(
    'detail links preserve encoded identity and hero alongside comments',
    () {
      final uri = Uri.parse(
        MangaDetailRoutes.location(
          '/home',
          'Монгол / name',
          heroTag: 'cover & artwork',
          comments: true,
        ),
      );
      expect(uri.pathSegments.last, 'Монгол / name');
      expect(uri.queryParameters['hero'], 'cover & artwork');
      expect(uri.queryParameters['tab'], 'comments');
      expect(MangaDetailRoutes.location('/home', 'manga'), '/home/manga/manga');
    },
  );

  testWidgets(
    'Home note opens its manga comments directly and returns to the same position',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await pumpDollsApp(tester, catalog: catalog);
      final home = tester.widget<HomeScreen>(find.byType(HomeScreen));
      final item = home.feed.readerNotes.first;
      final cover = find.byKey(ValueKey('reader-note-cover-${item.id}')).first;
      // The first note is already on screen. ensureVisible would also scroll
      // the snapping notes rail and push this card off the left edge.
      expect(tester.getRect(cover).left, greaterThanOrEqualTo(0));
      expect(tester.getRect(cover).right, lessThanOrEqualTo(390));
      final homeScroll = tester
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!;
      final before = homeScroll.offset;
      await tester.tap(cover);
      await tester.pumpAndSettle();
      final detail = tester.widget<MangaDetailScreen>(
        find.byType(MangaDetailScreen),
      );
      expect(detail.id, item.mangaId);
      expect(detail.openComments, isTrue);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(ThreadCommentComposer), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
        isFalse,
      );
      final list = tester.widget<CustomScrollView>(
        find.byType(CustomScrollView),
      );
      expect(list.controller!.offset, greaterThan(0));
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('detail-tab-comments'))).dy,
        lessThan(100),
      );
      final context = tester.element(find.byType(MangaDetailScreen));
      expect(GoRouterState.of(context).uri.queryParameters['tab'], 'comments');
      GoRouter.of(context).pop();
      await tester.pumpAndSettle();
      expect(find.byType(MangaDetailScreen), findsNothing);
      expect(homeScroll.offset, closeTo(before, .1));
    },
  );

  testWidgets(
    'removing Home Continue does not remove history or change normal detail entry',
    (tester) async {
      await pumpDollsApp(tester, catalog: catalog);
      final home = tester.widget<HomeScreen>(find.byType(HomeScreen));
      final item = home.feed.continueReading.first;
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      final store = container.read(localStateProvider);
      final checkpoint = ReadingCheckpoint(
        mangaId: item.mangaId,
        chapterId: item.chapterId ?? 'chapter',
        pageId: 'page',
        pageIndex: 0,
        relativeOffset: .35,
        progress: .35,
        updatedAt: DateTime(2026),
      );
      store.checkpoint(checkpoint);
      await tester.pump();
      expect(store.latest(item.mangaId)!.pageId, checkpoint.pageId);
      home.onMangaSelected!(item.mangaId);
      await tester.pumpAndSettle();
      expect(
        tester.widget<MangaDetailScreen>(find.byType(MangaDetailScreen)).id,
        item.mangaId,
      );
      expect(
        tester
            .widget<MangaDetailScreen>(find.byType(MangaDetailScreen))
            .openComments,
        isFalse,
      );
      expect(find.byType(ThreadCommentComposer), findsNothing);
    },
  );

  testWidgets('unknown detail tab query keeps the normal entry', (
    tester,
  ) async {
    final item = catalog.home.readerNotes.first;
    await pumpDollsApp(
      tester,
      catalog: catalog,
      initialLocation:
          '${MangaDetailRoutes.location(HomeRoutes.home, item.mangaId)}?tab=unknown',
    );
    expect(
      tester
          .widget<MangaDetailScreen>(find.byType(MangaDetailScreen))
          .openComments,
      isFalse,
    );
    expect(find.byType(ThreadCommentComposer), findsNothing);
  });

  testWidgets('home avatar follows saved profile changes', (tester) async {
    await pumpDollsApp(tester, catalog: catalog);
    final context = tester.element(find.byType(HomeScreen));
    final container = ProviderScope.containerOf(context);
    final userId = container.read(chatRepositoryProvider).currentUserId;
    const path = 'assets/images/home/manga-cover-1.webp';
    container
        .read(profileControllerProvider)
        .setAvatarPath(userId: userId, avatarPath: path);
    await tester.pump();
    final avatar = tester.widget<UserAvatar>(
      find.descendant(
        of: find.byType(HomeHeader),
        matching: find.byType(UserAvatar),
      ),
    );
    expect(avatar.assetPath, path);
    expect(avatar.size, 32);
  });
}

void catalogHomeFeedTests() {
  const first = MangaDetailData(
    id: 'one',
    title: 'Catalog one',
    cover: MediaRef('one.webp'),
  );
  const second = MangaDetailData(id: 'two', title: 'Catalog two');
  const catalog = LocalCatalog(
    manga: [first, second],
    home: HomeFeedData(
      latestChapters: [
        MangaPreview(
          id: 'one',
          title: 'Wrong',
          posterAssetPath: 'wrong.webp',
          chapterLabel: 'Chapter 7',
        ),
        MangaPreview(id: 'absent', title: 'Absent'),
      ],
      readerNotes: [
        ReaderNote(
          id: 'note',
          userId: 'user',
          displayName: 'User',
          comment: 'Comment',
          mangaId: 'one',
          mangaTitle: 'Wrong',
          mangaCoverAssetPath: 'wrong.webp',
        ),
        ReaderNote(
          id: 'orphan',
          userId: 'user',
          displayName: 'User',
          comment: 'Comment',
          mangaId: 'absent',
          mangaTitle: 'Absent',
        ),
      ],
    ),
  );

  test(
    'Home previews and notes resolve identity from their catalog record',
    () {
      final feed = resolveHomeFeed(catalog);
      expect(feed.latestChapters.single.id, first.id);
      expect(feed.latestChapters.single.title, first.title);
      expect(feed.latestChapters.single.posterAssetPath, first.cover!.location);
      expect(feed.latestChapters.single.chapterLabel, 'Chapter 7');
      expect(feed.readerNotes.single.mangaId, first.id);
      expect(feed.readerNotes.single.mangaTitle, first.title);
      expect(
        feed.readerNotes.single.mangaCoverAssetPath,
        first.cover!.location,
      );
    },
  );

  test('ranking preserves order, skips unknown ids and removes duplicates before limits', () {
    final rankings = resolveRankings(catalog, const {
      RankingPeriod.week: [
        RankingEntry(id: 'absent', title: 'Absent', coverPath: 'absent.webp'),
        RankingEntry(id: 'two', title: 'Wrong two', coverPath: 'wrong.webp'),
        RankingEntry(
          id: 'two',
          title: 'Duplicate',
          coverPath: 'duplicate.webp',
        ),
        RankingEntry(id: 'one', title: 'Wrong one', coverPath: 'wrong.webp'),
      ],
    });
    final weekly = rankings[RankingPeriod.week]!;
    expect(weekly.map((entry) => entry.id), ['two', 'one']);
    expect(weekly.map((entry) => entry.title), [second.title, first.title]);
    expect(weekly.map((entry) => entry.coverPath), ['', first.cover!.location]);
  });
}

void homeCatalogNavigationTests() {
  final catalog = catalogFromManga(MockMangaRepository.items);

  void expectCover(WidgetTester tester, Finder cover, String id) {
    final source = tester.widget<Image>(
      find.descendant(of: cover, matching: find.byType(Image)).first,
    );
    expect(
      (source.image as AssetImage).assetName,
      catalog.find(id)!.cover!.location,
    );
  }

  Future<void> expectDetailAndBack(
    WidgetTester tester,
    String id, {
    bool comments = false,
  }) async {
    await tester.pumpAndSettle();
    final detail = tester.widget<MangaDetailScreen>(
      find.byType(MangaDetailScreen),
    );
    expect(detail.id, id);
    expect(detail.openComments, comments);
    expect(catalog.find(detail.id)!.title, catalog.find(id)!.title);
    GoRouter.of(tester.element(find.byType(MangaDetailScreen))).pop();
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Home theater shows every catalog title and every tap keeps its identity',
    (tester) async {
      await pumpDollsApp(tester, catalog: catalog);
      final stage = tester.widget<TheaterStage>(find.byType(TheaterStage));
      // Featured picks lead, then the rest of the library follows.
      final expected = [
        ...catalog.featuredIds,
        for (final manga in catalog.manga)
          if (!catalog.featuredIds.contains(manga.id)) manga.id,
      ];
      expect(expected, hasLength(catalog.manga.length));
      expect(stage.items.map((item) => item.id), expected);
      // A whole library gets a counter instead of a row of dots.
      expect(find.text('1 / ${expected.length}'), findsOneWidget);
      expect(find.byKey(const ValueKey('indicator-0')), findsNothing);
      for (var index = 0; index < stage.items.length; index++) {
        final item = stage.items[index];
        expect(item.title, catalog.find(item.id)!.title);
        expect(item.posterAssetPath, catalog.find(item.id)!.cover!.location);
        final poster = find.byKey(ValueKey('poster-$index'));
        expectCover(tester, poster, item.id);
        await tester.tap(poster);
        await expectDetailAndBack(tester, item.id);
        await tester.tap(find.byTooltip('Дараагийн гаргалт'));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('an empty library keeps the cinema up with its empty poster', (
    tester,
  ) async {
    await pumpDollsApp(
      tester,
      catalog: const LocalCatalog(home: HomeFeedData()),
    );
    final stage = tester.widget<TheaterStage>(find.byType(TheaterStage));
    expect(stage.items.single.placeholder, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Admin hiding the carousel removes the cinema', (tester) async {
    await pumpDollsApp(
      tester,
      catalog: LocalCatalog(
        manga: catalog.manga,
        featuredIds: catalog.featuredIds,
        home: const HomeFeedData(
          display: HomeDisplay(
            hiddenSections: {'HERO'},
            continueReading: false,
            readerNotes: true,
          ),
        ),
      ),
    );
    expect(find.byType(TheaterStage), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'cinema retains the featured manga when its catalog order changes',
    (tester) async {
      var items = [
        for (final manga in catalog.manga.take(10))
          TheaterItem(
            id: manga.id,
            title: manga.title,
            posterAssetPath: manga.cover?.location,
          ),
      ];
      String? selected;
      late StateSetter rebuild;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return Scaffold(
                body: TheaterStage(
                  items: items,
                  autoplayEnabled: false,
                  onItemSelected: (item) => selected = item.id,
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Дараагийн гаргалт'));
      await tester.pump();
      final expected = items[1];
      rebuild(() => items = items.reversed.toList());
      await tester.pumpAndSettle();
      final index = items.indexWhere((item) => item.id == expected.id);
      final poster = find.byKey(ValueKey('poster-$index'));
      expectCover(tester, poster, expected.id);
      await tester.tap(poster);
      expect(selected, expected.id);
      expect(tester.takeException(), isNull);
    },
  );

  for (final title in ['Сүүлд орсон бүлэг', 'Дууссан']) {
    testWidgets(
      '$title shows at most ten and every scrolled cover opens its detail',
      (tester) async {
        await pumpDollsApp(tester, catalog: catalog);
        final section = find.byWidgetPredicate(
          (widget) => widget is HomePosterSection && widget.title == title,
        );
        await tester.ensureVisible(section);
        await tester.pumpAndSettle();
        final row = find.byKey(PageStorageKey('poster-row-$title'));
        final controller = tester.widget<ListView>(row).controller!;
        final carousel = tester.widget<EdgeCompressingCarousel>(
          find.descendant(
            of: section,
            matching: find.byType(EdgeCompressingCarousel),
          ),
        );
        final items = title == 'Дууссан'
            ? catalog.home.completed
            : catalog.home.latestChapters;
        final count = items.length.clamp(0, 10);
        expect(carousel.itemCount, count);
        for (var index = 0; index < count; index++) {
          controller.jumpTo(
            (index * 151.0).clamp(0.0, controller.position.maxScrollExtent),
          );
          await tester.pumpAndSettle();
          final item = items[index];
          final cover = find.byKey(ValueKey('home-poster-$title-${item.id}'));
          expect(
            tester.widget<Semantics>(cover).properties.label,
            catalog.find(item.id)!.title,
          );
          expectCover(tester, cover, item.id);
          await tester.tap(cover);
          await expectDetailAndBack(tester, item.id);
        }
        if (items.length > 10) {
          expect(
            find.byKey(ValueKey('home-poster-$title-${items[10].id}')),
            findsNothing,
          );
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('weekly five and all note covers use the opened catalog record', (
    tester,
  ) async {
    await pumpDollsApp(tester, catalog: catalog);
    final home = tester.widget<HomeScreen>(find.byType(HomeScreen));
    final weekly = home.rankings[RankingPeriod.week]!.take(5).toList();
    final ranking = find.byType(RankingSection);
    await tester.ensureVisible(ranking);
    await tester.pumpAndSettle();
    final row = find.byKey(const PageStorageKey('home-weekly-top-five'));
    final scroll = tester.widget<ListView>(row).controller!;
    expect(
      tester
          .widget<EdgeCompressingCarousel>(
            find.descendant(
              of: ranking,
              matching: find.byType(EdgeCompressingCarousel),
            ),
          )
          .itemCount,
      5,
    );
    for (var index = 0; index < weekly.length; index++) {
      final item = weekly[index];
      expect(item.title, catalog.find(item.id)!.title);
      expect(item.coverPath, catalog.find(item.id)!.cover!.location);
      scroll.jumpTo(
        (index * 149.0).clamp(0.0, scroll.position.maxScrollExtent),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: ranking, matching: find.text(item.title)),
      );
      await expectDetailAndBack(tester, item.id);
    }
    final notes = find.byType(ReaderNotesSection);
    await tester.ensureVisible(notes);
    await tester.pumpAndSettle();
    final noteScroll = tester
        .widget<ListView>(find.byKey(const PageStorageKey('home-reader-notes')))
        .controller!;
    final cardWidth = tester
        .getSize(
          find.byKey(
            ValueKey('reader-note-card-size-${home.feed.readerNotes.first.id}'),
          ),
        )
        .width;
    for (final entry in home.feed.readerNotes.indexed) {
      final item = entry.$2;
      noteScroll.jumpTo(
        (entry.$1 * (cardWidth + 16)).clamp(
          0.0,
          noteScroll.position.maxScrollExtent,
        ),
      );
      await tester.pumpAndSettle();
      final cover = find.byKey(ValueKey('reader-note-cover-${item.id}'));
      expect(item.mangaTitle, catalog.find(item.mangaId)!.title);
      expectCover(tester, cover, item.mangaId);
      await tester.tap(cover);
      await expectDetailAndBack(tester, item.mangaId, comments: true);
    }
    expect(tester.takeException(), isNull);
  });

  for (var index = 0; index < 3; index++) {
    testWidgets(
      'weekly intro card $index resolves catalog identity after swiping',
      (tester) async {
        final entries = [
          const RankingEntry(
            id: 'absent',
            title: 'Wrong',
            coverPath: 'wrong.webp',
          ),
          for (final manga in MockRanking.week)
            RankingEntry(id: manga.id, title: 'Wrong', coverPath: 'wrong.webp'),
        ];
        entries.insert(2, entries[1]);
        await pumpDollsApp(
          tester,
          catalog: catalog,
          settle: false,
          extraOverrides: [
            rankingsProvider.overrideWithValue({RankingPeriod.week: entries}),
          ],
        );
        await tester.pumpAndSettle();
        final overlay = tester.widget<WeeklyTopMangaOverlay>(
          find.byType(WeeklyTopMangaOverlay),
        );
        expect(overlay.items, hasLength(3));
        expect(
          overlay.items.map((item) => item.id),
          MockRanking.week.take(3).map((item) => item.id),
        );
        for (var step = 0; step < index; step++) {
          await tester.drag(
            find.byKey(const ValueKey('weekly-top-front-card')),
            const Offset(-100, 0),
          );
          await tester.pumpAndSettle();
        }
        final item = overlay.items[index];
        expect(item.title, catalog.find(item.id)!.title);
        final front = find.byKey(const ValueKey('weekly-top-front-card'));
        expectCover(tester, front, item.id);
        await tester.tap(front);
        await expectDetailAndBack(tester, item.id);
      },
    );
  }

  for (final entry in [
    ('Сүүлд орсон бүлэг', CalendarSection.latestChapters, 15),
    ('Дууссан', CalendarSection.completed, 4),
  ]) {
    testWidgets(
      '${entry.$1} More opens the Calendar group and returns to Home position',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await pumpDollsApp(tester, catalog: catalog);
        final section = find.byWidgetPredicate(
          (widget) => widget is HomePosterSection && widget.title == entry.$1,
        );
        // Centre the section: at alignment 0 its header would sit under the
        // floating top bar, which absorbs the tap.
        await Scrollable.ensureVisible(tester.element(section), alignment: .5);
        await tester.pumpAndSettle();
        final scroll = tester
            .widget<CustomScrollView>(
              find.byKey(const PageStorageKey('home-scroll')),
            )
            .controller!;
        final before = scroll.offset;
        await tester.tap(
          find.descendant(of: section, matching: find.text('Бүгдийг үзэх')),
        );
        await tester.pumpAndSettle();
        final calendar = find.byType(CalendarScreen);
        expect(tester.widget<CalendarScreen>(calendar).section, entry.$2);
        expect(
          tester
              .widget<SliverGrid>(find.byKey(const ValueKey('manhwa-grid')))
              .delegate
              .estimatedChildCount,
          entry.$3,
        );
        final router = GoRouter.of(tester.element(calendar));
        expect(
          router.routeInformationProvider.value.uri.queryParameters['section'],
          entry.$2.name,
        );
        final shell = tester.widget<AppShell>(find.byType(AppShell));
        expect(
          shell.shell.currentIndex,
          shell.destinations.indexWhere(
            (destination) => destination.label == 'Календарь',
          ),
        );
        expect(router.routeInformationProvider.value.uri.path, '/calendar');
        expect(
          find.byKey(const ValueKey('manga-list-empty-page')),
          findsNothing,
        );
        await tester.tap(find.byTooltip('Нүүр'));
        await tester.pumpAndSettle();
        expect(find.byType(HomeScreen), findsOneWidget);
        final returnedShell = tester.widget<AppShell>(find.byType(AppShell));
        expect(
          returnedShell.shell.currentIndex,
          returnedShell.destinations.indexWhere(
            (destination) => destination.label == 'Нүүр',
          ),
        );
        expect(scroll.offset, closeTo(before, .1));
        expect(tester.takeException(), isNull);
      },
    );
  }
}
