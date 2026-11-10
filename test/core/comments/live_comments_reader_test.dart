import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/core/app_theme.dart';
import 'package:dollsmanga_mobile_app/core/catalog.dart';
import 'package:dollsmanga_mobile_app/core/comments/comment_models.dart';
import 'package:dollsmanga_mobile_app/core/comments/comment_sheet.dart';
import 'package:dollsmanga_mobile_app/core/comments/comments_api.dart';
import 'package:dollsmanga_mobile_app/core/comments/comments_service.dart';
import 'package:dollsmanga_mobile_app/core/comments/live_comments.dart';
import 'package:dollsmanga_mobile_app/core/local_state.dart';
import 'package:dollsmanga_mobile_app/core/reader/reader_canvas.dart';
import 'package:dollsmanga_mobile_app/features/chat/data/mock_chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/chat/domain/chat_repository.dart';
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

const _manga = MangaDetailData(
  id: 'test',
  title: 'Test manga',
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
  ],
);

Map<String, dynamic> _comment(
  String id, {
  required String type,
  required String targetId,
  String text = '',
  bool deleted = false,
  String? avatar,
}) => commentJson(
  id: id,
  content: text.isEmpty ? 'Тэмдэглэл $id' : text,
  targetType: type,
  targetId: targetId,
  isDeleted: deleted,
  avatar: avatar,
  createdAt: DateTime.now().toUtc().toIso8601String(),
);

ResponseBody _page(List<Map<String, dynamic>> items) =>
    successReply({'comments': items, 'nextCursor': null});

void main() {
  late ApiHarness h;
  late CommentsService service;

  Future<LocalState> mount(
    WidgetTester tester,
    void Function(ApiHarness h) routes, {
    bool continuous = false,
  }) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    h = ApiHarness();
    await drive(tester, h.start());
    routes(h);
    service = CommentsService(
      api: CommentsApi(
        reader: h.reader,
        writer: h.writer,
        currentUserId: () => h.accountId,
      ),
      currentUserId: () => h.accountId,
    );
    addTearDown(() {
      service.dispose();
      h.dispose();
    });
    final store = LocalState(_Memory());
    await store.restore();
    store.preference('continuousReader', continuous);
    CommentSession.drafts.clear();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStateProvider.overrideWithValue(store),
          catalogProvider.overrideWithValue(
            const LocalCatalog(manga: [_manga]),
          ),
          chatRepositoryProvider.overrideWithValue(MockChatRepository()),
          commentsServiceProvider.overrideWithValue(service),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const MediaQuery(
            data: MediaQueryData(size: Size(390, 844), disableAnimations: true),
            child: ReaderScreen(mangaId: 'test', chapterId: 'free'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return store;
  }

  Future<void> scrollToEntry(WidgetTester tester) async {
    final entry = find.widgetWithText(OutlinedButton, 'Сэтгэгдэл бичих…');
    for (var i = 0; i < 30 && entry.hitTestable().evaluate().isEmpty; i++) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -300));
      await tester.pumpAndSettle();
    }
    expect(entry.hitTestable(), findsOneWidget);
  }

  group('chapter end', () {
    testWidgets('shows the chapter\'s server comments instead of demo ones', (
      tester,
    ) async {
      await mount(
        tester,
        (h) => h.on('GET', 'comments', (r) {
          return r.queryParameters['targetType'] == 'EPISODE'
              ? _page([
                  _comment(
                    'c1',
                    type: 'EPISODE',
                    targetId: 'free',
                    text: 'Бүлгийн сэтгэгдэл',
                  ),
                ])
              : _page([]);
        }),
      );
      await scrollToEntry(tester);

      expect(find.text('Бүлгийн сэтгэгдэл'), findsOneWidget);
      expect(find.text('Саруул'), findsNothing);
      expect(find.byType(CommentFeedCard), findsNothing);
      final query = h.calls('GET', 'comments').first.queryParameters;
      expect(query['targetType'], 'EPISODE');
      expect(query['targetId'], 'free');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('an empty chapter shows the real empty state', (tester) async {
      await mount(tester, (h) => h.on('GET', 'comments', (_) => _page([])));
      await scrollToEntry(tester);

      expect(find.text('Одоогоор сэтгэгдэл байхгүй'), findsOneWidget);
      expect(find.text('Саруул'), findsNothing);
      expect(find.text('Номин'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('writing posts to the chapter, not the series', (tester) async {
      await mount(tester, (h) {
        h.on('GET', 'comments', (_) => _page([]));
        h.on(
          'POST',
          'comments',
          (_) => successReply(
            _comment(
              'new',
              type: 'EPISODE',
              targetId: 'free',
              text: 'Миний санал',
            ),
            status: 201,
          ),
        );
      });
      await scrollToEntry(tester);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Сэтгэгдэл бичих…'));
      await tester.pumpAndSettle();
      expect(find.byType(LiveCommentComposer), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Миний санал');
      await tester.pump();
      await tester.tap(find.byTooltip('Илгээх'));
      await tester.pumpAndSettle();

      expect(h.calls('POST', 'comments').single.data, {
        'content': 'Миний санал',
        'targetType': 'EPISODE',
        'targetId': 'free',
      });
      expect(find.text('Миний санал'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('cover notes', () {
    testWidgets('an empty chapter falls back to the series comments', (
      tester,
    ) async {
      await mount(
        tester,
        (h) => h.on('GET', 'comments', (r) {
          return r.queryParameters['targetType'] == 'SERIES'
              ? _page([_comment('s1', type: 'SERIES', targetId: 'test')])
              : _page([]);
        }),
        continuous: true,
      );

      final targets = h
          .calls('GET', 'comments')
          .map(
            (r) =>
                '${r.queryParameters['targetType']}:${r.queryParameters['targetId']}',
          )
          .toList();
      expect(targets, containsAllInOrder(['EPISODE:free', 'SERIES:test']));
      expect(
        readerLiveCoverComments(
          service,
          _manga.chapters.single,
          'test',
        ).map((e) => e.text),
        ['Тэмдэглэл s1'],
      );
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a chapter that has comments never asks for the series', (
      tester,
    ) async {
      await mount(
        tester,
        (h) => h.on(
          'GET',
          'comments',
          (_) => _page([_comment('e1', type: 'EPISODE', targetId: 'free')]),
        ),
        continuous: true,
      );

      expect(
        h.calls('GET', 'comments').map((r) => r.queryParameters['targetType']),
        everyElement('EPISODE'),
      );
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('readerLiveCoverComments', () {
    CommentsService build() {
      final harness = ApiHarness();
      addTearDown(harness.dispose);
      final s = CommentsService(
        api: CommentsApi(reader: harness.reader, writer: harness.writer),
      );
      addTearDown(s.dispose);
      return s;
    }

    ApiComment comment(
      String id, {
      String text = 'Текст',
      bool deleted = false,
    }) => ApiComment.fromJson(
      _comment(
        id,
        type: 'EPISODE',
        targetId: 'c',
        text: text,
        deleted: deleted,
        avatar: 'https://img.example.test/a.png',
      ),
    );

    const chapter = ChapterSummary(id: 'c', number: 1);

    test('invents nothing while threads are unloaded', () {
      expect(readerLiveCoverComments(build(), chapter, 'm'), isEmpty);
    });

    test('maps author, avatar and id, and skips deleted or blank comments', () {
      final s = build();
      s.thread(const CommentTarget.episode('c')).comments.addAll([
        comment('a'),
        comment('b', deleted: true),
        ApiComment.fromJson(
          _comment('blank', type: 'EPISODE', targetId: 'c')
            ..['content'] = '   ',
        ),
      ]);

      final notes = readerLiveCoverComments(s, chapter, 'm');

      expect(notes.map((e) => e.id), ['a']);
      expect(notes.single.author, 'Тест');
      expect(notes.single.avatarPath, 'https://img.example.test/a.png');
    });

    test('uses the series only when the chapter has nothing to show', () {
      final s = build();
      s.thread(const CommentTarget.series('m')).comments.add(comment('s'));
      expect(readerLiveCoverComments(s, chapter, 'm').map((e) => e.id), ['s']);

      s.thread(const CommentTarget.episode('c')).comments.add(comment('e'));
      expect(readerLiveCoverComments(s, chapter, 'm').map((e) => e.id), ['e']);
    });
  });
}
