import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:dollsmanga_mobile_app/app/router/app_router.dart';
import 'package:dollsmanga_mobile_app/features/auth/auth_session.dart';
import 'package:dollsmanga_mobile_app/core/app_theme.dart';
import 'package:dollsmanga_mobile_app/core/catalog.dart';
import 'package:dollsmanga_mobile_app/core/local_state.dart';
import 'package:dollsmanga_mobile_app/core/widgets.dart';
import 'package:dollsmanga_mobile_app/core/comments/comment_sheet.dart';
import 'package:dollsmanga_mobile_app/features/manga_detail/manga_detail_screen.dart';
import 'package:dollsmanga_mobile_app/core/reader/reader_canvas.dart';
import 'package:dollsmanga_mobile_app/core/reader/reader_page.dart';
import 'package:dollsmanga_mobile_app/core/reader/reader_scroll_controller.dart';
import 'package:dollsmanga_mobile_app/core/theme/manga_detail_theme.dart';
import 'package:dollsmanga_mobile_app/features/manga_detail/widgets/inline_chapter_reader.dart';
import 'package:dollsmanga_mobile_app/features/manga_detail/widgets/chapter_collection.dart';
import 'package:dollsmanga_mobile_app/features/reader/reader_routes.dart';
import 'package:dollsmanga_mobile_app/features/reader/reader_module.dart';
import 'package:dollsmanga_mobile_app/features/reader/reader_screen.dart';
import 'package:dollsmanga_mobile_app/core/media/media_player.dart';
import 'package:dollsmanga_mobile_app/features/chat/application/chat_controller.dart';
import 'package:dollsmanga_mobile_app/features/chat/data/mock_chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/chat/domain/chat_repository.dart';

import 'support/fixture_page_images.dart';

class MemoryStorage implements LocalStorage {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String v) async {
    value = v;
  }
}

// Test-only contracts, never imported by production code.
const fixture = MangaDetailData(
  id: 'test',
  title: 'Test manga',
  description: 'Test description',
  chapters: [
    ChapterSummary(
      id: 'free',
      number: 1,
      access: ChapterAccess.free,
      pages: [
        ChapterPage(
          'page1',
          MediaRef('missing-test-only.png'),
          aspectRatio: .5,
        ),
        ChapterPage(
          'page2',
          MediaRef('missing-test-only-2.png'),
          aspectRatio: .5,
        ),
      ],
    ),
    ChapterSummary(id: 'locked', number: 2),
  ],
);

void main() {
  test(
    'bookmarks and favourites are independent and survive restart',
    () async {
      final disk = MemoryStorage(), state = LocalState(MemoryStorage());
      final first = LocalState(disk);
      await first.restore();
      first.toggleFavourite('m');
      expect(first.saved, isEmpty);
      first.toggleSaved('m');
      first.toggleFavourite('m');
      await first.flush();
      final second = LocalState(disk);
      await second.restore();
      expect(second.saved.keys, ['m']);
      expect(second.favourites, isEmpty);
      state.dispose();
      first.dispose();
      second.dispose();
    },
  );
  test(
    'checkpoint roundtrip stores page identity and relative offset',
    () async {
      final disk = MemoryStorage(), first = LocalState(MemoryStorage());
      final state = LocalState(disk);
      await state.restore();
      state.checkpoint(
        ReadingCheckpoint(
          mangaId: 'm',
          chapterId: 'c',
          pageId: 'p',
          pageIndex: 2,
          relativeOffset: .35,
          updatedAt: DateTime(2026),
          progress: .7,
        ),
      );
      state.toggleSaved('m');
      state.toggleSaved('m');
      state.offlineChapters.add('c');
      await state.flush();
      final restored = LocalState(disk);
      await restored.restore();
      expect(restored.latest('m')!.relativeOffset, .35);
      expect(restored.latest('m')!.pageId, 'p');
      expect(restored.offlineChapters, contains('c'));
      expect(restored.saved, isEmpty);
      first.dispose();
      state.dispose();
      restored.dispose();
    },
  );
  test('corrupt storage is not silently overwritten', () async {
    final disk = MemoryStorage()..value = 'corrupt';
    final state = LocalState(disk);
    await state.restore();
    state.toggleSaved('m');
    await Future<void>.delayed(Duration.zero);
    expect(state.persistenceError, isNotNull);
    expect(disk.value, 'corrupt');
    state.dispose();
  });
  test('media focus pauses the previous player', () {
    var first = 0, second = 0;
    MediaFocus.register('one', () => first++);
    MediaFocus.register('two', () => second++);
    MediaFocus.acquire('one');
    expect(first, 0);
    expect(second, 1);
    MediaFocus.pauseAll();
    expect(first, 1);
    expect(second, 2);
    MediaFocus.unregister('one');
    MediaFocus.unregister('two');
  });
  Future<LocalState> mount(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(390, 844),
    double scale = 1,
    MangaDetailData data = fixture,
    ReadingCheckpoint? checkpoint,
    EdgeInsets safePadding = EdgeInsets.zero,
    bool reducedMotion = true,
  }) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = LocalState(MemoryStorage());
    await store.restore();
    if (checkpoint != null) store.checkpoint(checkpoint);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStateProvider.overrideWithValue(store),
          catalogProvider.overrideWithValue(LocalCatalog(manga: [data])),
          chatRepositoryProvider.overrideWithValue(MockChatRepository()),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              padding: safePadding,
              textScaler: TextScaler.linear(scale),
              disableAnimations: reducedMotion,
            ),
            child: child,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return store;
  }

  testWidgets('locked direct Reader route never opens pages', (tester) async {
    final state = await mount(
      tester,
      const ReaderScreen(mangaId: 'test', chapterId: 'locked'),
    );
    expect(find.text('Бүлэг түгжээтэй'), findsOneWidget);
    expect(find.byType(ReaderPage), findsNothing);
    expect(state.history, isEmpty);
  });

  for (final width in [360.0, 390.0, 768.0, 1024.0]) {
    for (final empty in [false, true]) {
      testWidgets(
        'direct Detail comments align below pinned tabs at $width, 200% text, empty=$empty',
        (tester) async {
          CommentSession.threads.remove('manga:test');
          final data = MangaDetailData(
            id: 'test',
            title: 'Test manga',
            chapters: fixture.chapters,
            comments: empty
                ? const []
                : [
                    MangaCommentSummary(
                      author: 'Номин',
                      text: 'Only existing comment',
                      createdAt: DateTime(2026),
                    ),
                  ],
          );
          await mount(
            tester,
            const MangaDetailScreen(id: 'test', openComments: true),
            data: data,
            size: Size(width, 844),
            scale: 2,
            safePadding: const EdgeInsets.only(top: 24, bottom: 16),
          );
          final scroll = tester
              .widget<CustomScrollView>(find.byType(CustomScrollView))
              .controller!;
          final tabs = tester.getRect(
            find.byKey(const ValueKey('detail-tab-comments')),
          );
          final content = empty
              ? find.text(
                  'Одоогоор коммент байхгүй байна. Та анхны комментийг үлдээгээрэй!',
                )
              : find.byType(CommentFeedCard);
          final rect = tester.getRect(content);
          expect(scroll.offset, greaterThan(0));
          expect(tabs.top, closeTo(72, 1));
          expect(rect.top, greaterThanOrEqualTo(tabs.bottom));
          expect(rect.top, lessThan(844 - 180));
          expect(find.byType(ThreadCommentComposer), findsOneWidget);
          expect(
            tester
                .widget<TextField>(find.byType(TextField))
                .focusNode!
                .hasFocus,
            isFalse,
          );
          expect(find.byType(InlineChapterReader), findsNothing);
          final before = scroll.offset;
          await tester.pump(const Duration(milliseconds: 500));
          expect(scroll.offset, closeTo(before, .01));
          scroll.jumpTo(before - 20);
          final manualOffset = scroll.offset;
          CommentSession.changed();
          await tester.pumpAndSettle();
          expect(scroll.offset, closeTo(manualOffset, .01));
          await tester.tap(find.byKey(const ValueKey('detail-tab-chapters')));
          await tester.pumpAndSettle();
          expect(find.byType(ChapterCollection), findsOneWidget);
          expect(find.byType(ThreadCommentComposer), findsNothing);
          await tester.pump(const Duration(seconds: 1));
          expect(find.byType(ChapterCollection), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }
  for (final entry in ['detail-next', 'reader-next', 'reader-swipe']) {
    testWidgets('$entry opens the next cover instead of its saved checkpoint', (
      tester,
    ) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final data = MangaDetailData(
        id: 'test',
        title: fixture.title,
        chapters: [
          fixture.chapters.first,
          const ChapterSummary(
            id: 'second',
            number: 2,
            access: ChapterAccess.free,
            pages: [
              ChapterPage(
                'second-one',
                MediaRef('missing-test.png'),
                aspectRatio: .5,
              ),
              ChapterPage(
                'second-two',
                MediaRef('missing-test.png'),
                aspectRatio: .5,
              ),
            ],
          ),
        ],
      );
      final state = LocalState(MemoryStorage());
      await state.restore();
      state.preference('continuousReader', false);
      state.checkpoint(
        ReadingCheckpoint(
          mangaId: 'test',
          chapterId: 'second',
          pageId: 'second-two',
          pageIndex: 1,
          relativeOffset: .75,
          progress: .9,
          updatedAt: DateTime(2026),
        ),
      );
      state.checkpoint(
        ReadingCheckpoint(
          mangaId: 'test',
          chapterId: 'free',
          pageId: 'page1',
          pageIndex: 0,
          relativeOffset: .1,
          progress: .1,
          updatedAt: DateTime.now(),
        ),
      );
      final router = GoRouter(
        initialLocation: entry == 'detail-next'
            ? '/detail'
            : ReaderRoutes.location('test', 'free', start: true),
        routes: [
          GoRoute(
            path: '/detail',
            builder: (_, _) => const MangaDetailScreen(id: 'test'),
          ),
          ...const ReaderModule().routes,
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localStateProvider.overrideWithValue(state),
            catalogProvider.overrideWithValue(LocalCatalog(manga: [data])),
            chatRepositoryProvider.overrideWithValue(MockChatRepository()),
          ],
          child: MaterialApp.router(theme: AppTheme.dark, routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      if (entry == 'detail-next') {
        tester
            .widget<InlineChapterReader>(find.byType(InlineChapterReader))
            .onNext!();
      } else if (entry == 'reader-next') {
        await tester.tap(find.byTooltip('Дараагийн бүлэг'));
      } else {
        await tester.drag(find.byType(ListView), const Offset(-150, 0));
      }
      await tester.pumpAndSettle();
      final reader = tester.widget<ReaderScreen>(find.byType(ReaderScreen));
      expect(reader.chapterId, 'second');
      expect(reader.start, isTrue);
      final list = tester.widget<ListView>(find.byType(ListView));
      expect(list.controller!.offset, 0);
      expect(
        tester.getTopLeft(find.byType(ReaderChapterCoverPanel)).dy,
        tester.getTopLeft(find.byType(ListView)).dy,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      router.dispose();
      state.dispose();
    });
  }
  testWidgets(
    'Continue has no cover, bubbles or toggle regardless of the saved preference',
    (tester) async {
      final data = MangaDetailData(
        id: 'test',
        title: fixture.title,
        chapters: fixture.chapters,
        comments: [
          MangaCommentSummary(
            author: 'Номин',
            text: 'Existing manga comment',
            createdAt: DateTime(2026),
            chapterLabel: 'Бүлэг 9',
          ),
        ],
      );
      final state = await mount(
        tester,
        const MangaDetailScreen(id: 'test'),
        data: data,
      );
      expect(find.byType(ReaderChapterCoverPanel), findsNothing);
      expect(find.byType(ReaderCoverComments), findsNothing);
      expect(
        find.byKey(const ValueKey('reader-cover-comments-toggle')),
        findsNothing,
      );
      expect(find.byType(ReaderPanel), findsNWidgets(2));
      expect(state.feature('reader.coverComments.v1')['enabled'], isNot(false));
      state.setFeature('reader.coverComments.v1', {'enabled': false});
      await tester.pump();
      expect(find.byType(ReaderChapterCoverPanel), findsNothing);
      expect(find.byType(ReaderCoverComments), findsNothing);
      expect(
        find.byKey(const ValueKey('reader-cover-comments-toggle')),
        findsNothing,
      );
      expect(state.feature('reader.coverComments.v1')['enabled'], isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'a near-end handoff does not get clamped away from its artwork anchor',
    (tester) async {
      const width = 390.0;
      final initial = readerChapterCoverHeight(width) + 780 + 780 * .99;
      await mount(
        tester,
        ReaderScreen(
          mangaId: 'test',
          chapterId: 'free',
          handoff: ReaderHandoff(
            pageId: 'page2',
            pageIndex: 1,
            relativeOffset: .99,
            initialScrollOffset: initial,
            sourceCanvasWidth: width,
            palette: const MangaDetailPalette(
              background: Colors.black,
              surface: Colors.black,
              accent: Colors.white,
              foreground: Colors.white,
            ),
          ),
        ),
      );
      final list = tester.widget<ListView>(find.byType(ListView));
      expect(list.controller!.offset, closeTo(initial, .01));
      expect(list.padding!.resolve(TextDirection.ltr).bottom, greaterThan(0));
      await tester.pumpWidget(const SizedBox());
    },
  );
  for (final width in [360.0, 390.0, 768.0, 1024.0]) {
    testWidgets(
      'Continue starts directly at its saved page without a cover at $width',
      (tester) async {
        final state = await mount(
          tester,
          const MangaDetailScreen(id: 'test'),
          size: Size(width, 844),
          scale: 2,
          checkpoint: ReadingCheckpoint(
            mangaId: 'test',
            chapterId: 'free',
            pageId: 'page2',
            pageIndex: 1,
            relativeOffset: .35,
            updatedAt: DateTime(2026),
            progress: .7,
          ),
        );
        final inline = find.byType(InlineChapterReader);
        expect(inline, findsOneWidget);
        expect(tester.getSize(inline).width, width.clamp(0.0, 480.0));
        expect(find.byType(ReaderChapterCoverPanel), findsNothing);
        expect(find.byType(ReaderCoverComments), findsNothing);
        expect(
          tester
              .widgetList<ReaderPanel>(find.byType(ReaderPanel))
              .map((panel) => panel.page.id),
          ['page2'],
        );
        expect(
          tester.widget<ReaderPanel>(find.byType(ReaderPanel)).reveal,
          isFalse,
        );
        // Checkpoint notifications don't crop or replace the running preview.
        state.checkpoint(
          ReadingCheckpoint(
            mangaId: 'test',
            chapterId: 'free',
            pageId: 'page1',
            pageIndex: 0,
            relativeOffset: .1,
            updatedAt: DateTime(2027),
            progress: .1,
          ),
        );
        await tester.pump();
        expect(
          tester.widget<ReaderPanel>(find.byType(ReaderPanel)).page.id,
          'page2',
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets(
    'Continue starts at page one without a cover when there is no history',
    (tester) async {
      await mount(tester, const MangaDetailScreen(id: 'test'));
      expect(find.byType(ReaderChapterCoverPanel), findsNothing);
      expect(find.byType(ReaderCoverComments), findsNothing);
      expect(
        tester
            .widgetList<ReaderPanel>(find.byType(ReaderPanel))
            .map((panel) => panel.page.id),
        ['page1', 'page2'],
      );
      expect(
        tester
            .widget<InlineChapterReader>(find.byType(InlineChapterReader))
            .chapter
            .id,
        'free',
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
  for (final width in [360.0, 390.0, 768.0, 1024.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('compact chapter card at $width, text scale $scale', (
        tester,
      ) async {
        final state = LocalState(MemoryStorage());
        await state.restore();
        const chapter = ChapterSummary(
          id: 'compact',
          number: 1,
          title: 'Бүлэг 1',
          thumbnail: MediaRef('missing-thumbnail.png'),
          access: ChapterAccess.free,
          likes: 17,
        );
        const palette = MangaDetailPalette(
          background: Colors.black,
          surface: Color(0xFF0F172A),
          accent: Colors.white,
          foreground: Colors.white,
        );
        state.checkpoint(
          ReadingCheckpoint(
            mangaId: 'test',
            chapterId: chapter.id,
            pageId: 'read-page',
            pageIndex: 0,
            relativeOffset: 1,
            progress: 1,
            updatedAt: DateTime(2026),
          ),
        );
        var opens = 0;
        await mount(
          tester,
          Scaffold(
            body: Center(
              child: SizedBox(
                width: width.clamp(0.0, 480.0),
                child: ChapterCollection(
                  manga: fixture,
                  chapters: const [chapter],
                  palette: palette,
                  checkpoint: state.latest('test'),
                  mode: ChapterViewMode.list,
                  onOpen: (_) => opens++,
                ),
              ),
            ),
          ),
          size: Size(width, 844),
          scale: scale,
        );
        final thumbnail = find.byKey(
          const ValueKey('chapter-thumbnail-compact'),
        );
        expect(tester.getSize(thumbnail), const Size(44, 60));
        if (scale == 1) {
          expect(
            tester
                .getSize(find.byKey(const ValueKey('chapter-card-compact')))
                .height,
            // 60px thumbnail plus 12px of vertical card padding on each side.
            84,
          );
        }
        expect(find.text('Бүлэг 1'), findsOneWidget);
        expect(find.text('17'), findsOneWidget);
        expect(find.byIcon(Icons.check_circle), findsNothing);
        expect(state.history.containsKey(chapter.id), isTrue);
        final card = tester.widget<Material>(
          find.byKey(const ValueKey('chapter-card-compact')),
        );
        expect(card.color, palette.cardBackground);
        expect(
          (card.shape! as RoundedRectangleBorder).side.color,
          palette.accent,
        );
        expect(
          tester.widget<MediaImage>(find.byType(MediaImage)).media,
          chapter.thumbnail,
        );
        await tester.tap(find.text('Бүлэг 1'));
        expect(opens, 1);
        expect(find.byTooltip('Offline хадгалах'), findsNothing);
        expect(find.byIcon(Icons.download_rounded), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        state.dispose();
      });
    }
    testWidgets(
      'preview inset expands with scroll at $width without a route jump',
      (tester) async {
        final scroll = ReaderScrollController();
        final state = LocalState(MemoryStorage());
        await state.restore();
        final canvas = width.clamp(0.0, 480.0);
        var handoffs = 0;
        await mount(
          tester,
          Scaffold(
            body: Center(
              child: SizedBox(
                width: canvas,
                child: ListView(
                  controller: scroll,
                  children: [
                    const SizedBox(height: 240),
                    InlineChapterReader(
                      manga: fixture,
                      chapter: fixture.chapters.first,
                      checkpoint: ReadingCheckpoint(
                        mangaId: 'test',
                        chapterId: 'free',
                        pageId: 'page1',
                        pageIndex: 0,
                        relativeOffset: .2,
                        progress: .1,
                        updatedAt: DateTime(2026),
                      ),
                      palette: const MangaDetailPalette(
                        background: Colors.black,
                        surface: Color(0xFF0F172A),
                        accent: Colors.white,
                        foreground: Colors.white,
                      ),
                      scrollController: scroll,
                      store: state,
                      onNext: null,
                      onHandoff: (_) async {
                        handoffs++;
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
          size: Size(width, 844),
          reducedMotion: false,
        );
        final page = find.byKey(const ValueKey('page1'));
        expect(tester.getSize(page).width, canvas - 32);
        expect(
          tester
              .widget<ClipRRect>(
                find.byKey(const ValueKey('continue-artwork-frame')),
              )
              .borderRadius,
          BorderRadius.circular(12),
        );
        scroll.jumpTo(160);
        await tester.pump();
        final partialRect = tester.getRect(page);
        final partialAnchor = partialRect.top + partialRect.height * .2;
        await tester.pumpAndSettle();
        expect(tester.getSize(page).width, greaterThan(canvas - 32));
        expect(tester.getSize(page).width, lessThan(canvas));
        final resizedPartial = tester.getRect(page);
        expect(
          resizedPartial.top + resizedPartial.height * .2,
          closeTo(partialAnchor, .1),
        );
        scroll.jumpTo(240);
        await tester.pump();
        final fullRect = tester.getRect(page);
        final fullAnchor = fullRect.top + fullRect.height * .2;
        await tester.pumpAndSettle();
        expect(tester.getSize(page).width, canvas);
        expect(
          tester
              .widget<ClipRRect>(
                find.byKey(const ValueKey('continue-artwork-frame')),
              )
              .borderRadius,
          BorderRadius.zero,
        );
        final resizedFull = tester.getRect(page);
        expect(
          resizedFull.top + resizedFull.height * .2,
          closeTo(fullAnchor, .1),
        );
        expect(handoffs, 0); // A programmatic offset cannot arm navigation.
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        scroll.dispose();
        state.dispose();
      },
    );
  }
  for (final end in ['readable', 'locked', 'final']) {
    testWidgets('completed Continue advances or restarts for $end', (
      tester,
    ) async {
      final data = MangaDetailData(
        id: 'test',
        title: fixture.title,
        chapters: [
          fixture.chapters.first,
          if (end != 'final')
            ChapterSummary(
              id: 'second',
              number: 2,
              access: end == 'locked'
                  ? ChapterAccess.locked
                  : ChapterAccess.free,
              pages: const [
                ChapterPage(
                  'second-page',
                  MediaRef('missing.png'),
                  aspectRatio: .5,
                ),
              ],
            ),
        ],
      );
      await mount(
        tester,
        const MangaDetailScreen(id: 'test'),
        data: data,
        checkpoint: ReadingCheckpoint(
          mangaId: 'test',
          chapterId: 'free',
          pageId: 'page2',
          pageIndex: 1,
          relativeOffset: .65,
          progress: 1,
          updatedAt: DateTime(2026),
        ),
      );
      if (end != 'final') {
        expect(find.byKey(const ValueKey('page2')), findsNothing);
      }
      if (end == 'readable') {
        final inline = tester.widget<InlineChapterReader>(
          find.byType(InlineChapterReader),
        );
        expect(inline.chapter.id, 'second');
        expect(inline.checkpoint, isNull);
        expect(find.byType(ReaderChapterCoverPanel), findsNothing);
        expect(find.byKey(const ValueKey('second-page')), findsOneWidget);
      } else if (end == 'final') {
        final inline = tester.widget<InlineChapterReader>(
          find.byType(InlineChapterReader),
        );
        expect(inline.chapter.id, 'free');
        expect(inline.checkpoint, isNull);
        expect(inline.onNext, isNull);
        expect(find.byKey(const ValueKey('page1')), findsOneWidget);
        expect(find.byKey(const ValueKey('page2')), findsOneWidget);
        expect(find.text('Бүх бүлгийг уншиж дууслаа'), findsNothing);
      } else {
        expect(find.byType(InlineChapterReader), findsNothing);
        expect(find.text('Бүлэг түгжээтэй'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
  for (final mode in [false, true]) {
    testWidgets(
      'Reader marks the final artwork edge complete in continuous=$mode',
      (tester) async {
        final state = await mount(
          tester,
          const ReaderScreen(mangaId: 'test', chapterId: 'free'),
        );
        state.preference('continuousReader', mode);
        await tester.pumpAndSettle();
        final list = tester.widget<ListView>(find.byType(ListView));
        final width = tester.getSize(find.byType(ListView)).width;
        final end =
            readerChapterCoverHeight(width) +
            fixture.chapters.first.pages.fold<double>(
              0,
              (sum, page) => sum + width / page.aspectRatio,
            );
        list.controller!.jumpTo(
          end - list.controller!.position.viewportDimension + 1,
        );
        await tester.pump(const Duration(milliseconds: 400));
        expect(state.history['free']!.progress, 1);
        expect(state.history['free']!.pageId, 'page2');
        expect(state.history['free']!.relativeOffset, 1);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets('Reader without audio shows its inactive volume state', (
    tester,
  ) async {
    await mount(tester, const ReaderScreen(mangaId: 'test', chapterId: 'free'));
    expect(find.byTooltip('Энэ бүлэгт дуу байхгүй'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byTooltip('Энэ бүлэгт дуу байхгүй'),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is AppSvgIcon && widget.asset == AppIconAssets.volumeOff,
        ),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Энэ бүлэгт дуу байхгүй'));
    await tester.pump();
    expect(find.text('Одоогоор дуу байхгүй.'), findsOneWidget);
    expect(find.byType(ChapterAudio), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'continuous Reader checkpoints the latest chapter, not the first',
    (tester) async {
      final data = MangaDetailData(
        id: 'test',
        title: 'Test manga',
        chapters: [
          fixture.chapters.first,
          const ChapterSummary(
            id: 'second',
            number: 2,
            access: ChapterAccess.free,
            pages: [
              ChapterPage(
                'second-page',
                MediaRef('missing-test.png'),
                aspectRatio: .5,
              ),
            ],
          ),
        ],
      );
      final state = await mount(
        tester,
        const ReaderScreen(mangaId: 'test', chapterId: 'free'),
        data: data,
      );
      await tester.tap(find.byTooltip('Нэмэлт тохиргоо'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Тасралтгүй унших'));
      await tester.pumpAndSettle();
      final list = tester.widget<ListView>(find.byType(ListView));
      final width = tester.getSize(find.byType(ListView)).width;
      final target =
          readerChapterCoverHeight(width) +
          4 * width +
          readerChapterTransitionHeight +
          readerChapterCoverHeight(width) +
          50;
      list.controller!.jumpTo(target);
      await tester.pump(const Duration(milliseconds: 400));
      expect(state.latest('test')!.chapterId, 'second');
      expect(state.latest('test')!.pageId, 'second-page');
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localStateProvider.overrideWithValue(state),
            catalogProvider.overrideWithValue(LocalCatalog(manga: [data])),
            chatRepositoryProvider.overrideWithValue(MockChatRepository()),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const MangaDetailScreen(id: 'test'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<InlineChapterReader>(find.byType(InlineChapterReader))
            .chapter
            .id,
        'second',
      );
      expect(find.byType(ReaderChapterCoverPanel), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'Continue does not silently replace a locked checkpoint chapter',
    (tester) async {
      await mount(
        tester,
        const MangaDetailScreen(id: 'test'),
        checkpoint: ReadingCheckpoint(
          mangaId: 'test',
          chapterId: 'locked',
          pageId: 'old',
          pageIndex: 0,
          relativeOffset: .2,
          updatedAt: DateTime(2026),
          progress: .2,
        ),
      );
      expect(find.text('Бүлэг түгжээтэй'), findsOneWidget);
      expect(find.byType(InlineChapterReader), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('Continue explains a deleted chapter fallback', (tester) async {
    await mount(
      tester,
      const MangaDetailScreen(id: 'test'),
      checkpoint: ReadingCheckpoint(
        mangaId: 'test',
        chapterId: 'deleted',
        pageId: 'old',
        pageIndex: 0,
        relativeOffset: .2,
        updatedAt: DateTime(2026),
        progress: .2,
      ),
    );
    expect(find.textContaining('Хадгалсан бүлэг олдсонгүй'), findsOneWidget);
    expect(
      tester
          .widget<InlineChapterReader>(find.byType(InlineChapterReader))
          .chapter
          .id,
      'free',
    );
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'Reader handoff restores once with matching canvas and no reveal',
    (tester) async {
      const palette = MangaDetailPalette(
        background: Colors.black,
        surface: Color(0xFF0F172A),
        accent: Colors.white,
        foreground: Colors.white,
      );
      final expected = readerChapterCoverHeight(390) + 780 + 780 * .25;
      await mount(
        tester,
        ReaderScreen(
          mangaId: 'test',
          chapterId: 'free',
          handoff: ReaderHandoff(
            pageId: 'page2',
            pageIndex: 1,
            relativeOffset: .25,
            palette: palette,
            sourceCanvasWidth: 390,
            initialScrollOffset: expected,
            viewportOffset: 12,
          ),
        ),
      );
      final list = tester.widget<ListView>(find.byType(ListView));
      expect(list.controller!.offset, closeTo(expected - 12, .01));
      // Reader keeps its own cover, but the handoff starts on saved artwork.
      expect(find.byType(ReaderCoverComments).hitTestable(), findsNothing);
      final artwork = tester.getRect(find.byKey(const ValueKey('page2')));
      expect(artwork.top + artwork.height * .25, closeTo(12, .01));
      final before = list.controller!.offset;
      await tester.pump(const Duration(milliseconds: 400));
      expect(list.controller!.offset, before);
      expect(
        tester
            .widgetList<ReaderPanel>(find.byType(ReaderPanel))
            .every((panel) => !panel.reveal),
        isTrue,
      );
      expect(tester.getSize(find.byType(ListView)).width, 390);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('Inline handoff waits for drag release and only fires once', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final scroll = ReaderScrollController();
    final store = LocalState(MemoryStorage());
    await store.restore();
    final calls = <ReaderHandoff>[];
    final headerValues = <double>[];
    await tester.pumpWidget(
      MaterialApp(
        builder: fixturePageImageBuilder,
        home: Scaffold(
          body: ListView(
            controller: scroll,
            children: [
              const SizedBox(height: 160),
              InlineChapterReader(
                manga: fixture,
                chapter: fixture.chapters.first,
                checkpoint: ReadingCheckpoint(
                  mangaId: 'test',
                  chapterId: 'free',
                  pageId: 'page1',
                  pageIndex: 0,
                  relativeOffset: 0,
                  updatedAt: DateTime(2026),
                  progress: 0,
                ),
                palette: const MangaDetailPalette(
                  background: Colors.black,
                  surface: Color(0xFF0F172A),
                  accent: Colors.white,
                  foreground: Colors.white,
                ),
                scrollController: scroll,
                store: store,
                onNext: null,
                onHandoff: (value) async {
                  calls.add(value);
                },
                onHeaderVisibilityChanged: headerValues.add,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await settlePageImages(tester);
    final drag = await tester.startGesture(const Offset(200, 450));
    await drag.moveBy(const Offset(0, -100));
    await tester.pump(const Duration(milliseconds: 16));
    // Loaded artwork has a double-tap (like) recognizer, so the drag only
    // wins the gesture arena on this first move and its delta is not applied.
    // This second step is what moves the header through its fade.
    await drag.moveBy(const Offset(0, -100));
    await tester.pump(const Duration(milliseconds: 16));
    await drag.moveBy(const Offset(0, -180));
    await tester.pump(const Duration(milliseconds: 16));
    expect(scroll.dragging, isTrue);
    expect(calls, isEmpty);
    await drag.up();
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    expect(calls, hasLength(1));
    expect(
      calls.single.sourceCanvasWidth,
      tester.getSize(find.byType(InlineChapterReader)).width,
    );
    expect(calls.single.scrollVelocity.isFinite, isTrue);
    expect(calls.single.pageId, store.latest('test')!.pageId);
    expect(find.byType(ReaderChapterCoverPanel), findsNothing);
    final canvasWidth = calls.single.sourceCanvasWidth!;
    final index = fixture.chapters.first.pages.indexWhere(
      (page) => page.id == calls.single.pageId,
    );
    final readerOffset =
        readerChapterCoverHeight(canvasWidth) +
        fixture.chapters.first.pages
            .take(index)
            .fold<double>(
              0,
              (sum, page) => sum + canvasWidth / page.aspectRatio,
            ) +
        canvasWidth /
            fixture.chapters.first.pages[index].aspectRatio *
            calls.single.relativeOffset;
    expect(calls.single.initialScrollOffset, closeTo(readerOffset, .01));
    final page = tester.getRect(find.byKey(ValueKey(calls.single.pageId)));
    expect(
      page.top + page.height * calls.single.relativeOffset,
      closeTo(calls.single.viewportOffset, .01),
    );
    expect(headerValues.last, 0);
    expect(headerValues.any((value) => value > 0 && value < 1), isTrue);
    await tester.pump(const Duration(milliseconds: 400));
    expect(calls, hasLength(1));
    await tester.pumpWidget(const SizedBox());
    scroll.dispose();
    store.dispose();
  });
  for (final resumed in [false, true]) {
    testWidgets(
      'a short ${resumed ? "resumed tail" : "first page"} has enough scroll range to hand off',
      (tester) async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        final scroll = ReaderScrollController();
        final state = LocalState(MemoryStorage());
        await state.restore();
        var calls = 0;
        await tester.pumpWidget(
          MaterialApp(
            builder: fixturePageImageBuilder,
            home: Scaffold(
              body: ListView(
                controller: scroll,
                children: [
                  const SizedBox(height: 160),
                  InlineChapterReader(
                    manga: fixture,
                    chapter: resumed
                        ? fixture.chapters.first
                        : const ChapterSummary(
                            id: 'short-first',
                            number: 1,
                            pages: [
                              ChapterPage(
                                'short-page',
                                MediaRef('missing-short.png'),
                                aspectRatio: 8,
                              ),
                            ],
                          ),
                    checkpoint: resumed
                        ? ReadingCheckpoint(
                            mangaId: 'test',
                            chapterId: 'free',
                            pageId: 'page2',
                            pageIndex: 1,
                            relativeOffset: .99,
                            updatedAt: DateTime(2026),
                            progress: .99,
                          )
                        : null,
                    palette: const MangaDetailPalette(
                      background: Colors.black,
                      surface: Color(0xFF0F172A),
                      accent: Colors.white,
                      foreground: Colors.white,
                    ),
                    scrollController: scroll,
                    store: state,
                    onNext: null,
                    onHandoff: (_) async {
                      calls++;
                    },
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();
        await settlePageImages(tester);
        expect(find.byType(ReaderChapterCoverPanel), findsNothing);
        expect(
          tester.getSize(find.byType(InlineChapterReader)).height,
          greaterThanOrEqualTo(
            MediaQuery.sizeOf(tester.element(find.byType(InlineChapterReader)))
                .height,
          ),
        );
        final gesture = await tester.startGesture(const Offset(200, 400));
        await gesture.moveBy(const Offset(0, -20));
        await tester.pump(const Duration(milliseconds: 16));
        await gesture.moveBy(const Offset(0, -161));
        await tester.pump(const Duration(milliseconds: 500));
        await gesture.up();
        await tester.pumpAndSettle();
        expect(calls, 1);
        await tester.pumpWidget(const SizedBox());
        scroll.dispose();
        state.dispose();
      },
    );
  }
  testWidgets(
    'Reader cover comments ignore the retired visibility preference',
    (tester) async {
      final state = await mount(
        tester,
        const ReaderScreen(mangaId: 'test', chapterId: 'free'),
      );
      state.setFeature('reader.coverComments.v1', {'enabled': false});
      await tester.pump();
      expect(
        find.byKey(const ValueKey('reader-cover-comments-toggle')),
        findsNothing,
      );
      expect(find.byType(ReaderCoverComments), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'legacy handoff is positioned before layout and honours SafeArea width',
    (tester) async {
      const palette = MangaDetailPalette(
        background: Colors.black,
        surface: Color(0xFF0F172A),
        accent: Colors.white,
        foreground: Colors.white,
      );
      await mount(
        tester,
        const ReaderScreen(
          mangaId: 'test',
          chapterId: 'free',
          handoff: ReaderHandoff(
            pageId: 'page2',
            pageIndex: 1,
            relativeOffset: .2,
            palette: palette,
          ),
        ),
        safePadding: const EdgeInsets.symmetric(horizontal: 16),
      );
      final list = tester.widget<ListView>(find.byType(ListView));
      expect(tester.getSize(find.byType(ListView)).width, 358);
      final expected = readerChapterCoverHeight(358) + 716 + 716 * .2;
      expect(list.controller!.offset, closeTo(expected, .01));
      await tester.pump(const Duration(milliseconds: 100));
      expect(list.controller!.offset, closeTo(expected, .01));
      await tester.pumpWidget(const SizedBox());
      await mount(
        tester,
        const MangaDetailScreen(id: 'test'),
        safePadding: const EdgeInsets.symmetric(horizontal: 16),
      );
      expect(tester.getSize(find.byType(InlineChapterReader)).width, 358);
      await tester.pumpWidget(const SizedBox());
    },
  );
  for (final replaceChapter in [false, true]) {
    for (final systemBack in [false, true]) {
      testWidgets(
        'Reader Back shows nested Detail, replace=$replaceChapter, systemBack=$systemBack',
        (tester) async {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
          final data = MangaDetailData(
            id: 'test',
            title: 'Test manga',
            chapters: [
              fixture.chapters.first,
              const ChapterSummary(
                id: 'second',
                number: 2,
                access: ChapterAccess.free,
                pages: [
                  ChapterPage(
                    'second-page',
                    MediaRef('missing-test.png'),
                    aspectRatio: .5,
                  ),
                ],
              ),
            ],
          );
          final state = LocalState(MemoryStorage());
          await state.restore();
          state.preference('continuousReader', false);
          state.checkpoint(
            ReadingCheckpoint(
              mangaId: 'test',
              chapterId: 'free',
              pageId: 'page1',
              pageIndex: 0,
              relativeOffset: 0,
              updatedAt: DateTime(2026),
              progress: 0,
            ),
          );
          final router = GoRouter(
            initialLocation: '/detail',
            routes: [
              ShellRoute(
                builder: (_, _, child) => child,
                routes: [
                  GoRoute(
                    path: '/detail',
                    builder: (_, _) => const MangaDetailScreen(id: 'test'),
                  ),
                ],
              ),
              ...const ReaderModule().routes,
            ],
          );
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                localStateProvider.overrideWithValue(state),
                catalogProvider.overrideWithValue(LocalCatalog(manga: [data])),
                chatRepositoryProvider.overrideWithValue(MockChatRepository()),
              ],
              child: MaterialApp.router(
                theme: AppTheme.dark,
                builder: fixturePageImageBuilder,
                routerConfig: router,
              ),
            ),
          );
          await tester.pumpAndSettle();
          for (
            var i = 0;
            i < 15 && find.byType(ReaderScreen).evaluate().isEmpty;
            i++
          ) {
            await tester.drag(
              find.byType(CustomScrollView),
              const Offset(0, -160),
            );
            await tester.pumpAndSettle();
            await settlePageImages(tester);
          }
          expect(find.byType(ReaderScreen), findsOneWidget);
          // Replacement must preserve the same return behavior as a direct handoff.
          if (replaceChapter) {
            await tester.drag(find.byType(ListView), const Offset(-150, 0));
            await tester.pumpAndSettle();
          }
          final currentChapter = replaceChapter ? 'second' : 'free';
          expect(
            tester.widget<ReaderScreen>(find.byType(ReaderScreen)).chapterId,
            currentChapter,
          );
          expect(
            tester.widget<ReaderScreen>(find.byType(ReaderScreen)).returnTo,
            '/detail',
          );
          // The nested Detail remains current in its own Navigator, but its
          // preview must stay frozen until the root Reader actually closes.
          expect(
            tester
                .widget<InlineChapterReader>(
                  find.byType(InlineChapterReader, skipOffstage: false),
                )
                .chapter
                .id,
            'free',
          );
          if (!systemBack) {
            // A handoff Reader, including its replacement chapter, starts with
            // hidden chrome. Reveal the actual Back button.
            await tester.tapAt(tester.getCenter(find.byType(ListView)));
            // Artwork also listens for a double tap (like), which holds the
            // single tap back until the double-tap window has passed.
            await tester.pump(
              kDoubleTapTimeout + const Duration(milliseconds: 50),
            );
            await tester.pumpAndSettle();
          }
          final readerList = tester.widget<ListView>(find.byType(ListView));
          final width = tester.getSize(find.byType(ListView)).width;
          readerList.controller!.jumpTo(readerChapterCoverHeight(width) + 50);
          // Exit before the scroll debounce; Back must persist this position.
          if (systemBack) {
            await tester.binding.handlePopRoute();
          } else {
            await tester.tap(find.byTooltip('Буцах'));
          }
          await tester.pumpAndSettle();
          expect(find.byType(ReaderScreen), findsNothing);
          expect(router.state.uri.path, '/detail');
          expect(state.latest('test')!.chapterId, currentChapter);
          final detailScroll = tester
              .widget<CustomScrollView>(find.byType(CustomScrollView))
              .controller!;
          expect(detailScroll.offset, detailScroll.position.minScrollExtent);
          expect(
            tester
                .widget<InlineChapterReader>(find.byType(InlineChapterReader))
                .chapter
                .id,
            currentChapter,
          );
          expect(find.byType(ReaderChapterCoverPanel), findsNothing);
          await tester.pump(const Duration(seconds: 1));
          expect(find.byType(ReaderScreen), findsNothing);
          for (
            var i = 0;
            i < 15 && find.byType(ReaderScreen).evaluate().isEmpty;
            i++
          ) {
            await tester.drag(
              find.byType(CustomScrollView),
              const Offset(0, -160),
            );
            await tester.pumpAndSettle();
            await settlePageImages(tester);
          }
          expect(find.byType(ReaderScreen), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          router.dispose();
          state.dispose();
        },
      );
    }
  }
  testWidgets('Reader persists page-relative scroll on exit', (tester) async {
    final state = await mount(
      tester,
      const ReaderScreen(mangaId: 'test', chapterId: 'free'),
    );
    final width = tester.getSize(find.byType(ListView)).width;
    final firstPageHeight =
        width / fixture.chapters.first.pages.first.aspectRatio;
    await tester.drag(
      find.byType(ListView),
      Offset(0, -(readerChapterCoverHeight(width) + firstPageHeight + 100)),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 400));
    expect(state.history['free'], isNotNull);
    expect(state.history['free']!.pageIndex, greaterThanOrEqualTo(1));
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'Reader speed persists; explicit start and manual drag stop scrolling',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final state = await mount(
        tester,
        const ReaderScreen(mangaId: 'test', chapterId: 'free'),
      );
      await tester.tap(find.byTooltip('Нэмэлт тохиргоо'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Автомат гүйлгэх хурд'));
      await tester.pumpAndSettle();
      final popup = find.byKey(const ValueKey('reader-scroll-speed-popup'));
      expect(popup, findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      expect(tester.getSize(popup).width, lessThanOrEqualTo(280));
      final menuRect = tester.getRect(find.byTooltip('Нэмэлт тохиргоо'));
      expect(tester.getTopLeft(popup).dy, closeTo(menuRect.bottom + 2, 1));
      await tester.tapAt(const Offset(10, 300));
      await tester.pumpAndSettle();
      expect(popup, findsNothing);
      expect(find.byTooltip('Автомат гүйлгэх'), findsOneWidget);
      await tester.tap(find.byTooltip('Нэмэлт тохиргоо'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Автомат гүйлгэх хурд'));
      await tester.pumpAndSettle();
      tester.widget<Slider>(find.byType(Slider)).onChanged!(240);
      await tester.pump();
      expect(state.feature('reader.autoScroll.v1')['speed'], 240);
      expect(find.byKey(const ValueKey('reader-scroll-start')), findsNothing);
      await tester.tapAt(const Offset(10, 300));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Автомат гүйлгэх'), findsOneWidget);
      await tester.tap(find.byTooltip('Автомат гүйлгэх'));
      // Never settle a running ticker; advance frames explicitly.
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byTooltip('Автомат гүйлгэхийг зогсоох'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -100));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byTooltip('Автомат гүйлгэх'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  for (final size in [
    const Size(360, 800),
    const Size(390, 844),
    const Size(768, 1024),
    const Size(1024, 768),
  ]) {
    testWidgets('Reader owns one composer at ${size.width}, 200% text', (
      tester,
    ) async {
      final state = await mount(
        tester,
        const ReaderScreen(mangaId: 'test', chapterId: 'free'),
        size: size,
        scale: 2,
      );
      state.preference('continuousReader', false);
      await tester.pumpAndSettle();
      final viewer = tester.widget<InteractiveViewer>(
        find.byType(InteractiveViewer),
      );
      expect(viewer.scaleEnabled, isTrue);
      expect(viewer.panEnabled, isFalse);
      expect(find.byTooltip('Бүлгийн сэтгэгдэл'), findsNothing);
      final controls = [
        'Өмнөх бүлэг',
        'Дуртай',
        'Автомат гүйлгэх',
        'Дараагийн бүлэг',
      ];
      final centers = <double>[];
      for (final label in controls) {
        final control = find.byTooltip(label);
        expect(control, findsOneWidget);
        expect(tester.getSize(control), const Size(44, 44));
        centers.add(tester.getCenter(control).dx);
      }
      for (var i = 1; i < centers.length; i++) {
        expect(centers[i], greaterThan(centers[i - 1]));
      }
      final entry = find.widgetWithText(OutlinedButton, 'Сэтгэгдэл бичих…');
      for (var i = 0; i < 30 && entry.hitTestable().evaluate().isEmpty; i++) {
        await tester.drag(find.byType(ListView), const Offset(0, -300));
        await tester.pumpAndSettle();
      }
      expect(entry.hitTestable(), findsOneWidget);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(find.byType(ThreadCommentComposer), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      expect(find.byTooltip('Бүлгийн сэтгэгдэл').hitTestable(), findsNothing);
      expect(entry.hitTestable(), findsNothing);
      expect(find.byTooltip('Автомат гүйлгэх').hitTestable(), findsNothing);
      await tester.enterText(find.byType(TextField), 'Chapter draft');
      await tester.tap(find.byTooltip('Хаах'));
      await tester.pumpAndSettle();
      expect(CommentSession.drafts['chapter:free'], 'Chapter draft');
      expect(find.byType(ThreadCommentComposer), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
  testWidgets('comment error preserves draft across reopening', (tester) async {
    await mount(
      tester,
      const Scaffold(
        body: SingleChildScrollView(
          child: CommentSheet(target: 'test-fail', failSending: true),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'test draft');
    await tester.tap(find.text('Session-д нэмэх'));
    await tester.pumpAndSettle();
    expect(find.text('Дахин оролдох'), findsOneWidget);
    expect(find.text('test draft'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    expect(CommentSession.drafts['test-fail'], 'test draft');
  });
  testWidgets('Detail reply uses one dock, with real count and reply draft', (
    tester,
  ) async {
    CommentSession.replies.clear();
    final data = MangaDetailData(
      id: 'test',
      title: fixture.title,
      chapters: fixture.chapters,
      comments: [
        MangaCommentSummary(
          author: 'Номин',
          text: 'Parent comment',
          createdAt: DateTime(2026, 9, 18),
          replies: 99,
          replyItems: demoCommentReplies('nomin', 'Номин'),
        ),
      ],
    );
    await mount(tester, const MangaDetailScreen(id: 'test'), data: data);
    await tester.ensureVisible(find.text('Сэтгэгдэл').first);
    await tester.tap(find.text('Сэтгэгдэл').first);
    await tester.pumpAndSettle();
    expect(find.byType(ThreadCommentComposer), findsOneWidget);
    final parent = find.byType(CommentFeedCard).first;
    expect(
      find.descendant(of: parent, matching: find.text('2')),
      findsOneWidget,
    );
    expect(find.text('99'), findsNothing);
    await tester.ensureVisible(find.byTooltip('Сэтгэгдлийн үйлдэл').first);
    await tester.tap(find.byTooltip('Сэтгэгдлийн үйлдэл').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Хариулах'));
    await tester.pumpAndSettle();
    expect(find.text('Номин-д хариулах'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Own reply');
    await tester.pump();
    await tester.tap(find.byTooltip('Илгээх'));
    await tester.pumpAndSettle();
    expect(find.text('Own reply'), findsOneWidget);
    expect(
      find.descendant(of: parent, matching: find.text('3')),
      findsOneWidget,
    );
    expect(find.byType(ThreadCommentComposer), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  for (final size in [
    const Size(360, 800),
    const Size(390, 844),
    const Size(430, 932),
    const Size(768, 1024),
    const Size(1024, 768),
  ]) {
    testWidgets('Detail layout ${size.width} at 200% text', (tester) async {
      await mount(
        tester,
        const MangaDetailScreen(id: 'test'),
        size: size,
        scale: 2,
      );
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('five tab destinations render', (tester) async {
    final store = LocalState(MemoryStorage());
    final chatRepository = MockChatRepository();
    final chatController = ChatController(chatRepository, autoReply: false);
    addTearDown(chatController.dispose);
    await store.restore();
    final router = createRouter(session: AuthSession(store));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStateProvider.overrideWithValue(store),
          chatRepositoryProvider.overrideWithValue(chatRepository),
          chatControllerProvider.overrideWithValue(chatController),
        ],
        child: MaterialApp.router(theme: AppTheme.dark, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    final weeklyTopClose = find.byKey(const ValueKey('weekly-top-close'));

    if (weeklyTopClose.evaluate().isNotEmpty) {
      await tester.tap(weeklyTopClose);
      await tester.pumpAndSettle();
    }

    expect(find.byTooltip('Нүүр'), findsOneWidget);
    expect(find.byTooltip('Rank'), findsOneWidget);
    expect(find.byTooltip('Календарь'), findsOneWidget);
    expect(find.byTooltip('Нэмэх'), findsNothing);
    expect(find.byTooltip('Reel'), findsOneWidget);
    expect(find.byTooltip('Чат'), findsOneWidget);

    await tester.tap(find.byTooltip('Reel'));
    await tester.pumpAndSettle();
    expect(find.text('Мөчөөс түүх рүү'), findsOneWidget);

    await tester.tap(find.byTooltip('Чат'));
    await tester.pumpAndSettle();
    expect(find.text('moonlit-heir'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    router.dispose();
  });
}
