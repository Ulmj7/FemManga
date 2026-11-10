import 'dart:async';

import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/core/catalog.dart';
import 'package:dollsmanga_mobile_app/features/chat/application/chat_controller.dart';
import 'package:dollsmanga_mobile_app/features/chat/chat_routes.dart';
import 'package:dollsmanga_mobile_app/features/chat/data/api_chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/chat/data/chat_api.dart';
import 'package:dollsmanga_mobile_app/features/chat/domain/chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/chat/presentation/widgets/conversation_body.dart';
import 'package:dollsmanga_mobile_app/features/profile/profile_routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/chat_fixtures.dart';
import '../../helpers/community_harness.dart';
import '../../helpers/pump_dolls_app.dart';

const _series = ApiHarness.seriesA;
const _messages = 'chat/series/$_series/messages';

/// The whole app on the chat API's fake backend.
class _Live {
  _Live(this.h, this.repo, this.controller);
  final ApiHarness h;
  final ApiChatRepository repo;
  final ChatController controller;
}

/// Lets the fake HTTP stack, which runs on the test clock, answer.
Future<void> _settle(WidgetTester tester, {bool animations = true}) async {
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
  // A spinner animates for as long as it is on screen, so a test that is
  // holding a request open cannot wait for the frames to stop.
  if (animations) await tester.pumpAndSettle();
}

Future<_Live> _mount(
  WidgetTester tester, {
  String location = ChatRoutes.chat,
  void Function(ApiHarness h)? routes,
  List<MangaDetailData> manga = const [],
  bool settle = true,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final h = ApiHarness();
  addTearDown(h.dispose);
  await drive(tester, h.start());
  routes?.call(h);
  final repo = ApiChatRepository(
    api: ChatApi(client: h.writer, currentUserId: () => h.accountId),
    currentUserId: () => h.accountId,
  )..bindUser(h.accountId);
  // The defaults, including the simulated feed that must stay out of a live chat.
  final controller = ChatController(repo);
  addTearDown(() {
    controller.dispose();
    repo.dispose();
  });
  await pumpDollsApp(
    tester,
    initialLocation: location,
    catalog: LocalCatalog(manga: manga),
    extraOverrides: [
      chatRepositoryProvider.overrideWithValue(repo),
      chatControllerProvider.overrideWithValue(controller),
    ],
    settle: false,
  );
  await _settle(tester, animations: settle);
  return _Live(h, repo, controller);
}

void _room(
  ApiHarness h, {
  String id = _series,
  List<Map<String, dynamic>>? messages,
  String? nextCursor,
  int? memberCount = 4207,
}) {
  h.on(
    'GET',
    'chat/series/$id',
    (_) => successReply({'id': id, 'memberCount': ?memberCount}),
  );
  h.on(
    'GET',
    'chat/series/$id/messages',
    (_) => successReply(
      messagesData(
        messages ?? [chatMessageJson(n: 1, content: 'Анхны мессеж')],
        nextCursor: nextCursor,
      ),
    ),
  );
}

const _room1 = MangaDetailData(id: _series, title: 'Серверийн манга');

List<int> _range(int from, int to) => [for (var n = from; n <= to; n++) n];

Finder get _field => find.byType(TextField);
Finder get _send => find.byIcon(Icons.send_outlined);

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(_field, text);
  await tester.pump();
}

void main() {
  group('room list', () {
    testWidgets('names rooms from the catalogue and the unified room itself', (
      tester,
    ) async {
      await _mount(
        tester,
        manga: const [_room1],
        routes: (h) => h.on(
          'GET',
          'chat/series',
          (_) => successReply([roomJson(id: globalRoom), roomJson()]),
        ),
      );

      expect(find.text('Нэгдсэн чат'), findsOneWidget);
      expect(find.text('Серверийн манга'), findsOneWidget);
      // Neither the id nor a mock sample may show up.
      expect(find.text(_series), findsNothing);
      expect(find.text('Moonlit Heir'), findsNothing);
    });

    testWidgets(
      'a room the catalogue does not know is a community, not an id',
      (tester) async {
        await _mount(
          tester,
          routes: (h) =>
              h.on('GET', 'chat/series', (_) => successReply([roomJson()])),
        );

        expect(find.text('Коммунити'), findsOneWidget);
        expect(find.text(_series), findsNothing);
      },
    );

    testWidgets('shows progress while rooms load, then the rooms', (
      tester,
    ) async {
      final gate = Completer<ResponseBody>();
      await _mount(
        tester,
        settle: false,
        routes: (h) => h.on('GET', 'chat/series', (_) => gate.future),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Чат хоосон байна'), findsNothing);

      gate.complete(successReply([roomJson(id: globalRoom)]));
      await _settle(tester);

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Нэгдсэн чат'), findsOneWidget);
    });

    testWidgets(
      'without Premium or staff access it says so, in the server\'s words, and can retry',
      (tester) async {
        final live = await _mount(
          tester,
          routes: (h) => h.on(
            'GET',
            'chat/series',
            (_) => errorReply(403, 'Зөвхөн Premium эсвэл staff'),
          ),
        );

        expect(find.text('Захиалагчдад нээлттэй'), findsOneWidget);
        expect(find.text('Зөвхөн Premium эсвэл staff'), findsOneWidget);

        live.h.on(
          'GET',
          'chat/series',
          (_) => successReply([roomJson(id: globalRoom)]),
        );
        await tester.tap(find.text('Дахин оролдох'));
        await _settle(tester);

        expect(find.text('Нэгдсэн чат'), findsOneWidget);
        expect(find.text('Захиалагчдад нээлттэй'), findsNothing);
      },
    );

    testWidgets('chat switched off is told apart from a lost connection', (
      tester,
    ) async {
      await _mount(
        tester,
        routes: (h) => h.on(
          'GET',
          'chat/series',
          (_) => errorReply(503, 'Чат засварт байна', code: 'CHAT_DISABLED'),
        ),
      );

      expect(find.text('Чат түр хаалттай'), findsOneWidget);
      expect(find.text('Чат засварт байна'), findsOneWidget);

      final dropped = await _mount(
        tester,
        routes: (h) =>
            h.on('GET', 'chat/series', (r) => throw connectionDrop(r)),
      );
      expect(find.text('Чат ачаалж чадсангүй'), findsOneWidget);
      expect(dropped.repo.roomsError, isNotNull);
    });

    testWidgets('an empty list says so and offers a refresh', (tester) async {
      await _mount(
        tester,
        routes: (h) => h.on('GET', 'chat/series', (_) => successReply([])),
      );

      expect(find.text('Одоогоор нээлттэй коммунити алга.'), findsOneWidget);
      expect(find.text('Шинэчлэх'), findsOneWidget);
    });

    testWidgets('pulling down reloads the list', (tester) async {
      final live = await _mount(
        tester,
        routes: (h) => h.on(
          'GET',
          'chat/series',
          (_) => successReply([roomJson(id: globalRoom)]),
        ),
      );
      expect(live.h.calls('GET', 'chat/series'), hasLength(1));

      await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
      await _settle(tester);

      expect(live.h.calls('GET', 'chat/series'), hasLength(2));
    });

    testWidgets('opens the room that was tapped', (tester) async {
      await _mount(
        tester,
        manga: const [_room1],
        routes: (h) {
          h.on('GET', 'chat/series', (_) => successReply([roomJson()]));
          _room(h);
        },
      );

      await tester.tap(find.text('Серверийн манга'));
      await _settle(tester);

      expect(find.text('Анхны мессеж'), findsOneWidget);
      expect(find.text('4.2 мянга гишүүн'), findsOneWidget);
    });
  });

  group('room', () {
    testWidgets('shows the history with names and the member count', (
      tester,
    ) async {
      await _mount(
        tester,
        manga: const [_room1],
        location: ChatRoutes.community(ChatRoutes.chat, _series),
        routes: (h) => _room(
          h,
          messages: [
            chatMessageJson(n: 1, content: 'Анхны', userName: 'Сарнай'),
            chatMessageJson(
              n: 2,
              content: 'Хоёр',
              userId: 'b',
              userName: 'Бат',
            ),
          ],
        ),
      );

      expect(find.text('Серверийн манга'), findsOneWidget);
      expect(find.text('4.2 мянга гишүүн'), findsOneWidget);
      expect(find.text('Анхны'), findsOneWidget);
      expect(find.text('Хоёр'), findsOneWidget);
      expect(find.text('Сарнай'), findsOneWidget);
      expect(find.text('Бат'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets(
      'leaves the member count out when the server did not give one',
      (tester) async {
        await _mount(
          tester,
          location: ChatRoutes.community(ChatRoutes.chat, _series),
          routes: (h) => _room(h, memberCount: null),
        );

        expect(find.textContaining('гишүүн'), findsNothing);
      },
    );

    testWidgets('opens from a link even when the room list cannot be loaded', (
      tester,
    ) async {
      // No route for the list: it fails, and the room must not depend on it.
      final live = await _mount(
        tester,
        location: ChatRoutes.community(ChatRoutes.chat, 'global'),
        routes: (h) => _room(h, id: 'global'),
      );

      expect(live.repo.roomsStatus.name, 'failed');
      expect(find.text('Нэгдсэн чат'), findsOneWidget);
      expect(find.text('Анхны мессеж'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('an empty room still lets the first message be written', (
      tester,
    ) async {
      await _mount(
        tester,
        location: ChatRoutes.community(ChatRoutes.chat, _series),
        routes: (h) => _room(h, messages: []),
      );

      expect(find.text('Эхний мессежийг та бичээрэй.'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('a refused room explains itself and offers no composer', (
      tester,
    ) async {
      await _mount(
        tester,
        location: ChatRoutes.community(ChatRoutes.chat, _series),
        routes: (h) {
          h.on(
            'GET',
            'chat/series/$_series',
            (_) => errorReply(403, 'Premium хэрэгтэй'),
          );
          h.on('GET', _messages, (_) => errorReply(403, 'Premium хэрэгтэй'));
        },
      );

      expect(find.text('Захиалагчдад нээлттэй'), findsOneWidget);
      expect(find.text('Premium хэрэгтэй'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('a room that does not exist says so', (tester) async {
      await _mount(
        tester,
        location: ChatRoutes.community(ChatRoutes.chat, _series),
        routes: (h) {
          h.on(
            'GET',
            'chat/series/$_series',
            (_) => errorReply(404, 'Өрөө олдсонгүй'),
          );
          h.on('GET', _messages, (_) => errorReply(404, 'Өрөө олдсонгүй'));
        },
      );

      expect(find.text('Коммунити олдсонгүй'), findsOneWidget);
      expect(find.text('Өрөө олдсонгүй'), findsOneWidget);
    });

    testWidgets('shows progress while the first messages load', (tester) async {
      final gate = Completer<ResponseBody>();
      await _mount(
        tester,
        settle: false,
        location: ChatRoutes.community(ChatRoutes.chat, _series),
        routes: (h) {
          h.on(
            'GET',
            'chat/series/$_series',
            (_) => successReply({'memberCount': 3}),
          );
          h.on('GET', _messages, (_) => gate.future);
        },
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byType(TextField), findsNothing);

      gate.complete(successReply(messagesData([chatMessageJson()])));
      await _settle(tester);
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('the refresh button reads the room again', (tester) async {
      final live = await _mount(
        tester,
        location: ChatRoutes.community(ChatRoutes.chat, _series),
        routes: _room,
      );
      expect(live.h.calls('GET', _messages), hasLength(1));
      live.h.on(
        'GET',
        _messages,
        (_) => successReply(
          messagesData([
            chatMessageJson(n: 1, content: 'Анхны мессеж'),
            chatMessageJson(n: 2, content: 'Шинэ ирсэн'),
          ]),
        ),
      );

      await tester.tap(find.byTooltip('Шинэчлэх'));
      await _settle(tester);

      expect(find.text('Шинэ ирсэн'), findsOneWidget);
      expect(find.text('Анхны мессеж'), findsOneWidget);
    });

    testWidgets('a failed refresh keeps the history and says it failed', (
      tester,
    ) async {
      final live = await _mount(
        tester,
        location: ChatRoutes.community(ChatRoutes.chat, _series),
        routes: _room,
      );
      live.h.on('GET', _messages, (_) => errorReply(429, 'Хэт олон хүсэлт'));

      await tester.tap(find.byTooltip('Шинэчлэх'));
      await _settle(tester);

      expect(find.text('Анхны мессеж'), findsOneWidget);
      expect(find.text('Хэт олон хүсэлт'), findsOneWidget);
    });
  });

  group('writing', () {
    testWidgets('sends the message and clears the field', (tester) async {
      final live = await _mount(
        tester,
        location: ChatRoutes.community(ChatRoutes.chat, _series),
        routes: (h) {
          _room(h);
          h.on(
            'POST',
            _messages,
            (_) => successReply(
              chatMessageJson(
                n: 2,
                content: 'Сайн байна уу',
                userId: h.accountId!,
                userName: 'Би',
              ),
              status: 201,
            ),
          );
        },
      );

      await _type(tester, '  Сайн байна уу  ');
      await tester.tap(_send);
      await _settle(tester);

      expect(live.h.calls('POST', _messages).single.data, {
        'content': 'Сайн байна уу',
      });
      expect(find.text('Сайн байна уу'), findsOneWidget);
      expect(tester.widget<TextField>(_field).controller!.text, isEmpty);
    });

    testWidgets('blank text sends nothing', (tester) async {
      final live = await _mount(
        tester,
        location: ChatRoutes.community(ChatRoutes.chat, _series),
        routes: _room,
      );

      await _type(tester, '   ');
      await tester.tap(_send);
      await _settle(tester);

      expect(live.h.calls('POST', _messages), isEmpty);
    });

    testWidgets(
      'while a message is on its way the button waits and one tap is one message',
      (tester) async {
        final gate = Completer<ResponseBody>();
        final live = await _mount(
          tester,
          location: ChatRoutes.community(ChatRoutes.chat, _series),
          routes: (h) {
            _room(h);
            h.on('POST', _messages, (_) => gate.future);
          },
        );

        await _type(tester, 'нэг');
        await tester.tap(_send);
        await tester.pump();
        await tester.tap(_send, warnIfMissed: false);
        await tester.pump();
        final button = find.widgetWithIcon(IconButton, Icons.send_outlined);
        expect(tester.widget<IconButton>(button).onPressed, isNull);

        gate.complete(
          successReply(chatMessageJson(n: 2, content: 'нэг'), status: 201),
        );
        await _settle(tester);

        expect(live.h.calls('POST', _messages), hasLength(1));
        expect(tester.widget<IconButton>(button).onPressed, isNotNull);
      },
    );

    testWidgets('a refusal puts the words back and tells the viewer why', (
      tester,
    ) async {
      final live = await _mount(
        tester,
        location: ChatRoutes.community(ChatRoutes.chat, _series),
        routes: (h) {
          _room(h);
          h.on('POST', _messages, (_) => errorReply(403, 'Premium дууссан'));
        },
      );

      await _type(tester, 'Алга болохгүй');
      await tester.tap(_send);
      await _settle(tester);

      expect(find.text('Premium дууссан'), findsOneWidget);
      expect(
        tester.widget<TextField>(_field).controller!.text,
        'Алга болохгүй',
      );
      expect(
        find.text('Алга болохгүй'),
        findsOneWidget,
        reason: 'only in the field',
      );
      expect(live.repo.messages(_series), hasLength(1));
    });

    testWidgets('chat switched off while writing is not a doubtful send', (
      tester,
    ) async {
      await _mount(
        tester,
        location: ChatRoutes.community(ChatRoutes.chat, _series),
        routes: (h) {
          _room(h);
          h.on(
            'POST',
            _messages,
            (_) => errorReply(503, 'Чат хаалттай', code: 'CHAT_DISABLED'),
          );
        },
      );

      await _type(tester, 'a');
      await tester.tap(_send);
      await _settle(tester);

      expect(find.text('Чат хаалттай'), findsOneWidget);
      expect(find.textContaining('тодорхойгүй'), findsNothing);
    });

    testWidgets(
      'with no answer it warns that the message may have been saved',
      (tester) async {
        final live = await _mount(
          tester,
          location: ChatRoutes.community(ChatRoutes.chat, _series),
          routes: (h) {
            _room(h);
            h.on('POST', _messages, (request) => throw connectionDrop(request));
          },
        );

        await _type(tester, 'a');
        await tester.tap(_send);
        await _settle(tester);

        expect(
          find.text(
            'Мессеж илгээгдсэн эсэх тодорхойгүй. Түүхийг шалгаад дахин илгээнэ үү.',
          ),
          findsOneWidget,
        );
        expect(tester.widget<TextField>(_field).controller!.text, 'a');
        expect(live.h.calls('POST', _messages), hasLength(1));
        // The room was read again, so a message that did arrive is shown.
        expect(live.h.calls('GET', _messages), hasLength(2));
      },
    );

    testWidgets('answers a message by its id', (tester) async {
      final live = await _mount(
        tester,
        location: ChatRoutes.community(ChatRoutes.chat, _series),
        routes: (h) {
          _room(h);
          h.on(
            'POST',
            _messages,
            (_) => successReply(chatMessageJson(n: 2), status: 201),
          );
        },
      );

      await tester.longPress(find.text('Анхны мессеж'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Хариулах'));
      await tester.pumpAndSettle();
      expect(find.text('Тест-д хариулж байна'), findsOneWidget);

      await _type(tester, 'Хариулт');
      await tester.tap(_send);
      await _settle(tester);

      expect(live.h.calls('POST', _messages).single.data, {
        'content': 'Хариулт',
        'replyToId': messageId(1),
      });
      expect(find.text('Тест-д хариулж байна'), findsNothing);
    });

    testWidgets(
      'shows the quote the server sent for a message that is not loaded',
      (tester) async {
        await _mount(
          tester,
          location: ChatRoutes.community(ChatRoutes.chat, _series),
          routes: (h) => _room(
            h,
            messages: [
              chatMessageJson(
                n: 5,
                content: 'Хариу',
                replyTo: {
                  'id': messageId(1),
                  'content': 'Өмнөх хуудасны мессеж',
                  'user': {'id': 'x', 'name': 'Сарнай'},
                },
              ),
            ],
          ),
        );

        expect(find.textContaining('Өмнөх хуудасны мессеж'), findsOneWidget);
      },
    );

    testWidgets('no simulated typing or canned reply ever appears', (
      tester,
    ) async {
      final live = await _mount(
        tester,
        location: ChatRoutes.community(ChatRoutes.chat, _series),
        routes: (h) {
          _room(h);
          h.on(
            'POST',
            _messages,
            (_) =>
                successReply(chatMessageJson(n: 2, content: 'a'), status: 201),
          );
        },
      );

      await _type(tester, 'a');
      await tester.tap(_send);
      // The simulated feed answers after two seconds, typing from the first.
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(live.controller.typingSender(_series), isNull);
      expect(find.textContaining('бичиж байна'), findsNothing);

      await tester.pump(const Duration(seconds: 5));

      // What the feed leaves behind once it has run.
      expect(live.controller.unread(_series), 0);
      expect(live.controller.totalUnread, 0);
      for (final canned in ChatController.cannedReplies) {
        expect(find.text(canned), findsNothing);
      }
      expect(live.repo.messages(_series), hasLength(2));
    });
  });

  group('message actions', () {
    testWidgets('own messages can be answered or deleted, with no reactions', (
      tester,
    ) async {
      late ApiHarness harness;
      await _mount(
        tester,
        location: ChatRoutes.community(ChatRoutes.chat, _series),
        routes: (h) {
          harness = h;
          _room(
            h,
            messages: [
              chatMessageJson(n: 1, content: 'Минийх', userId: h.accountId!),
            ],
          );
        },
      );
      expect(harness.accountId, isNotNull);

      await tester.longPress(find.text('Минийх'));
      await tester.pumpAndSettle();

      expect(find.text('Хариулах'), findsOneWidget);
      expect(find.text('Устгах'), findsOneWidget);
      expect(find.text('👍'), findsNothing);
    });

    testWidgets('another person\'s message cannot be deleted', (tester) async {
      await _mount(
        tester,
        location: ChatRoutes.community(ChatRoutes.chat, _series),
        routes: _room,
      );

      await tester.longPress(find.text('Анхны мессеж'));
      await tester.pumpAndSettle();

      expect(find.text('Хариулах'), findsOneWidget);
      expect(find.text('Устгах'), findsNothing);
    });

    testWidgets('deleting asks first, then removes the message', (
      tester,
    ) async {
      final live = await _mount(
        tester,
        location: ChatRoutes.community(ChatRoutes.chat, _series),
        routes: (h) {
          _room(
            h,
            messages: [
              chatMessageJson(n: 1, content: 'Минийх', userId: h.accountId!),
            ],
          );
          h.on(
            'DELETE',
            'chat/messages/${messageId(1)}',
            (_) => ResponseBody.fromString('', 204),
          );
        },
      );

      await tester.longPress(find.text('Минийх'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Устгах'));
      await tester.pumpAndSettle();
      expect(find.text('Мессежийг устгах уу?'), findsOneWidget);
      expect(live.h.calls('DELETE', 'chat/messages/${messageId(1)}'), isEmpty);

      await tester.tap(find.text('Устгах'));
      await _settle(tester);

      expect(
        live.h.calls('DELETE', 'chat/messages/${messageId(1)}'),
        hasLength(1),
      );
      expect(find.text('Минийх'), findsNothing);
    });

    testWidgets('cancelling the question deletes nothing', (tester) async {
      final live = await _mount(
        tester,
        location: ChatRoutes.community(ChatRoutes.chat, _series),
        routes: (h) => _room(
          h,
          messages: [
            chatMessageJson(n: 1, content: 'Минийх', userId: h.accountId!),
          ],
        ),
      );

      await tester.longPress(find.text('Минийх'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Устгах'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Болих'));
      await _settle(tester);

      expect(live.h.calls('DELETE', 'chat/messages/${messageId(1)}'), isEmpty);
      expect(find.text('Минийх'), findsOneWidget);
    });

    testWidgets('a refused delete keeps the message and says why', (
      tester,
    ) async {
      await _mount(
        tester,
        location: ChatRoutes.community(ChatRoutes.chat, _series),
        routes: (h) {
          _room(
            h,
            messages: [
              chatMessageJson(n: 1, content: 'Минийх', userId: h.accountId!),
            ],
          );
          h.on(
            'DELETE',
            'chat/messages/${messageId(1)}',
            (_) => errorReply(403, 'Эрхгүй'),
          );
        },
      );

      await tester.longPress(find.text('Минийх'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Устгах'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Устгах'));
      await _settle(tester);

      expect(find.text('Эрхгүй'), findsOneWidget);
      expect(find.text('Минийх'), findsOneWidget);
    });
  });

  group('older messages', () {
    testWidgets('are loaded on request and the control goes at the beginning', (
      tester,
    ) async {
      final live = await _mount(
        tester,
        location: ChatRoutes.community(ChatRoutes.chat, _series),
        routes: (h) {
          h.on('GET', 'chat/series/$_series', (_) => successReply({}));
          h.on(
            'GET',
            _messages,
            (request) => request.queryParameters['cursor'] == null
                ? successReply(
                    messagesData([
                      chatMessageJson(n: 5, content: 'Сүүлийнх'),
                    ], nextCursor: 'older'),
                  )
                : successReply(
                    messagesData([
                      chatMessageJson(n: 1, content: 'Хамгийн эхний'),
                    ]),
                  ),
          );
        },
      );
      expect(find.text('Өмнөх мессежүүд'), findsOneWidget);
      expect(find.text('Хамгийн эхний'), findsNothing);

      await tester.tap(find.text('Өмнөх мессежүүд'));
      await _settle(tester);

      expect(find.text('Хамгийн эхний'), findsOneWidget);
      expect(find.text('Сүүлийнх'), findsOneWidget);
      expect(find.text('Өмнөх мессежүүд'), findsNothing);
      expect(
        live.h.calls('GET', _messages).last.queryParameters['cursor'],
        'older',
      );
    });

    // Two senders in turn, so every message has its own header and the page
    // is tall enough to scroll.
    List<Map<String, dynamic>> pageOf(Iterable<int> numbers) => [
      for (final n in numbers)
        chatMessageJson(
          n: n,
          content: 'Мессеж $n',
          userId: 'u${n % 2}',
          userName: 'Хэрэглэгч ${n % 2}',
        ),
    ];

    /// Messages [first] to 50 are the latest page; 1 to [first] - 1 are older.
    void longHistory(ApiHarness h, {int first = 11}) {
      h.on('GET', 'chat/series/$_series', (_) => successReply({}));
      h.on(
        'GET',
        _messages,
        (request) => request.queryParameters['cursor'] == null
            ? successReply(
                messagesData(pageOf(_range(first, 50)), nextCursor: 'older'),
              )
            : successReply(messagesData(pageOf(_range(1, first - 1)))),
      );
    }

    Finder messageList() => find.descendant(
      of: find.byType(ConversationBody),
      matching: find.byType(ListView),
    );

    // A long history, and one only a little taller than the screen: the second
    // has the least distance to travel, so it stays near the top the longest
    // while the room positions itself.
    for (final first in [11, 38]) {
      testWidgets(
        'a history of ${51 - first} messages does not ask for earlier ones '
        'just by opening',
        (tester) async {
          final live = await _mount(
            tester,
            location: ChatRoutes.community(ChatRoutes.chat, _series),
            routes: (h) => longHistory(h, first: first),
          );
          await tester.pump(const Duration(seconds: 1));

          // Opening scrolls to the newest message. That is the room
          // positioning itself, not the viewer asking for more.
          expect(
            live.h
                .calls('GET', _messages)
                .where((r) => r.queryParameters['cursor'] != null),
            isEmpty,
          );
          expect(find.text('Мессеж 50').hitTestable(), findsOneWidget);
        },
      );
    }

    testWidgets(
      'scrolling up to the top loads them once, and keeps the place',
      (tester) async {
        final live = await _mount(
          tester,
          location: ChatRoutes.community(ChatRoutes.chat, _series),
          routes: longHistory,
        );

        await tester.fling(messageList(), const Offset(0, 6000), 8000);
        await _settle(tester);

        final older = live.h
            .calls('GET', _messages)
            .where((r) => r.queryParameters['cursor'] != null);
        expect(older, hasLength(1));
        expect(older.single.queryParameters['cursor'], 'older');
        expect(live.repo.messages(_series), hasLength(50));
        // The reader was at message 11; the ten before it joined above and the
        // view stayed on 11 instead of jumping to the new top.
        expect(find.text('Мессеж 11').hitTestable(), findsOneWidget);
        expect(find.text('Мессеж 1').hitTestable(), findsNothing);
        expect(find.text('Өмнөх мессежүүд'), findsNothing);
      },
    );

    testWidgets('a failure is offered again rather than retried by itself', (
      tester,
    ) async {
      final live = await _mount(
        tester,
        location: ChatRoutes.community(ChatRoutes.chat, _series),
        routes: (h) {
          h.on('GET', 'chat/series/$_series', (_) => successReply({}));
          h.on(
            'GET',
            _messages,
            (request) => request.queryParameters['cursor'] == null
                ? successReply(
                    messagesData([chatMessageJson(n: 5)], nextCursor: 'older'),
                  )
                : errorReply(500, 'Алдаа'),
          );
        },
      );

      await tester.tap(find.text('Өмнөх мессежүүд'));
      await _settle(tester);

      expect(find.text('Дахин оролдох'), findsOneWidget);
      expect(live.repo.history(_series).nextCursor, 'older');
    });
  });

  group('tools', () {
    testWidgets('the room menu offers only what the API can back', (
      tester,
    ) async {
      await _mount(
        tester,
        manga: const [_room1],
        location: ChatRoutes.info(
          ChatRoutes.community(ChatRoutes.chat, _series),
        ),
        routes: (h) => _room(h),
      );
      // Opened by link: load the room so its details are known.
      expect(find.text('Серверийн манга'), findsOneWidget);
      expect(find.text('Хайх'), findsOneWidget);
      expect(find.text('Гишүүд'), findsNothing);
      expect(find.text('Медиа'), findsNothing);
      expect(find.text('Хоч нэр'), findsNothing);
      expect(find.text('Мэдэгдэл'), findsNothing);
    });

    testWidgets(
      'a person\'s profile has no message button without private chats',
      (tester) async {
        await _mount(
          tester,
          location: ChatRoutes.community(ChatRoutes.chat, _series),
          routes: (h) => _room(
            h,
            messages: [
              chatMessageJson(n: 1, userId: 'user-b', userName: 'Сарнай'),
            ],
          ),
        );

        await tester.tap(find.text('Сарнай'));
        await _settle(tester);

        expect(find.text('Мессеж бичих'), findsNothing);
        expect(tester.takeException(), isNull);
        expect(
          ProfileRoutes.location(ChatRoutes.chat, 'user-b'),
          '/chat/user/user-b',
        );
      },
    );
  });
}
