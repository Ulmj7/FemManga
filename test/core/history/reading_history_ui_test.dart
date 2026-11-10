import 'package:dollsmanga_mobile_app/core/app_theme.dart';
import 'package:dollsmanga_mobile_app/core/catalog.dart';
import 'package:dollsmanga_mobile_app/core/history/reading_history_api.dart';
import 'package:dollsmanga_mobile_app/core/history/reading_history_sync.dart';
import 'package:dollsmanga_mobile_app/core/local_state.dart';
import 'package:dollsmanga_mobile_app/features/chat/data/mock_chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/chat/domain/chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/manga_detail/manga_detail_screen.dart';
import 'package:dollsmanga_mobile_app/features/manga_detail/widgets/inline_chapter_reader.dart';
import 'package:dollsmanga_mobile_app/features/reader/reader_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/community_harness.dart';

class _Memory implements LocalStorage {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String v) async => value = v;
}

String uuid(int n) =>
    '00000000-0000-4000-8000-${n.toString().padLeft(12, '0')}';

const _series = ApiHarness.seriesA;

ChapterSummary _chapter(int n) => ChapterSummary(
  id: uuid(n),
  number: n,
  access: ChapterAccess.free,
  pages: const [
    ChapterPage('a', MediaRef('missing-test-only.png'), aspectRatio: .5),
    ChapterPage('b', MediaRef('missing-test-only-2.png'), aspectRatio: .5),
  ],
);

final _manga = MangaDetailData(
  id: _series,
  title: 'Серверийн манга',
  chapters: [_chapter(1), _chapter(2), _chapter(3)],
);

ReadingCheckpoint _local(int chapter, double progress) => ReadingCheckpoint(
  mangaId: _series,
  chapterId: uuid(chapter),
  pageId: 'a',
  pageIndex: 0,
  relativeOffset: 0,
  updatedAt: DateTime.utc(2026, 10, 24),
  progress: progress,
);

void main() {
  late ApiHarness h;
  late LocalState store;
  late ReadingHistorySync history;

  Future<void> mount(
    WidgetTester tester,
    Widget screen, {
    void Function(ApiHarness h)? routes,
    void Function(LocalState store)? prepare,
    bool pull = false,
  }) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    h = ApiHarness();
    await drive(tester, h.start());
    routes?.call(h);
    store = LocalState(_Memory());
    await drive(tester, store.restore());
    prepare?.call(store);
    history = ReadingHistorySync(
      api: ReadingHistoryApi(
        authenticated: h.writer,
        optional: h.reader,
        currentUserId: () => h.accountId,
      ),
      local: store,
    )..bindUser(h.accountId);
    if (pull) await drive(tester, history.pull());
    addTearDown(() {
      history.dispose();
      store.dispose();
      h.dispose();
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStateProvider.overrideWithValue(store),
          catalogProvider.overrideWithValue(LocalCatalog(manga: [_manga])),
          chatRepositoryProvider.overrideWithValue(MockChatRepository()),
          readingHistoryProvider.overrideWithValue(history),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(390, 844),
              disableAnimations: true,
            ),
            child: screen,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  String? shownChapter(WidgetTester tester) => tester
      .widgetList<InlineChapterReader>(find.byType(InlineChapterReader))
      .firstOrNull
      ?.chapter
      .id;

  group('Detail resumes from the account', () {
    testWidgets('a chapter finished elsewhere moves on to the next one', (
      tester,
    ) async {
      await mount(
        tester,
        const MangaDetailScreen(id: _series),
        pull: true,
        routes: (h) => h.on(
          'GET',
          'user/history',
          (_) => jsonReply([
            {
              'episodeId': uuid(1),
              'seriesId': _series,
              'progress': 100,
              'readAt': '2026-10-20T00:00:00Z',
            },
          ]),
        ),
      );

      expect(shownChapter(tester), uuid(2));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a chapter left part-way opens again at that chapter', (
      tester,
    ) async {
      await mount(
        tester,
        const MangaDetailScreen(id: _series),
        pull: true,
        routes: (h) => h.on(
          'GET',
          'user/history',
          (_) => jsonReply([
            {
              'episodeId': uuid(2),
              'seriesId': _series,
              'progress': 40,
              'readAt': '2026-10-20T00:00:00Z',
            },
          ]),
        ),
      );

      expect(shownChapter(tester), uuid(2));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('this device\'s own position wins over the account\'s', (
      tester,
    ) async {
      await mount(
        tester,
        const MangaDetailScreen(id: _series),
        pull: true,
        routes: (h) => h.on(
          'GET',
          'user/history',
          (_) => jsonReply([
            {'episodeId': uuid(3), 'seriesId': _series, 'progress': 100},
          ]),
        ),
        prepare: (store) => store.history[uuid(1)] = _local(1, .3),
      );

      expect(shownChapter(tester), uuid(1));
      await tester.pumpWidget(const SizedBox());
      // The device's existing history is queued for adoption; stop its timer.
      history.dispose();
    });

    testWidgets('a chapter the series no longer lists is ignored quietly', (
      tester,
    ) async {
      await mount(
        tester,
        const MangaDetailScreen(id: _series),
        pull: true,
        routes: (h) => h.on(
          'GET',
          'user/history',
          (_) => jsonReply([
            {'episodeId': uuid(9), 'seriesId': _series, 'progress': 60},
          ]),
        ),
      );

      expect(find.textContaining('Хадгалсан бүлэг олдсонгүй'), findsNothing);
      expect(shownChapter(tester), uuid(1));
      await tester.pumpWidget(const SizedBox());
    });
  });

  testWidgets('the Reader sends its position when it closes, without waiting', (
    tester,
  ) async {
    await mount(
      tester,
      ReaderScreen(mangaId: _series, chapterId: uuid(1)),
      routes: (h) => h.on(
        'POST',
        'user/history',
        (_) => jsonReply({'message': 'History updated'}),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      store.history[uuid(1)],
      isNotNull,
      reason: 'the Reader saved a position',
    );
    expect(
      h.calls('POST', 'user/history'),
      isEmpty,
      reason: 'still inside the settle delay',
    );

    await tester.pumpWidget(const SizedBox());
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }

    final sent = h.calls('POST', 'user/history').single.data as Map;
    expect(sent['episodeId'], uuid(1));
    expect(sent['progress'], isA<int>());
    expect(sent['progress'], lessThan(100), reason: 'opening is not finishing');
  });
}
