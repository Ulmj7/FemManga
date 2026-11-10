import 'dart:async';

import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/core/app_theme.dart';
import 'package:dollsmanga_mobile_app/core/catalog.dart';
import 'package:dollsmanga_mobile_app/core/comments/comment_sheet.dart';
import 'package:dollsmanga_mobile_app/core/comments/comments_api.dart';
import 'package:dollsmanga_mobile_app/core/comments/comments_service.dart';
import 'package:dollsmanga_mobile_app/core/comments/live_comments.dart';
import 'package:dollsmanga_mobile_app/core/local_state.dart';
import 'package:dollsmanga_mobile_app/features/chat/data/mock_chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/chat/domain/chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/manga_detail/manga_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/community_harness.dart';
import '../../helpers/mobile_auth_harness.dart';

class _Memory implements LocalStorage {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String v) async => value = v;
}

const _series = ApiHarness.seriesA;
const _me = AuthHarness.accountId;

Map<String, dynamic> _comment(
  String id, {
  String? text,
  String user = 'someone',
  String name = 'Бат',
  String? parentId,
  String? replyToUserId,
  int hearts = 0,
  bool hearted = false,
  int? replies,
  List<Map<String, dynamic>>? preview,
  bool deleted = false,
}) => commentJson(
  id: id,
  content: text ?? 'Сэтгэгдэл $id',
  targetType: 'SERIES',
  targetId: _series,
  userId: user,
  userName: name,
  parentId: parentId,
  replyToUserId: replyToUserId,
  reactionCount: hearts,
  hasHearted: hearted,
  replyCount: replies,
  replies: preview,
  isDeleted: deleted,
  createdAt: DateTime.now().toUtc().toIso8601String(),
);

ResponseBody _page(List<Map<String, dynamic>> items, [String? next]) =>
    successReply({'comments': items, 'nextCursor': next});

ResponseBody _replies(List<Map<String, dynamic>> items, [String? next]) =>
    successReply({'replies': items, 'nextCursor': next});

void main() {
  late ApiHarness h;
  late CommentsService service;

  /// Routes are registered before the screen is built, because it asks for the
  /// first page immediately.
  Future<void> mount(
    WidgetTester tester,
    void Function(ApiHarness h) routes,
  ) async {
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
    CommentSession.drafts.clear();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStateProvider.overrideWithValue(store),
          catalogProvider.overrideWithValue(
            const LocalCatalog(
              manga: [MangaDetailData(id: _series, title: 'Серверийн манга')],
            ),
          ),
          chatRepositoryProvider.overrideWithValue(MockChatRepository()),
          commentsServiceProvider.overrideWithValue(service),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const MediaQuery(
            data: MediaQueryData(size: Size(390, 844), disableAnimations: true),
            child: MangaDetailScreen(id: _series, openComments: true),
          ),
        ),
      ),
    );
  }

  Future<void> open(
    WidgetTester tester,
    void Function(ApiHarness h) routes,
  ) async {
    await mount(tester, routes);
    await tester.pumpAndSettle();
  }

  Finder heart(String id) => find.byKey(ValueKey('live-heart-$id'));
  Finder menu(String id) => find.byKey(ValueKey('live-comment-menu-$id'));
  Finder countIn(Finder of, String text) =>
      find.descendant(of: of, matching: find.text(text));

  Future<void> typeAndSend(
    WidgetTester tester,
    String text, {
    String button = 'Илгээх',
  }) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
    await tester.tap(find.byTooltip(button));
    await tester.pumpAndSettle();
  }

  group('loading states', () {
    testWidgets('a spinner shows while loading, then only server comments', (
      tester,
    ) async {
      final gate = Completer<ResponseBody>();
      await mount(tester, (h) => h.on('GET', 'comments', (_) => gate.future));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      gate.complete(
        _page([_comment('c1', text: 'Анхны сэтгэгдэл', hearts: 3)]),
      );
      await tester.pumpAndSettle();

      expect(find.text('Анхны сэтгэгдэл'), findsOneWidget);
      expect(find.text('Бат'), findsOneWidget);
      expect(find.text('Дөнгөж сая'), findsOneWidget);
      expect(countIn(heart('c1'), '3'), findsOneWidget);
      expect(find.byType(CommentFeedCard), findsNothing);
      expect(find.byType(LiveCommentComposer), findsOneWidget);
      final query = h.calls('GET', 'comments').single.queryParameters;
      expect(query['targetType'], 'SERIES');
      expect(query['targetId'], _series);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('an empty series shows the invitation, not demo comments', (
      tester,
    ) async {
      await open(tester, (h) => h.on('GET', 'comments', (_) => _page([])));
      expect(
        find.text(
          'Одоогоор коммент байхгүй байна. Та анхны комментийг үлдээгээрэй!',
        ),
        findsOneWidget,
      );
      expect(find.text('Саруул'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a failed load shows the server message and retries', (
      tester,
    ) async {
      await open(
        tester,
        (h) =>
            h.on('GET', 'comments', (_) => errorReply(429, 'Түр хүлээнэ үү.')),
      );
      expect(find.text('Түр хүлээнэ үү.'), findsOneWidget);

      h.on('GET', 'comments', (_) => _page([_comment('c1')]));
      await tester.tap(find.byKey(const ValueKey('live-comments-retry')));
      await tester.pumpAndSettle();

      expect(find.text('Түр хүлээнэ үү.'), findsNothing);
      expect(find.text('Сэтгэгдэл c1'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('more comments load by cursor and the button then goes away', (
      tester,
    ) async {
      await open(
        tester,
        (h) => h.on('GET', 'comments', (r) {
          return r.queryParameters['cursor'] == 'c1'
              ? _page([_comment('c2')])
              : _page([_comment('c1')], 'c1');
        }),
      );
      final more = find.byKey(const ValueKey('live-more-comments'));
      expect(more, findsOneWidget);

      await tester.ensureVisible(more);
      await tester.tap(more);
      await tester.pumpAndSettle();

      expect(find.text('Сэтгэгдэл c1'), findsOneWidget);
      expect(find.text('Сэтгэгдэл c2'), findsOneWidget);
      expect(more, findsNothing);
      expect(h.calls('GET', 'comments').last.queryParameters['cursor'], 'c1');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a deleted parent is a placeholder with no actions', (
      tester,
    ) async {
      await open(
        tester,
        (h) => h.on(
          'GET',
          'comments',
          (_) => _page([_comment('c1', deleted: true, replies: 2)]),
        ),
      );
      expect(
        find.byKey(const ValueKey('live-comment-deleted-c1')),
        findsOneWidget,
      );
      expect(find.text('Сэтгэгдэл c1'), findsNothing);
      expect(heart('c1'), findsNothing);
      expect(menu('c1'), findsNothing);
      expect(
        find.byKey(const ValueKey('live-replies-toggle-c1')),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('hearts', () {
    testWidgets('a tap shows the server count and sends one toggle', (
      tester,
    ) async {
      await open(tester, (h) {
        h.on('GET', 'comments', (_) => _page([_comment('c1', hearts: 2)]));
        h.on(
          'POST',
          'comments/c1/reactions/heart',
          (_) => successReply({
            'commentId': 'c1',
            'reactionCount': 9,
            'hasHearted': true,
          }),
        );
      });

      await tester.tap(heart('c1'));
      await tester.tap(heart('c1'));
      await tester.pumpAndSettle();

      expect(h.calls('POST', 'comments/c1/reactions/heart'), hasLength(1));
      expect(countIn(heart('c1'), '9'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a refused heart is undone and the reason is shown', (
      tester,
    ) async {
      await open(tester, (h) {
        h.on('GET', 'comments', (_) => _page([_comment('c1', hearts: 2)]));
        h.on(
          'POST',
          'comments/c1/reactions/heart',
          (_) => errorReply(403, 'Энэ үйлдлийг хийх эрхгүй'),
        );
      });

      await tester.tap(heart('c1'));
      await tester.pumpAndSettle();

      expect(countIn(heart('c1'), '2'), findsOneWidget);
      expect(find.text('Энэ үйлдлийг хийх эрхгүй'), findsOneWidget);
      expect(h.calls('POST', 'comments/c1/reactions/heart'), hasLength(1));
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('writing', () {
    testWidgets('a new comment posts to the series and appears first', (
      tester,
    ) async {
      await open(tester, (h) {
        h.on('GET', 'comments', (_) => _page([_comment('old')]));
        h.on(
          'POST',
          'comments',
          (_) => successReply(
            _comment('new', text: 'Шинэ бичлэг', user: _me, name: 'Би'),
            status: 201,
          ),
        );
      });

      await typeAndSend(tester, 'Шинэ бичлэг');

      expect(h.calls('POST', 'comments').single.data, {
        'content': 'Шинэ бичлэг',
        'targetType': 'SERIES',
        'targetId': _series,
      });
      expect(find.text('Шинэ бичлэг'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      expect(
        tester.getTopLeft(find.text('Шинэ бичлэг')).dy,
        lessThan(tester.getTopLeft(find.text('Сэтгэгдэл old')).dy),
      );
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a rejected post keeps the text and can be sent again', (
      tester,
    ) async {
      await open(tester, (h) {
        h.on('GET', 'comments', (_) => _page([]));
        h.on(
          'POST',
          'comments',
          (_) => errorReply(
            400,
            'Оруулсан мэдээллийг шалгана уу',
            code: 'VALIDATION_ERROR',
          ),
        );
      });

      await typeAndSend(tester, 'Богино');

      expect(
        find.byKey(const ValueKey('comment-composer-error')),
        findsOneWidget,
      );
      expect(find.text('Оруулсан мэдээллийг шалгана уу'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Богино',
      );

      h.on(
        'POST',
        'comments',
        (_) => successReply(
          _comment('ok', text: 'Богино', user: _me),
          status: 201,
        ),
      );
      await tester.tap(find.byTooltip('Илгээх'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('comment-composer-error')),
        findsNothing,
      );
      expect(h.calls('POST', 'comments'), hasLength(2));
      expect(find.text('Богино'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a reply goes to the comment and opens its thread', (
      tester,
    ) async {
      await open(tester, (h) {
        h.on(
          'GET',
          'comments',
          (_) => _page([_comment('c1', user: 'someone')]),
        );
        h.on(
          'POST',
          'comments',
          (_) => successReply(
            _comment(
              'r1',
              text: 'Миний хариу',
              user: _me,
              name: 'Би',
              parentId: 'c1',
              replyToUserId: 'someone',
            ),
            status: 201,
          ),
        );
      });

      await tester.tap(menu('c1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Хариулах').last);
      await tester.pumpAndSettle();
      expect(find.text('Бат-д хариулах'), findsOneWidget);

      await typeAndSend(tester, 'Миний хариу');

      expect(h.calls('POST', 'comments').single.data, {
        'content': 'Миний хариу',
        'targetType': 'SERIES',
        'targetId': _series,
        'parentId': 'c1',
        'replyToUserId': 'someone',
      });
      expect(find.text('Миний хариу'), findsOneWidget, reason: 'thread opened');
      expect(find.text('Бат-д хариулах'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('replies', () {
    testWidgets('opening a thread fetches the rest and pages by cursor', (
      tester,
    ) async {
      await open(tester, (h) {
        h.on(
          'GET',
          'comments',
          (_) => _page([
            _comment(
              'c1',
              replies: 3,
              preview: [_comment('r1', parentId: 'c1')],
            ),
          ]),
        );
        h.on('GET', 'comments/c1/replies', (r) {
          return r.queryParameters['cursor'] == 'r2'
              ? _replies([_comment('r3', parentId: 'c1')])
              : _replies([
                  _comment('r1', parentId: 'c1'),
                  _comment('r2', parentId: 'c1'),
                ], 'r2');
        });
      });
      final toggle = find.byKey(const ValueKey('live-replies-toggle-c1'));
      expect(find.text('Хариултуудыг харах · 3'), findsOneWidget);
      expect(find.text('Сэтгэгдэл r1'), findsNothing, reason: 'collapsed');

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.text('Сэтгэгдэл r1'), findsOneWidget);
      expect(find.text('Сэтгэгдэл r2'), findsOneWidget);
      expect(find.text('Сэтгэгдэл r3'), findsNothing);

      final more = find.byKey(const ValueKey('live-more-replies-c1'));
      await tester.ensureVisible(more);
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(find.text('Сэтгэгдэл r3'), findsOneWidget);
      expect(more, findsNothing);
      expect(h.calls('GET', 'comments/c1/replies'), hasLength(2));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a reply to a reply names the person and keeps the root', (
      tester,
    ) async {
      await open(tester, (h) {
        h.on(
          'GET',
          'comments',
          (_) => _page([
            _comment(
              'c1',
              user: 'owner',
              name: 'Эзэн',
              replies: 1,
              preview: [
                _comment(
                  'r1',
                  parentId: 'c1',
                  user: 'guest',
                  name: 'Зочин',
                  replyToUserId: 'owner',
                ),
              ],
            ),
          ]),
        );
        h.on(
          'POST',
          'comments',
          (_) => successReply(
            _comment('r2', user: _me, parentId: 'c1', replyToUserId: 'guest'),
            status: 201,
          ),
        );
      });
      await tester.tap(find.byKey(const ValueKey('live-replies-toggle-c1')));
      await tester.pumpAndSettle();

      await tester.tap(menu('r1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Хариулах').last);
      await tester.pumpAndSettle();
      expect(find.text('Зочин-д хариулах'), findsOneWidget);
      await typeAndSend(tester, 'Хариулт');

      final body = h.calls('POST', 'comments').single.data as Map;
      expect(body['parentId'], 'c1');
      expect(body['replyToUserId'], 'guest');
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('own comments', () {
    testWidgets('only the viewer sees edit and delete on their text', (
      tester,
    ) async {
      await open(
        tester,
        (h) => h.on(
          'GET',
          'comments',
          (_) => _page([_comment('mine', user: _me), _comment('theirs')]),
        ),
      );

      await tester.tap(menu('theirs'));
      await tester.pumpAndSettle();
      expect(find.text('Засах'), findsNothing);
      expect(find.text('Устгах'), findsNothing);
      expect(find.text('Хуулах'), findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      await tester.tap(menu('mine'));
      await tester.pumpAndSettle();
      expect(find.text('Засах'), findsOneWidget);
      expect(find.text('Устгах'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('editing sends only the new text and updates the card', (
      tester,
    ) async {
      await open(tester, (h) {
        h.on(
          'GET',
          'comments',
          (_) => _page([_comment('mine', user: _me, text: 'Хуучин')]),
        );
        h.on(
          'PATCH',
          'comments/mine',
          (_) => successReply(_comment('mine', user: _me, text: 'Шинэчилсэн')),
        );
      });

      await tester.tap(menu('mine'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Засах'));
      await tester.pumpAndSettle();
      expect(find.text('Сэтгэгдэл засах'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Хуучин',
      );

      await typeAndSend(tester, 'Шинэчилсэн', button: 'Хадгалах');

      expect(h.calls('PATCH', 'comments/mine').single.data, {
        'content': 'Шинэчилсэн',
      });
      expect(find.text('Шинэчилсэн'), findsOneWidget);
      expect(find.text('Хуучин'), findsNothing);
      expect(find.text('Сэтгэгдэл засах'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('deleting asks first, then removes the comment', (
      tester,
    ) async {
      await open(tester, (h) {
        h.on(
          'GET',
          'comments',
          (_) => _page([_comment('mine', user: _me), _comment('theirs')]),
        );
        h.on('DELETE', 'comments/mine', (_) => jsonReply(null, status: 204));
      });

      await tester.tap(menu('mine'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Устгах'));
      await tester.pumpAndSettle();
      expect(find.text('Сэтгэгдлийг устгах уу?'), findsOneWidget);
      expect(h.calls('DELETE', 'comments/mine'), isEmpty);

      await tester.tap(find.widgetWithText(FilledButton, 'Устгах'));
      await tester.pumpAndSettle();

      expect(h.calls('DELETE', 'comments/mine'), hasLength(1));
      expect(find.text('Сэтгэгдэл mine'), findsNothing);
      expect(find.text('Сэтгэгдэл theirs'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('cancelling the confirmation deletes nothing', (tester) async {
      await open(tester, (h) {
        h.on('GET', 'comments', (_) => _page([_comment('mine', user: _me)]));
      });
      await tester.tap(menu('mine'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Устгах'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Болих'));
      await tester.pumpAndSettle();

      expect(h.calls('DELETE', 'comments/mine'), isEmpty);
      expect(find.text('Сэтгэгдэл mine'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
