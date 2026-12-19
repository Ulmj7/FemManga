import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dollsmanga_mobile_app/core/app_theme.dart';
import 'package:dollsmanga_mobile_app/features/home/home_screen.dart';
import 'package:dollsmanga_mobile_app/core/home_feed_data.dart';
import 'package:dollsmanga_mobile_app/core/router/active_tab.dart';
import 'package:dollsmanga_mobile_app/features/home/presentation/sections/home_header.dart';
import 'package:dollsmanga_mobile_app/features/home/presentation/sections/reader_notes_section.dart';
import 'package:dollsmanga_mobile_app/features/home/presentation/sections/skeleton_bar.dart';
import 'package:dollsmanga_mobile_app/features/home/presentation/edge_compressing_carousel.dart';

void main() {
  // Contract-only fixtures. These never ship in the app preview.
  const manga = MangaPreview(
    id: 'test-manga',
    title: 'Test title',
    chapterLabel: 'Test chapter',
    publishedTimeLabel: 'Test time',
    status: MangaStatus.completed,
  );
  const note = ReaderNote(
    id: 'test-note',
    userId: 'test-user',
    displayName: 'Test user',
    comment: 'Test comment',
    mangaId: 'test-manga',
    mangaTitle: 'Test title',
    mangaCoverAssetPath: 'assets/images/home/manga-cover-1.webp',
    publishedTimeLabel: '1 day ago',
  );
  const continueItem = ContinueReadingItem(
    mangaId: 'test-manga',
    title: 'Test title',
    progress: .72,
    chapterId: 'test-chapter',
    chapterLabel: 'Test chapter',
    posterAssetPath: 'assets/images/home/manga-cover-1.webp',
  );

  Future<void> mount(
    WidgetTester tester, {
    HomeFeedData feed = homePreviewFeed,
    ValueChanged<String>? mangaSelected,
    ValueChanged<String>? commentsSelected,
    ValueChanged<String>? userSelected,
    double scale = 1,
    double width = 390,
  }) async {
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(width, 844),
            disableAnimations: true,
            textScaler: TextScaler.linear(scale),
          ),
          child: HomeScreen(
            items: const [],
            feed: feed,
            onMangaSelected: mangaSelected,
            onMangaCommentsSelected: commentsSelected,
            onUserSelected: userSelected,
          ),
        ),
      ),
    );
  }

  testWidgets('empty feed hides notes and manga rows', (tester) async {
    await mount(tester, feed: const HomeFeedData());
    expect(find.byType(ReaderNotesSection), findsNothing);
  });

  testWidgets('note goes directly to that manga comments without a sheet', (
    tester,
  ) async {
    String? selected;
    await mount(
      tester,
      feed: const HomeFeedData(readerNotes: [note]),
      commentsSelected: (id) => selected = id,
    );
    await tester.tap(find.text('Test comment'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('Манга руу очих'), findsNothing);
    expect(selected, 'test-manga');
  });

  testWidgets('note card uses responsive editorial layout and metadata', (
    tester,
  ) async {
    await mount(
      tester,
      feed: const HomeFeedData(readerNotes: [note], newReleases: [manga]),
    );

    expect(find.text('Хэрэглэгчдийн сэтгэгдэл'), findsOneWidget);
    expect(find.textContaining('Ch.'), findsNothing);
    expect(find.text('1 day ago'), findsOneWidget);
    expect(
      tester.getSize(
        find.byKey(const ValueKey('reader-note-card-size-test-note')),
      ),
      const Size(342, 202),
    );
    expectCoverEdges(tester);
    expect(find.text('Test title'), findsNothing);
    expect(find.text('“'), findsNothing);
  });

  testWidgets(
    'notes are the first Home section even when history data exists',
    (tester) async {
      await mount(
        tester,
        feed: const HomeFeedData(
          continueReading: [continueItem],
          readerNotes: [note],
        ),
      );
      expect(find.byType(ReaderNotesSection), findsOneWidget);
      expect(find.text('Үргэлжлүүлэх'), findsNothing);
    },
  );

  testWidgets('note avatar invokes the user callback', (tester) async {
    String? selectedUser;
    String? selectedManga;
    await mount(
      tester,
      feed: const HomeFeedData(readerNotes: [note]),
      userSelected: (id) => selectedUser = id,
      commentsSelected: (id) => selectedManga = id,
    );

    await tester.tap(
      find.byKey(const ValueKey('reader-note-avatar-test-note')),
    );
    await tester.pump();
    expect(selectedUser, 'test-user');
    expect(selectedManga, isNull);
    expect(find.text('Манга руу очих'), findsNothing);
    expect(
      tester.getSize(
        find.byKey(const ValueKey('reader-note-avatar-test-note')),
      ),
      const Size(44, 44),
    );
  });

  for (final width in [360.0, 390.0, 768.0, 1024.0]) {
    for (final state in [FeedState.loading, FeedState.error]) {
      testWidgets('notes fit $state at $width with large text', (tester) async {
        await mount(
          tester,
          width: width,
          scale: 2,
          feed: HomeFeedData(state: state, readerNotes: const [note]),
        );
        if (state == FeedState.loading) {
          final skeleton = find
              .byKey(const ValueKey('reader-note-skeleton-cover'))
              .first;
          final card = find
              .byKey(const ValueKey('reader-note-card-size-placeholder'))
              .first;
          expect(
            tester.getRect(skeleton).top,
            closeTo(tester.getRect(card).top + 1, .01),
          );
          expect(
            tester.getRect(skeleton).bottom,
            closeTo(tester.getRect(card).bottom - 1, .01),
          );
        } else {
          expect(find.text('Контент ачаалж чадсангүй.'), findsOneWidget);
          expectCoverEdges(tester);
        }
        expect(tester.takeException(), isNull);
      });
    }
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'note artwork fits and opens comments at $width, text $scale',
        (tester) async {
          String? selected;
          await mount(
            tester,
            width: width,
            scale: scale,
            feed: const HomeFeedData(readerNotes: [note]),
            commentsSelected: (id) => selected = id,
          );
          final cover = find.byKey(
            const ValueKey('reader-note-cover-test-note'),
          );
          final card = find.byKey(
            const ValueKey('reader-note-card-size-test-note'),
          );
          expectCoverEdges(tester);
          expect(tester.getSize(card).height, greaterThanOrEqualTo(202));
          expect(
            tester.getRect(card).contains(tester.getRect(cover).topLeft),
            isTrue,
          );
          expect(
            tester.getRect(card).contains(tester.getRect(cover).bottomRight),
            isTrue,
          );
          await tester.tap(cover);
          await tester.pump();
          expect(selected, note.mangaId);
          expect(find.byType(BottomSheet), findsNothing);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }
  testWidgets('note navigation falls back to the existing manga callback', (
    tester,
  ) async {
    String? selected;
    await mount(
      tester,
      feed: const HomeFeedData(readerNotes: [note]),
      mangaSelected: (id) => selected = id,
    );
    await tester.tap(find.text(note.comment));
    await tester.pump();
    expect(selected, note.mangaId);
    expect(find.byType(BottomSheet), findsNothing);
  });
  for (final path in <String?>[null, 'missing-note-cover.png']) {
    testWidgets(
      'missing note artwork keeps its enlarged placeholder and navigation: $path',
      (tester) async {
        String? selected;
        final missing = ReaderNote(
          id: note.id,
          userId: note.userId,
          displayName: note.displayName,
          comment: note.comment,
          mangaId: note.mangaId,
          mangaTitle: note.mangaTitle,
          mangaCoverAssetPath: path,
        );
        await mount(
          tester,
          feed: HomeFeedData(readerNotes: [missing]),
          commentsSelected: (id) => selected = id,
        );
        await tester.pumpAndSettle();
        final cover = find.byKey(const ValueKey('reader-note-cover-test-note'));
        expectCoverEdges(tester);
        expect(
          find.descendant(
            of: cover,
            matching: find.byIcon(Icons.menu_book_rounded),
          ),
          findsOneWidget,
        );
        await tester.tap(cover);
        expect(selected, note.mangaId);
        expect(tester.takeException(), isNull);
      },
    );
  }
  for (final feedState in FeedState.values) {
    testWidgets('Continue is absent in $feedState, including placeholders', (
      tester,
    ) async {
      await mount(
        tester,
        feed: HomeFeedData(
          state: feedState,
          previewPlaceholders: true,
          continueReading: const [continueItem],
        ),
      );
      expect(find.text('Үргэлжлүүлэх'), findsNothing);
      expect(
        find.byKey(const PageStorageKey('home-continue-reading')),
        findsNothing,
      );
      final skeleton = tester.widgetList<SkeletonBar>(find.byType(SkeletonBar));
      expect(
        skeleton.any(
          (bar) =>
              bar.width == double.infinity && bar.height == double.infinity,
        ),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('scroll keeps the header fixed', (tester) async {
    await mount(tester);
    final before = tester.getTopLeft(find.byType(HomeHeader));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -640));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(HomeHeader)), before);
    expect(tester.takeException(), isNull);
  });

  testWidgets('large text preserves cards and note layout', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            textScaler: TextScaler.linear(2),
          ),
          child: Scaffold(
            body: ReaderNotesSection(
              notes: const [note],
              onNote: (_) {},
              onUser: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final cardSize = tester.getSize(
      find.byKey(const ValueKey('reader-note-card-size-test-note')),
    );
    expect(cardSize.width, 342);
    expect(cardSize.height, 202);
  });

  testWidgets('loading uses shapes without invented content', (tester) async {
    await mount(
      tester,
      feed: const HomeFeedData(
        state: FeedState.loading,
        notesState: FeedState.loading,
      ),
    );
    expect(find.byType(SkeletonBar), findsWidgets);
    expect(find.text('Test title'), findsNothing);
  });

  testWidgets(
    'notes advance every five seconds, loop and pause in background',
    (tester) async {
      final previousTab = activeTabLocation.value;
      activeTabLocation.value = null;
      addTearDown(() => activeTabLocation.value = previousTab);
      const other = ReaderNote(
        id: 'other',
        userId: 'other-user',
        displayName: 'Other',
        comment: 'Other comment',
        mangaId: 'test-manga',
        mangaTitle: 'Test title',
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: ReaderNotesSection(
              notes: const [note, other],
              onNote: (_) {},
              onUser: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();
      final row = find.descendant(
        of: find.byType(ReaderNotesSection),
        matching: find.byType(ListView),
      );
      final controller = tester.widget<ListView>(row).controller!;
      final start = controller.offset;
      await tester.pump(const Duration(milliseconds: 4999));
      expect(controller.offset, start);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      // Skin shimmer repeats, so only finish the carousel's current frame.
      await tester.pump(const Duration(milliseconds: 1));
      expect(controller.offset, greaterThan(start));
      await tester.pump(const Duration(milliseconds: 4450));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      await tester.pump(const Duration(milliseconds: 1));
      expect(controller.offset, closeTo(start, .1));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 10));
      expect(controller.offset, closeTo(start, .1));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      await tester.pump(const Duration(milliseconds: 1));
      expect(controller.offset, greaterThan(start));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('notes resume autoplay after rebuilding during a scroll', (
    tester,
  ) async {
    final previousTab = activeTabLocation.value;
    activeTabLocation.value = null;
    addTearDown(() => activeTabLocation.value = previousTab);
    const other = ReaderNote(
      id: 'rebuild-note',
      userId: 'other-user',
      displayName: 'Other',
      comment: 'Other comment',
      mangaId: 'test-manga',
      mangaTitle: 'Test title',
    );
    Widget view() => MaterialApp(
      theme: AppTheme.dark,
      home: Scaffold(
        body: ReaderNotesSection(
          notes: const [note, other],
          onNote: (_) {},
          onUser: (_) {},
        ),
      ),
    );
    await tester.pumpWidget(view());
    await tester.pump();
    final row = find.descendant(
      of: find.byType(ReaderNotesSection),
      matching: find.byType(ListView),
    );
    final controller = tester.widget<ListView>(row).controller!;
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(view());
    await tester.pump(const Duration(milliseconds: 550));
    await tester.pump(const Duration(milliseconds: 1));
    final afterRebuild = controller.offset;
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 550));
    await tester.pump(const Duration(milliseconds: 1));
    expect(controller.offset, isNot(closeTo(afterRebuild, .1)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('swiping notes past the last one loops without overflowing', (
    tester,
  ) async {
    final previousTab = activeTabLocation.value;
    activeTabLocation.value = null;
    addTearDown(() => activeTabLocation.value = previousTab);
    final notes = [
      for (var i = 0; i < 4; i++)
        ReaderNote(
          id: 'loop-$i',
          userId: 'user-$i',
          displayName: 'Reader $i',
          comment: 'Comment $i',
          mangaId: 'test-manga',
          mangaTitle: 'Test title',
        ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: ReaderNotesSection(
            notes: notes,
            onNote: (_) {},
            onUser: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();
    final row = find.descendant(
      of: find.byType(ReaderNotesSection),
      matching: find.byType(ListView),
    );
    final controller = tester.widget<ListView>(row).controller!;
    final start = controller.offset;
    // One swipe per note brings the first note back round.
    for (var i = 0; i < notes.length; i++) {
      await tester.fling(row, const Offset(-200, 0), 1500);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    }
    expect(controller.offset, closeTo(start, .5));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Home never renders Continue posters or invokes its legacy callback',
    (tester) async {
      ContinueReadingItem? selected;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: HomeScreen(
            items: const [],
            feed: const HomeFeedData(continueReading: [continueItem]),
            onContinueReading: (item) => selected = item,
          ),
        ),
      );

      expect(find.text('Үргэлжлүүлэх'), findsNothing);
      expect(find.text('72%'), findsNothing);
      expect(find.text('Test chapter'), findsNothing);
      final poster = find.byKey(const ValueKey('continue-reading-test-manga'));
      expect(poster, findsNothing);
      expect(selected, isNull);
    },
  );

  testWidgets('poster rows and ranking share the smooth snap carousel', (
    tester,
  ) async {
    await mount(
      tester,
      feed: const HomeFeedData(latestChapters: [manga], completed: [manga]),
    );

    expect(find.byType(EdgeCompressingCarousel), findsNWidgets(3));
    final carousels = tester
        .widgetList<EdgeCompressingCarousel>(
          find.byType(EdgeCompressingCarousel),
        )
        .toList();
    for (final carousel in carousels) {
      expect(carousel.itemSpacing, 16);
      expect(carousel.horizontalPadding, 20);
      expect(carousel.maxCoverScale, 1.025);
    }
    expect(
      carousels.where(
        (carousel) => carousel.borderRadius == BorderRadius.circular(15),
      ),
      hasLength(2),
    );
    expect(
      carousels.where(
        (carousel) => carousel.borderRadius == BorderRadius.circular(12),
      ),
      hasLength(1),
    );
    expect(
      carousels.where((carousel) => carousel.foregroundBuilder != null),
      hasLength(0),
    );
    expect(find.byType(PageView), findsNothing);
  });
}

void expectCoverEdges(WidgetTester tester) {
  final cover = tester.getRect(
    find.byKey(const ValueKey('reader-note-cover-test-note')),
  );
  final card = tester.getRect(
    find.byKey(const ValueKey('reader-note-card-size-test-note')),
  );
  expect(cover.top, closeTo(card.top + 1, .01));
  expect(cover.bottom, closeTo(card.bottom - 1, .01));
  expect(cover.right, closeTo(card.right - 1, .01));
  expect(
    cover.width,
    closeTo(math.min((card.height - 2) * 2 / 3, (card.width - 2) * .42), .01),
  );
}
