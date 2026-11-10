import 'package:dollsmanga_mobile_app/core/catalog.dart';
import 'package:dollsmanga_mobile_app/core/comments/comment_sheet.dart';
import 'package:dollsmanga_mobile_app/core/reader/reader_auto_scroll.dart';
import 'package:dollsmanga_mobile_app/core/reader/reader_canvas.dart';
import 'package:dollsmanga_mobile_app/core/reader/reader_cover_comments.dart'
    show readerCoverCommentAccent, readerCoverCommentFill;
import 'package:dollsmanga_mobile_app/core/reader/reader_scroll_controller.dart';
import 'package:dollsmanga_mobile_app/core/reader/reader_scroll_speed_sheet.dart';
import 'package:dollsmanga_mobile_app/core/reader/reader_options_menu.dart';
import 'package:dollsmanga_mobile_app/core/theme/manga_detail_theme.dart';
import 'package:dollsmanga_mobile_app/core/widgets/app_svg_icon.dart';
import 'package:dollsmanga_mobile_app/core/widgets/user_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const style = CommentSheetStyle(
  background: Colors.black,
  surface: Color(0xFF0F172A),
  accent: Colors.white,
  foreground: Colors.white,
);

void main() {
  const coverPalette = MangaDetailPalette(
    background: Color(0xFF020617),
    surface: Color(0xFF0F172A),
    accent: Colors.white,
    foreground: Colors.white,
  );
  const coverComments = [
    ReaderCoverComment('First cover comment', author: 'Номин'),
    ReaderCoverComment('Second cover comment'),
    ReaderCoverComment('Hidden plot', spoiler: true),
  ];
  test('bubble accent is stable across cycles and uses the soft palette', () {
    final colors = <Color>{};
    for (var i = 0; i < 30; i++) {
      final comment = ReaderCoverComment('Comment $i', author: 'Номин');
      final color = readerCoverCommentAccent(comment);
      expect(color, readerCoverCommentAccent(comment));
      colors.add(color);
    }
    expect(colors, hasLength(6));
  });
  test(
    'six translucent highlight colours keep their identity through edits',
    () {
      final colours = <Color>{};
      for (var i = 0; i < 100; i++) {
        final comment = ReaderCoverComment('Short $i', id: 'id-$i');
        final fill = readerCoverCommentFill(comment);
        expect(fill.a, inInclusiveRange(.7, .9));
        expect(
          readerCoverCommentFill(ReaderCoverComment('Edited', id: 'id-$i')),
          fill,
        );
        colours.add(fill);
      }
      expect(colours, hasLength(6));
    },
  );
  test(
    'speed range clamps and rounds saved values without starting scrolling',
    () {
      expect(ReaderAutoScroll.normalizeSpeed(240), 240);
      expect(ReaderAutoScroll.normalizeSpeed(400), 240);
      expect(ReaderAutoScroll.normalizeSpeed(1), 10);
      expect(ReaderAutoScroll.normalizeSpeed(72), 70);
      expect(ReaderAutoScroll.normalizeSpeed(double.nan), 40);
    },
  );
  Future<ScrollController> mountCover(
    WidgetTester tester, {
    double width = 390,
    double scale = 1,
    bool reduced = false,
    List<ReaderCoverComment> comments = coverComments,
  }) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final scroll = ScrollController();
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(width, 844),
            textScaler: TextScaler.linear(scale),
            disableAnimations: reduced,
          ),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: width.clamp(0, 480),
                child: SingleChildScrollView(
                  controller: scroll,
                  child: Column(
                    children: [
                      ReaderChapterCoverPanel(
                        chapter: const ChapterSummary(id: 'cover', number: 1),
                        mangaTitle: 'Cover',
                        palette: coverPalette,
                        comments: comments,
                        scrollController: scroll,
                      ),
                      const SizedBox(height: 1400),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return scroll;
  }

  setUp(() {
    CommentSession.threads.clear();
    CommentSession.drafts.clear();
    CommentSession.replies.clear();
    CommentSession.replyDrafts.clear();
    CommentSession.editDrafts.clear();
    CommentSession.heartedComments.clear();
  });

  test('chapter cover uses publisher thumbnail then its own manga artwork', () {
    const manga = MangaDetailData(
      id: 'm',
      title: 'M',
      cover: MediaRef('own-cover'),
      heroBackground: MediaRef('hero'),
    );
    expect(
      chapterCoverFor(
        manga,
        const ChapterSummary(id: 'c', number: 1),
      )!.location,
      'own-cover',
    );
    expect(
      chapterCoverFor(
        manga,
        const ChapterSummary(
          id: 'c',
          number: 1,
          thumbnail: MediaRef('first-upload'),
        ),
      )!.location,
      'first-upload',
    );
    expect(
      chapterCoverFor(
        const MangaDetailData(
          id: 'm',
          title: 'M',
          heroBackground: MediaRef('hero'),
        ),
        const ChapterSummary(id: 'c', number: 1),
      )!.location,
      'hero',
    );
    expect(
      chapterCoverFor(
        const MangaDetailData(id: 'm', title: 'M'),
        const ChapterSummary(id: 'c', number: 1),
      ),
      isNull,
    );
  });

  test('stable local identity keeps replies, likes and bubble colour through edits and deletion', () {
    const first = LocalComment('First', false, id: 'first', authorId: 'me');
    const middle = LocalComment(
      'Middle',
      true,
      id: 'middle',
      authorId: 'me',
      author: 'Номин',
      avatarPath: 'avatar',
    );
    const last = LocalComment('Last', false, authorId: 'other');
    const target = 'chapter:c';
    CommentSession.threads[target] = [first, middle, last];
    final lastKey = CommentSession.commentKey(target, last);
    final middleKey = CommentSession.commentKey(target, middle);
    CommentSession.replies[lastKey] = [const LocalReply('Keep')];
    CommentSession.replies[middleKey] = [const LocalReply('Remove', id: 'r')];
    CommentSession.heartedComments.addAll([lastKey, middleKey]);
    CommentSession.replyDrafts[middleKey] = 'draft';
    CommentSession.editDrafts['$middleKey:edit:r'] = 'reply edit';
    CommentSession.drafts[target] = 'normal draft';
    final before = readerCoverCommentFill(
      const ReaderCoverComment('Middle', id: 'middle'),
    );
    expect(
      CommentSession.saveEdit(
        CommentEdit.comment(target, middle),
        'Edited',
        true,
      ),
      isTrue,
    );
    final edited = CommentSession.threads[target]![1];
    expect(edited.authorId, 'me');
    expect(edited.author, 'Номин');
    expect(edited.avatarPath, 'avatar');
    expect(edited.spoiler, isTrue);
    expect(CommentSession.commentKey(target, edited), middleKey);
    expect(
      readerCoverCommentFill(ReaderCoverComment(edited.text, id: edited.id)),
      before,
    );
    CommentSession.delete(CommentEdit.comment(target, edited));
    expect(
      CommentSession.commentKey(target, CommentSession.threads[target]!.last),
      lastKey,
    );
    expect(CommentSession.replies[lastKey]!.single.text, 'Keep');
    expect(CommentSession.heartedComments, contains(lastKey));
    expect(CommentSession.replies, isNot(contains(middleKey)));
    expect(CommentSession.heartedComments, isNot(contains(middleKey)));
    expect(CommentSession.replyDrafts, isNot(contains(middleKey)));
    expect(CommentSession.editDrafts, isEmpty);
    expect(CommentSession.drafts[target], 'normal draft');
    expect(CommentSession.owns(null, 'me'), isFalse);
    expect(CommentSession.owns('other', 'me'), isFalse);
  });

  testWidgets(
    'short bubble hugs its text and its translucent fill stays stable after an edit',
    (tester) async {
      const comment = LocalComment(
        'Hi',
        false,
        id: 'short',
        authorId: 'me',
        author: 'Me',
      );
      CommentSession.threads['chapter:c'] = [comment];
      const manga = MangaDetailData(id: 'm', title: 'M');
      const chapter = ChapterSummary(id: 'c', number: 1);
      var scroll = await mountCover(
        tester,
        reduced: true,
        comments: readerCoverCommentsFor(manga, chapter),
      );
      final bubble = find.byKey(const ValueKey('cover-bubble--1'));
      expect(tester.getSize(bubble).width, lessThan(130));
      final fill = readerCoverCommentFill(
        ReaderCoverComment('Hi', id: 'short'),
      );
      expect(
        CommentSession.saveEdit(
          CommentEdit.comment('chapter:c', comment),
          'Longer message',
          false,
        ),
        isTrue,
      );
      await tester.pumpWidget(const SizedBox());
      scroll.dispose();
      scroll = await mountCover(
        tester,
        reduced: true,
        comments: readerCoverCommentsFor(manga, chapter),
      );
      expect(find.text('Hi'), findsNothing);
      expect(find.text('Longer message'), findsOneWidget);
      expect(
        readerCoverCommentFill(readerCoverCommentsFor(manga, chapter).single),
        fill,
      );
      await tester.pumpWidget(const SizedBox());
      scroll.dispose();
    },
  );

  testWidgets(
    'visible bubble keeps its identity through rebuilds, edits and deletion',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      const note = LocalComment(
        'Hi',
        false,
        id: 'live',
        authorId: 'me',
        author: 'Me',
      );
      const chapter = ChapterSummary(id: 'live', number: 1);
      const manga = MangaDetailData(id: 'm', title: 'M');
      const target = 'chapter:live';
      CommentSession.threads[target] = [note];
      final scroll = ScrollController();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 390,
                child: SingleChildScrollView(
                  controller: scroll,
                  child: Column(
                    children: [
                      ValueListenableBuilder<int>(
                        valueListenable: CommentSession.revision,
                        builder: (context, _, child) => ReaderChapterCoverPanel(
                          chapter: chapter,
                          palette: coverPalette,
                          mangaTitle: manga.title,
                          comments: readerCoverCommentsFor(manga, chapter),
                          scrollController: scroll,
                        ),
                      ),
                      const SizedBox(height: 1400),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 200));
      final bubble = find.byKey(const ValueKey('cover-bubble-0'));
      final beforeWidth = tester.getSize(bubble).width;
      CommentSession.changed(); // Unchanged data rebuilt into new metadata objects.
      await tester.pump();
      expect(tester.getSize(bubble).width, beforeWidth);
      CommentSession.saveEdit(
        CommentEdit.comment(target, note),
        'A longer edited message',
        false,
      );
      await tester.pump();
      expect(find.text('Hi'), findsNothing);
      expect(find.text('A longer edited message'), findsOneWidget);
      expect(tester.getSize(bubble).width, greaterThan(beforeWidth));
      await tester.pump(const Duration(milliseconds: 1000));
      expect(tester.widget<AnimatedOpacity>(bubble).opacity, 1);
      CommentSession.delete(
        CommentEdit.comment(target, CommentSession.threads[target]!.single),
      );
      await tester.pump();
      expect(find.text('A longer edited message'), findsNothing);
      expect(bubble, findsNothing);
      await tester.pumpWidget(const SizedBox());
      scroll.dispose();
    },
  );
  test('cover source recognises both labels and falls back without fabricating text', () {
    const chapter = ChapterSummary(id: 'c', number: 4);
    final manga = MangaDetailData(
      id: 'm',
      title: 'Manga',
      comments: [
        MangaCommentSummary(
          author: 'Номин',
          text: 'Specific one',
          createdAt: DateTime(2026),
          chapterLabel: '4-р бүлэг',
        ),
        MangaCommentSummary(
          author: 'Ану',
          text: 'Specific two',
          createdAt: DateTime(2026),
          chapterLabel: 'Бүлэг 4',
        ),
        MangaCommentSummary(
          author: 'Other',
          text: 'Other chapter',
          createdAt: DateTime(2026),
          chapterLabel: '5-р бүлэг',
        ),
      ],
    );
    expect(readerCoverCommentsFor(manga, chapter).map((item) => item.text), [
      'Specific one',
      'Specific two',
    ]);
    expect(
      readerCoverCommentsFor(
        manga,
        const ChapterSummary(id: 'empty', number: 8),
      ).length,
      3,
    );
    CommentSession.threads['chapter:c'] = [
      const LocalComment('Spoiler', true, author: 'Actual user'),
    ];
    expect(readerCoverCommentsFor(manga, chapter).last.spoiler, isTrue);
    expect(readerCoverCommentsFor(manga, chapter).last.author, 'Actual user');
    expect(
      readerCoverCommentsFor(
        const MangaDetailData(id: 'empty', title: 'Empty'),
        chapter,
      ).map((item) => item.text),
      ['Spoiler'],
    );
    CommentSession.threads.clear();
    expect(
      readerCoverCommentsFor(
        const MangaDetailData(id: 'empty', title: 'Empty'),
        chapter,
      ),
      isEmpty,
    );
  });
  for (final width in [360.0, 390.0, 768.0, 1024.0]) {
    testWidgets(
      'comment menu stays in its name header without sharing disclosure taps at $width, 200% text',
      (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 844),
                textScaler: TextScaler.linear(2),
              ),
              child: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: width.clamp(0, 480),
                    child: SingleChildScrollView(
                      child: CommentFeedCard(
                        author: 'Номин · Маш урт хэрэглэгчийн нэр',
                        chapterLabel: 'Бүлэг 12',
                        dateLabel: '2026.10.14',
                        text: 'Parent',
                        style: style,
                        interactive: true,
                        interactionKey: 'aligned',
                        replyItems: demoCommentReplies('aligned', 'Номин'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final menu = find.byTooltip('Сэтгэгдлийн үйлдэл');
        final arrow = find.byIcon(Icons.keyboard_arrow_down_rounded);
        final header = find.byKey(const ValueKey('comment-header'));
        final before = tester.getRect(menu);
        final headerOffset = before.topLeft - tester.getTopLeft(header);
        expect(
          tester.getCenter(menu).dy,
          closeTo(tester.getCenter(header).dy, .1),
        );
        expect(before.right, closeTo(tester.getRect(header).right, .1));
        expect(before.bottom, lessThan(tester.getCenter(arrow).dy));
        expect(tester.getSize(menu).width, greaterThanOrEqualTo(44));
        expect(tester.getSize(menu).height, greaterThanOrEqualTo(44));
        await tester.tap(menu);
        await tester.pumpAndSettle();
        expect(find.text('Хариултуудыг харах · 2'), findsOneWidget);
        Navigator.of(tester.element(menu)).pop();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Хариултуудыг харах · 2'));
        await tester.pumpAndSettle();
        expect(find.byType(PopupMenuItem<String>), findsNothing);
        expect(
          tester.getTopLeft(menu) - tester.getTopLeft(header),
          headerOffset,
        );
        await tester.tap(find.text('Хариултуудыг хураах · 2'));
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(menu) - tester.getTopLeft(header),
          headerOffset,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets(
    'cover bubbles wait 300ms before popping and expire after their stay',
    (tester) async {
      final scroll = await mountCover(tester);
      await tester.pump(const Duration(microseconds: 1));
      final first = find.byKey(const ValueKey('cover-bubble-0'));
      TweenAnimationBuilder<double> motion() =>
          tester.widget<TweenAnimationBuilder<double>>(
            find
                .descendant(
                  of: first,
                  matching: find.byType(TweenAnimationBuilder<double>),
                )
                .first,
          );
      expect(motion().tween.end, 0);
      await tester.pump(const Duration(milliseconds: 299));
      expect(motion().tween.end, 0);
      await tester.pump(const Duration(milliseconds: 1));
      expect(motion().tween.end, 1);
      expect(motion().duration, const Duration(milliseconds: 300));
      for (var i = 0; i < 38; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(first, findsNothing);
      await tester.pumpWidget(const SizedBox());
      scroll.dispose();
    },
  );
  testWidgets(
    'cover bubbles pop in place and never duplicate a comment identity',
    (tester) async {
      final scroll = await mountCover(
        tester,
        comments: const [
          ReaderCoverComment('Only real comment', id: 'one'),
          ReaderCoverComment('Only real comment', id: 'one'),
        ],
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      final bubble = find.byKey(const ValueKey('cover-bubble-0'));
      final initial = tester.getRect(bubble);
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Only real comment'), findsOneWidget);
        expect(tester.getRect(bubble), initial);
      }
      await tester.pumpWidget(const SizedBox());
      scroll.dispose();
    },
  );
  for (final width in [360.0, 390.0, 768.0, 1024.0]) {
    testWidgets(
      'cover bubbles never exceed three distinct comments at $width',
      (tester) async {
        final scroll = await mountCover(
          tester,
          width: width,
          comments: [
            for (var i = 0; i < 6; i++)
              ReaderCoverComment('Note $i', id: 'note-$i'),
          ],
        );
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump();
        for (var i = 0; i < 3; i++) {
          await tester.pump(const Duration(milliseconds: 1200));
          await tester.pump();
        }
        final bubbles = find.byWidgetPredicate(
          (widget) =>
              widget is AnimatedOpacity &&
              widget.key is ValueKey<String> &&
              (widget.key! as ValueKey<String>).value.startsWith(
                'cover-bubble-',
              ),
        );
        expect(bubbles.evaluate().length, inInclusiveRange(1, 3));
        final rects = [
          for (final element in bubbles.evaluate())
            tester.getRect(find.byWidget(element.widget)),
        ];
        for (var i = 0; i < rects.length; i++) {
          for (var j = i + 1; j < rects.length; j++) {
            expect(rects[i].overlaps(rects[j]), isFalse);
          }
        }
        await tester.pumpWidget(const SizedBox());
        scroll.dispose();
      },
    );
  }
  for (final width in [360.0, 390.0, 768.0, 1024.0]) {
    testWidgets('cover bubbles stay inside the cover at $width, 200% text', (
      tester,
    ) async {
      final scroll = await mountCover(tester, width: width, scale: 2);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1200));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1200));
      await tester.pump();
      final cover = tester.getRect(find.byType(ReaderChapterCoverPanel));
      final bubbles = find.byWidgetPredicate(
        (widget) =>
            widget is AnimatedOpacity &&
            widget.key is ValueKey<String> &&
            (widget.key! as ValueKey<String>).value.startsWith('cover-bubble-'),
      );
      final rects = [
        for (final element in bubbles.evaluate())
          tester.getRect(find.byWidget(element.widget)),
      ];
      expect(rects.length, lessThanOrEqualTo(3));
      for (final rect in rects) {
        expect(rect.top, greaterThanOrEqualTo(cover.top + 8));
        expect(rect.bottom, lessThanOrEqualTo(cover.bottom - 16));
        expect(rect.left, greaterThanOrEqualTo(cover.left));
        expect(rect.right, lessThanOrEqualTo(cover.right));
      }
      for (var i = 1; i < rects.length; i++) {
        expect(rects[i - 1].overlaps(rects[i]), isFalse);
      }
      expect(find.text('Hidden plot'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      scroll.dispose();
    });
  }
  testWidgets(
    'cover comments stop offscreen and in background; empty stays empty',
    (tester) async {
      final scroll = await mountCover(tester);
      // Below 50% visible cancels the initial delay before it can display anything.
      scroll.jumpTo(400);
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('First cover comment'), findsNothing);
      scroll.jumpTo(0);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(find.text('First cover comment'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(find.text('First cover comment'), findsNothing);
      await tester.pump(const Duration(seconds: 8));
      expect(find.text('Second cover comment'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      scroll.dispose();
      final empty = await mountCover(tester, comments: const []);
      await tester.pump(const Duration(seconds: 8));
      expect(find.byType(UserAvatar), findsNothing);
      expect(find.byType(AnimatedOpacity), findsNothing);
      await tester.pumpWidget(const SizedBox());
      empty.dispose();
    },
  );
  testWidgets('resuming bubbles restarts their pop without a queued burst', (
    tester,
  ) async {
    final scroll = await mountCover(tester);
    await tester.pump(const Duration(milliseconds: 600));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    Finder bubbles() => find.byWidgetPredicate(
      (widget) =>
          widget is AnimatedOpacity &&
          widget.key is ValueKey<String> &&
          (widget.key! as ValueKey<String>).value.startsWith('cover-bubble-'),
    );
    expect(bubbles(), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(microseconds: 1));
    await tester.pump();
    expect(bubbles(), findsOneWidget);
    final motion = find.descendant(
      of: bubbles(),
      matching: find.byType(TweenAnimationBuilder<double>),
    );
    expect(tester.widget<TweenAnimationBuilder<double>>(motion).tween.end, 0);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.widget<TweenAnimationBuilder<double>>(motion).tween.end, 1);
    await tester.pumpWidget(const SizedBox());
    scroll.dispose();
  });
  testWidgets(
    'a modal pauses cover bubbles; reduced motion shows just one static bubble',
    (tester) async {
      final scroll = await mountCover(tester);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      final context = tester.element(find.byType(ReaderChapterCoverPanel));
      showDialog<void>(
        context: context,
        builder: (_) => const AlertDialog(content: Text('Modal')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('First cover comment'), findsNothing);
      Navigator.of(context).pop();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(ReaderCoverComments), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is AnimatedOpacity &&
              widget.key is ValueKey<String> &&
              (widget.key! as ValueKey<String>).value.startsWith(
                'cover-bubble-',
              ),
        ),
        findsWidgets,
      );
      await tester.pumpWidget(const SizedBox());
      scroll.dispose();
      final reduced = await mountCover(tester, reduced: true);
      await tester.pump();
      expect(find.text('First cover comment'), findsOneWidget);
      expect(find.text('Second cover comment'), findsNothing);
      final bubble = tester.widget<AnimatedOpacity>(
        find.byKey(const ValueKey('cover-bubble--1')),
      );
      expect(bubble.duration, Duration.zero);
      final motion = tester.widget<TweenAnimationBuilder<double>>(
        find.descendant(
          of: find.byKey(const ValueKey('cover-bubble--1')),
          matching: find.byType(TweenAnimationBuilder<double>),
        ),
      );
      expect(motion.duration, Duration.zero);
      expect(motion.tween.end, 1);
      await tester.pump(const Duration(seconds: 8));
      expect(find.text('Second cover comment'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      reduced.dispose();
    },
  );

  testWidgets(
    'handoff fling continues without resetting pixels; freeze stops it',
    (tester) async {
      final scroll = ReaderScrollController(initialScrollOffset: 100);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              controller: scroll,
              children: const [SizedBox(height: 4000)],
            ),
          ),
        ),
      );
      expect(scroll.offset, 100);
      scroll.resumeFling(500);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 32));
      expect(scroll.offset, greaterThan(100));
      expect(scroll.velocity, greaterThan(0));
      scroll.freeze();
      final frozen = scroll.offset;
      await tester.pump(const Duration(milliseconds: 300));
      expect(scroll.offset, frozen);
      expect(scroll.velocity, 0);
      await tester.pumpWidget(const SizedBox());
      scroll.dispose();
    },
  );
  testWidgets('layout anchor correction preserves an active fling', (
    tester,
  ) async {
    final scroll = ReaderScrollController(initialScrollOffset: 100);
    var contentHeight = 4000.0;
    Widget view() => MaterialApp(
      home: Scaffold(
        body: ListView(
          controller: scroll,
          children: [SizedBox(height: contentHeight)],
        ),
      ),
    );
    await tester.pumpWidget(view());
    scroll.resumeFling(500);
    await tester.pump();
    final previous = scroll.offset;
    scroll.preserveLayoutAnchor(24);
    contentHeight += 24;
    await tester.pumpWidget(view());
    expect(scroll.offset, closeTo(previous + 24, .1));
    expect(scroll.velocity, greaterThan(0));
    scroll.freeze();
    await tester.pumpWidget(const SizedBox());
    scroll.dispose();
  });
  testWidgets(
    'local cover comments retain their real author and avatar metadata',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ThreadCommentComposer(
              target: 'cover-metadata',
              style: style,
              onSent: () {},
              author: 'Номин',
              avatarPath: 'assets/images/comments/nomin.jpg',
            ),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), 'A real session comment');
      await tester.pump();
      await tester.tap(find.byTooltip('Илгээх'));
      await tester.pump();
      final comment = CommentSession.threads['cover-metadata']!.single;
      expect(comment.author, 'Номин');
      expect(comment.avatarPath, 'assets/images/comments/nomin.jpg');
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('auto-scroll obeys speed, stop, end boundary and dispose', (
    tester,
  ) async {
    final scroll = ScrollController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            controller: scroll,
            children: const [SizedBox(height: 4000)],
          ),
        ),
      ),
    );
    final auto = ReaderAutoScroll(
      vsync: tester,
      scroll: scroll,
      endOffset: () => 100,
    );
    auto.start();
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(scroll.offset, closeTo(40, .1));
    auto.stop();
    await tester.pump(const Duration(seconds: 1));
    expect(scroll.offset, closeTo(40, .1));
    auto.speed = 100;
    auto.start();
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(scroll.offset, 100);
    expect(auto.running, isFalse);
    auto.dispose();
    await tester.pumpWidget(const SizedBox());
    scroll.dispose();
  });

  testWidgets('artwork double tap toggles favourite without zoom', (
    tester,
  ) async {
    bool liked = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 360,
            child: ReaderPanel(
              page: const ChapterPage(
                'p',
                MediaRef('missing-test.png'),
                aspectRatio: 1,
              ),
              chapterNumber: 1,
              reveal: false,
              onDoubleTapFavourite: () => liked = !liked,
            ),
          ),
        ),
      ),
    );
    final panel = find.byType(ReaderPanel);
    await tester.tap(panel);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(panel);
    await tester.pump();
    expect(liked, isTrue);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const ValueKey('reader-heart-feedback')), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const ValueKey('reader-heart-feedback'))).width,
      104,
    );
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(panel);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(panel);
    await tester.pump();
    expect(liked, isFalse);
    expect(find.byKey(const ValueKey('reader-heart-feedback')), findsNothing);
    expect(find.byType(InteractiveViewer), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 350));
  });

  testWidgets('reply preview expands and reader delegates reply composer', (
    tester,
  ) async {
    CommentSession.replies['parent'] = [
      const LocalReply('First'),
      const LocalReply('Second'),
      const LocalReply('Third'),
    ];
    String? requested;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: CommentFeedCard(
              author: 'Parent',
              text: 'Comment',
              style: style,
              interactionKey: 'parent',
              interactive: true,
              onReply: (key) => requested = key,
            ),
          ),
        ),
      ),
    );
    expect(find.text('First'), findsNothing);
    expect(find.text('Third'), findsNothing);
    await tester.tap(find.text('Хариултуудыг харах · 3'));
    await tester.pump();
    expect(find.text('Third'), findsOneWidget);
    await tester.tap(find.text('Хариултуудыг хураах · 3'));
    await tester.pump();
    expect(find.text('Third'), findsNothing);
    // The menu action delegates to the reader rather than creating another field.
    await tester.tap(find.byTooltip('Сэтгэгдлийн үйлдэл'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Хариулах'));
    await tester.pumpAndSettle();
    expect(requested, 'parent');
    expect(find.byType(TextField), findsNothing);
    CommentSession.replies['parent']!.add(const LocalReply('New reply'));
    CommentSession.changed();
    await tester.pump();
    expect(find.text('New reply'), findsOneWidget);
  });

  testWidgets('dock reply posts to its parent, not chapter comments', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ThreadCommentComposer(
            target: 'chapter:test',
            replyKey: 'parent',
            author: 'Номин',
            authorId: 'me',
            avatarPath: 'assets/images/comments/nomin.jpg',
            style: style,
            onSent: () {},
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Reply');
    await tester.pump();
    await tester.tap(find.byTooltip('Илгээх'));
    await tester.pump();
    expect(CommentSession.replies['parent']?.single.text, 'Reply');
    expect(CommentSession.replies['parent']?.single.author, 'Номин');
    expect(CommentSession.replies['parent']?.single.authorId, 'me');
    expect(CommentSession.replies['parent']?.single.id, isNotNull);
    expect(
      CommentSession.replies['parent']?.single.avatarPath,
      'assets/images/comments/nomin.jpg',
    );
    expect(CommentSession.threads['chapter:test'], isNull);
    expect(CommentSession.replyDrafts['parent'], isNull);
  });

  for (final width in [360.0, 390.0, 768.0, 1024.0]) {
    testWidgets(
      'own comment edits in one dock without losing draft at $width, 200% text',
      (tester) async {
        const target = 'manga:edit';
        CommentSession.threads[target] = [
          const LocalComment(
            'Original',
            true,
            id: 'editable',
            authorId: 'me',
            author: 'Real author',
          ),
        ];
        CommentSession.drafts[target] = 'Unsent normal comment';
        CommentEdit? editing;
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 844),
                textScaler: TextScaler.linear(2),
              ),
              child: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: width.clamp(0, 480),
                    child: StatefulBuilder(
                      builder: (context, setState) {
                        final comment = CommentSession.threads[target]!.single;
                        return Column(
                          children: [
                            Expanded(
                              child: SingleChildScrollView(
                                child: CommentFeedCard(
                                  author: comment.author!,
                                  text: comment.text,
                                  spoiler: comment.spoiler,
                                  style: style,
                                  interactive: true,
                                  localComment: comment,
                                  commentTarget: target,
                                  currentUserId: 'me',
                                  interactionKey: CommentSession.commentKey(
                                    target,
                                    comment,
                                  ),
                                  onReply: (_) {},
                                  onEdit: (edit) =>
                                      setState(() => editing = edit),
                                ),
                              ),
                            ),
                            ThreadCommentComposer(
                              key: ValueKey(editing?.draftKey ?? 'normal'),
                              target: target,
                              style: style,
                              authorId: 'me',
                              edit: editing,
                              onSent: () => setState(() => editing = null),
                              onClose: () => setState(() => editing = null),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.byTooltip('Сэтгэгдлийн үйлдэл'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Засах'));
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsOneWidget);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'Original',
        );
        await tester.enterText(find.byType(TextField), 'Edited own comment');
        await tester.pump();
        await tester.tap(find.byTooltip('Хадгалах'));
        await tester.pumpAndSettle();
        final edited = CommentSession.threads[target]!.single;
        expect(edited.text, 'Edited own comment');
        expect(edited.spoiler, isTrue);
        expect(edited.id, 'editable');
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'Unsent normal comment',
        );
        expect(find.byType(TextField), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'delete requires confirmation; others and demo have no edit actions',
    (tester) async {
      const target = 'chapter:delete';
      const own = LocalComment('Own', false, id: 'own', authorId: 'me');
      CommentSession.threads[target] = [own];
      Future<void> mountCard(LocalComment? comment) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CommentFeedCard(
              author: 'Author',
              text: 'Comment',
              style: style,
              interactionKey: 'parent',
              interactive: true,
              currentUserId: 'me',
              commentTarget: target,
              localComment: comment,
              onEdit: (_) {},
            ),
          ),
        ),
      );
      await mountCard(const LocalComment('Other', false, authorId: 'other'));
      await tester.tap(find.byTooltip('Сэтгэгдлийн үйлдэл'));
      await tester.pumpAndSettle();
      expect(find.text('Засах'), findsNothing);
      expect(find.text('Устгах'), findsNothing);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      await mountCard(null);
      await tester.tap(find.byTooltip('Сэтгэгдлийн үйлдэл'));
      await tester.pumpAndSettle();
      expect(find.text('Засах'), findsNothing);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      await mountCard(own);
      await tester.tap(find.byTooltip('Сэтгэгдлийн үйлдэл'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Устгах'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(
        tester.widget<AlertDialog>(find.byType(AlertDialog)).backgroundColor,
        style.surface,
      );
      await tester.tap(find.text('Болих'));
      await tester.pumpAndSettle();
      expect(CommentSession.threads[target], hasLength(1));
      await tester.tap(find.byTooltip('Сэтгэгдлийн үйлдэл'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Устгах'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Устгах'));
      await tester.pumpAndSettle();
      expect(CommentSession.threads[target], isEmpty);
    },
  );

  testWidgets('own local reply menu delegates edit and keeps reply identity', (
    tester,
  ) async {
    const own = LocalReply(
      'My reply',
      id: 'reply',
      authorId: 'me',
      author: 'Me',
    );
    CommentSession.replies['parent'] = [own];
    CommentEdit? requested;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: CommentFeedCard(
              author: 'Parent',
              text: 'Parent',
              style: style,
              interactionKey: 'parent',
              interactive: true,
              currentUserId: 'me',
              onEdit: (edit) => requested = edit,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Хариултуудыг харах · 1'));
    await tester.pumpAndSettle();
    final replyHeader = find.byKey(const ValueKey('reply-header'));
    final replyMenu = find.byTooltip('Хариултын үйлдэл');
    expect(
      tester.getCenter(replyMenu).dy,
      closeTo(tester.getCenter(replyHeader).dy, .1),
    );
    expect(
      tester.getRect(replyMenu).right,
      closeTo(tester.getRect(replyHeader).right, .1),
    );
    expect(tester.getSize(replyMenu), const Size(44, 44));
    await tester.tap(find.byTooltip('Хариултын үйлдэл'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Засах'));
    await tester.pumpAndSettle();
    expect(requested!.replyKey, 'parent');
    expect(CommentSession.saveEdit(requested!, 'Edited reply', false), isTrue);
    await tester.pump();
    expect(find.text('Edited reply'), findsOneWidget);
    expect(CommentSession.replies['parent']!.single.id, 'reply');
    expect(CommentSession.replies['parent']!.single.authorId, 'me');
    await tester.tap(replyMenu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Устгах'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<AlertDialog>(find.byType(AlertDialog)).backgroundColor,
      style.surface,
    );
    expect(find.text('Энэ хариултыг устгана.'), findsOneWidget);
    await tester.tap(find.text('Болих'));
    await tester.pumpAndSettle();
    expect(CommentSession.replies['parent'], hasLength(1));
  });

  testWidgets(
    'reply count ignores unloaded legacy count and includes sample data',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CommentFeedCard(
              author: 'Номин',
              text: 'Parent',
              style: style,
              replies: 99,
              replyItems: demoCommentReplies('sample', 'Номин'),
              interactionKey: 'sample',
              interactive: true,
            ),
          ),
        ),
      );
      expect(find.text('99'), findsNothing);
      expect(find.text('2'), findsOneWidget);
      expect(find.byType(UserAvatar), findsOneWidget);
      expect(find.text('Жишээ', findRichText: true), findsNothing);
      expect(find.textContaining('Жишээ'), findsNothing);
      await tester.tap(find.text('Хариултуудыг харах · 2'));
      await tester.pump();
      expect(find.textContaining('Жишээ'), findsNWidgets(2));
      expect(find.byType(UserAvatar), findsOneWidget);
      await tester.tap(find.text('Хариултуудыг хураах · 2'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Жишээ'), findsNothing);
      expect(find.byType(UserAvatar), findsOneWidget);
      CommentSession.replies['sample'] = [const LocalReply('New')];
      CommentSession.changed();
      await tester.pump();
      expect(find.text('3'), findsOneWidget);
      expect(find.text('New'), findsOneWidget);
    },
  );

  for (final width in [360.0, 390.0, 768.0, 1024.0]) {
    testWidgets('compact speed panel without ticks at $width and 200% text', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      double selected = 40;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 844),
              textScaler: TextScaler.linear(2),
            ),
            child: Scaffold(
              body: ReaderScrollSpeedSheet(
                palette: const MangaDetailPalette(
                  background: Colors.black,
                  surface: Color(0xFF0F172A),
                  accent: Colors.white,
                  foreground: Colors.white,
                ),
                initialSpeed: 40,
                onChanged: (value) => selected = value,
              ),
            ),
          ),
        ),
      );
      final slider = tester.widget<Slider>(find.byType(Slider));
      expect(slider.min, 10);
      expect(slider.max, 240);
      expect(slider.divisions, 46);
      final theme = tester.widget<SliderTheme>(find.byType(SliderTheme));
      expect(theme.data.tickMarkShape, SliderTickMarkShape.noTickMark);
      expect(theme.data.activeTickMarkColor, Colors.transparent);
      expect(theme.data.inactiveTickMarkColor, Colors.transparent);
      expect(
        tester.getSize(find.byType(ReaderScrollSpeedSheet)).width,
        lessThanOrEqualTo(280),
      );
      slider.onChanged!(55);
      await tester.pump();
      expect(selected, 55);
      expect(find.text('55 px/s'), findsOneWidget);
      expect(find.byType(ChoiceChip), findsNothing);
      expect(find.byKey(const ValueKey('reader-scroll-start')), findsNothing);
      expect(find.text('Гүйлгэж эхлэх'), findsNothing);
      expect(find.text('Гүйлгэх хурд'), findsOneWidget);
      slider.onChanged!(240);
      await tester.pump();
      expect(selected, 240);
      expect(tester.takeException(), isNull);
    });

    for (final width in [360.0, 390.0, 768.0, 1024.0]) {
      testWidgets('Reader speed is a plain menu action at $width, 200% text', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        ReaderMenuAction? selected;
        var opened = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 844),
                textScaler: TextScaler.linear(2),
              ),
              child: Scaffold(
                body: Align(
                  alignment: Alignment.topRight,
                  child: ReaderOptionsMenu(
                    palette: coverPalette,
                    continuous: width >= 768,
                    showBackgroundAudio: false,
                    showAutoScrollSpeed: true,
                    onOpened: () => opened++,
                    onSelected: (action) => selected = action,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.byTooltip('Нэмэлт тохиргоо'));
        await tester.pumpAndSettle();
        final speed = find.byWidgetPredicate(
          (widget) =>
              widget is PopupMenuItem<ReaderMenuAction> &&
              widget.value == ReaderMenuAction.autoScrollSpeed,
        );
        expect(
          find.descendant(
            of: speed,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is AppSvgIcon && widget.asset == AppIconAssets.gauge,
            ),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: speed,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is AppSvgIcon && widget.asset == AppIconAssets.circle,
            ),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: speed,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is AppSvgIcon && widget.asset == AppIconAssets.check,
            ),
          ),
          findsNothing,
        );
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is AppSvgIcon && widget.asset == AppIconAssets.circle,
          ),
          findsOneWidget,
        );
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is AppSvgIcon && widget.asset == AppIconAssets.check,
          ),
          findsOneWidget,
        );
        await tester.tap(speed);
        await tester.pumpAndSettle();
        expect(selected, ReaderMenuAction.autoScrollSpeed);
        expect(opened, 1);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
      for (final palette in [
        const CommentSheetStyle(
          background: Color(0xFF353248),
          surface: Color(0xFF4A465E),
          accent: Color(0xFFB5A4EC),
          foreground: Colors.white,
        ),
        const CommentSheetStyle(
          background: Color(0xFFF2E8DE),
          surface: Color(0xFFE4D5C7),
          accent: Color(0xFF624035),
          foreground: Color(0xFF21180F),
        ),
      ]) {
        testWidgets(
          'delete dialog uses ${palette.surface} at $width, 200% text',
          (tester) async {
            tester.view.physicalSize = Size(width, 844);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            const own = LocalComment(
              'Own',
              false,
              id: 'themed',
              authorId: 'me',
            );
            CommentSession.threads['themed'] = [own];
            await tester.pumpWidget(
              MaterialApp(
                home: MediaQuery(
                  data: MediaQueryData(
                    size: Size(width, 844),
                    textScaler: TextScaler.linear(2),
                  ),
                  child: Scaffold(
                    body: CommentFeedCard(
                      author: 'Та',
                      text: own.text,
                      style: palette,
                      interactive: true,
                      localComment: own,
                      currentUserId: 'me',
                      commentTarget: 'themed',
                      interactionKey: 'themed',
                      onEdit: (_) {},
                    ),
                  ),
                ),
              ),
            );
            await tester.tap(find.byTooltip('Сэтгэгдлийн үйлдэл'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Устгах'));
            await tester.pumpAndSettle();
            final finder = find.byType(AlertDialog);
            final dialog = tester.widget<AlertDialog>(finder);
            expect(dialog.backgroundColor, palette.surface);
            expect(dialog.surfaceTintColor, Colors.transparent);
            expect(dialog.titleTextStyle!.color, palette.foreground);
            expect(
              dialog.contentTextStyle!.color,
              palette.foreground.withValues(alpha: .8),
            );
            expect(dialog.insetPadding, const EdgeInsets.all(24));
            expect(dialog.constraints!.maxWidth, 340);
            expect(dialog.scrollable, isTrue);
            final shape = dialog.shape! as RoundedRectangleBorder;
            expect(shape.borderRadius, BorderRadius.circular(20));
            expect(shape.side.color, palette.foreground.withValues(alpha: .08));
            final buttonFinder = find.descendant(
              of: finder,
              matching: find.byType(FilledButton),
            );
            final button = tester.widget<FilledButton>(buttonFinder);
            expect(button.style!.backgroundColor!.resolve({}), palette.accent);
            expect(
              button.style!.foregroundColor!.resolve({}),
              palette.accent.computeLuminance() > .179
                  ? Colors.black
                  : Colors.white,
            );
            expect(
              tester.getSize(buttonFinder).height,
              greaterThanOrEqualTo(44),
            );
            final surface = find.descendant(
              of: finder,
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is Material && widget.type == MaterialType.card,
              ),
            );
            expect(tester.getSize(surface).width, lessThanOrEqualTo(340));
            expect(tester.takeException(), isNull);
            await tester.tap(find.text('Болих'));
            await tester.pumpAndSettle();
            expect(CommentSession.threads['themed'], hasLength(1));
            await tester.pumpWidget(const SizedBox());
          },
        );
      }
    }
  }
}
