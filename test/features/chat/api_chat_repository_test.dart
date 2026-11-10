import 'dart:async';

import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/core/network/api_failure.dart';
import 'package:dollsmanga_mobile_app/features/chat/data/api_chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/chat/data/chat_api.dart';
import 'package:dollsmanga_mobile_app/features/chat/domain/live_chat.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/chat_fixtures.dart';
import '../../helpers/community_harness.dart';

const _series = ApiHarness.seriesA;
const _messages = 'chat/series/$_series/messages';

void main() {
  late ApiHarness h;
  late ApiChatRepository repo;

  Future<void> start({bool signedIn = true}) async {
    h = ApiHarness(signedIn: signedIn);
    addTearDown(h.dispose);
    await h.start();
    repo = ApiChatRepository(
      api: ChatApi(client: h.writer, currentUserId: () => h.accountId),
      currentUserId: () => h.accountId,
    );
    addTearDown(repo.dispose);
  }

  List<String> ids() => repo.messages(_series).map((m) => m.id).toList();

  group('rooms', () {
    test('are listed in server order and open to the viewer', () async {
      await start();
      h.on(
        'GET',
        'chat/series',
        (_) => successReply([
          roomJson(id: globalRoom, title: 'Нэгдсэн', memberCount: 9),
          roomJson(),
        ]),
      );

      await repo.loadRooms();

      expect(repo.roomsStatus, ChatLoad.ready);
      expect(repo.communities().map((c) => c.id), [globalRoom, _series]);
      final global = repo.findCommunity(globalRoom)!;
      expect(global.isGlobal, isTrue);
      expect(global.memberCount, 9);
      expect(global.title, 'Нэгдсэн');
      // The server decides access: a listed room is not locked again.
      expect(repo.communities().every((c) => !c.isPremium), isTrue);
      // The catalogue names a series' room, by the room's id.
      expect(repo.findCommunity(_series)!.mangaId, _series);
    });

    test('are listed once each', () async {
      await start();
      h.on(
        'GET',
        'chat/series',
        (_) => successReply([roomJson(), roomJson(title: 'dup')]),
      );
      await repo.loadRooms();
      expect(repo.communities(), hasLength(1));
    });

    test('ensureRooms asks once however often it is called', () async {
      await start();
      h.on('GET', 'chat/series', (_) => successReply([roomJson()]));

      repo
        ..ensureRooms()
        ..ensureRooms()
        ..ensureRooms();
      await pumpEventQueue();

      expect(h.calls('GET', 'chat/series'), hasLength(1));
      expect(repo.roomsStatus, ChatLoad.ready);
    });

    test('a failed first load is reported and can be retried', () async {
      await start();
      var attempts = 0;
      h.on('GET', 'chat/series', (_) {
        attempts++;
        return attempts == 1
            ? errorReply(503, 'Чат хаалттай', code: 'CHAT_DISABLED')
            : successReply([roomJson()]);
      });

      await repo.loadRooms();
      expect(repo.roomsStatus, ChatLoad.failed);
      expect(repo.roomsError!.isUnavailable, isTrue);
      expect(repo.communities(), isEmpty);

      await repo.loadRooms();
      expect(repo.roomsStatus, ChatLoad.ready);
      expect(repo.roomsError, isNull);
      expect(repo.communities(), hasLength(1));
    });

    test(
      'a refresh that fails keeps the list and reports the failure',
      () async {
        await start();
        var attempts = 0;
        h.on('GET', 'chat/series', (_) {
          attempts++;
          return attempts == 1
              ? successReply([roomJson()])
              : errorReply(500, 'Алдаа');
        });

        await repo.loadRooms();
        await repo.loadRooms();

        expect(repo.roomsStatus, ChatLoad.ready);
        expect(repo.communities(), hasLength(1));
        expect(repo.roomsError, isNotNull);
      },
    );

    test('a refresh keeps the member count learned from a room', () async {
      await start();
      h.on('GET', 'chat/series', (_) => successReply([roomJson()]));
      h.on(
        'GET',
        'chat/series/$_series',
        (_) => successReply({'memberCount': 41}),
      );
      h.on('GET', _messages, (_) => successReply(messagesData([])));
      await repo.loadRooms();
      await repo.loadRoom(_series);
      expect(repo.findCommunity(_series)!.memberCount, 41);

      await repo.loadRooms();

      expect(repo.findCommunity(_series)!.memberCount, 41);
    });
  });

  group('a room', () {
    test('loads its details and latest messages, oldest first', () async {
      await start();
      h.on(
        'GET',
        'chat/series/$_series',
        (_) => successReply({'id': _series, 'memberCount': 321}),
      );
      // Newest first: the API does not document the order.
      h.on(
        'GET',
        _messages,
        (_) => successReply(
          messagesData([
            chatMessageJson(n: 3, userId: 'b', userName: 'Бат'),
            chatMessageJson(n: 1, userId: 'a', userName: 'Сарнай'),
            chatMessageJson(n: 2, userId: 'a', userName: 'Сарнай'),
          ], nextCursor: messageId(1)),
        ),
      );

      await repo.loadRoom(_series);

      expect(ids(), [messageId(1), messageId(2), messageId(3)]);
      expect(repo.history(_series).status, ChatLoad.ready);
      expect(repo.history(_series).hasMore, isTrue);
      expect(repo.findCommunity(_series)!.memberCount, 321);
      expect(repo.findUser('a')!.name, 'Сарнай');
      expect(repo.findUser('b')!.name, 'Бат');
      expect(repo.messages(_series).first.conversationId, _series);
    });

    test('uses the sender, text, time and the reply of each message', () async {
      await start();
      h.on('GET', 'chat/series/$_series', (_) => successReply({}));
      h.on(
        'GET',
        _messages,
        (_) => successReply(
          messagesData([
            chatMessageJson(n: 1, content: 'Анхны'),
            chatMessageJson(
              n: 2,
              content: 'Хариулт',
              replyTo: {
                'id': messageId(1),
                'content': 'Анхны',
                'user': {'id': 'user-a', 'name': 'Тест'},
              },
            ),
          ]),
        ),
      );

      await repo.loadRoom(_series);

      final reply = repo.messages(_series).last;
      expect(reply.text, 'Хариулт');
      expect(reply.senderId, 'user-a');
      expect(reply.sentAt, DateTime.utc(2026, 10, 24, 8, 2));
      expect(reply.replyToId, messageId(1));
      expect(reply.replyPreview!.text, 'Анхны');
      expect(reply.replyPreview!.senderName, 'Тест');
      expect(repo.messages(_series).first.replyPreview, isNull);
    });

    test('opens even when only the details fail', () async {
      await start();
      h.on('GET', 'chat/series/$_series', (_) => errorReply(500, 'Алдаа'));
      h.on(
        'GET',
        _messages,
        (_) => successReply(messagesData([chatMessageJson()])),
      );

      await repo.loadRoom(_series);

      expect(repo.history(_series).status, ChatLoad.ready);
      expect(repo.messages(_series), hasLength(1));
      // The room is known, with no member count rather than a wrong one.
      expect(repo.findCommunity(_series)!.memberCount, isNull);
    });

    test(
      'is created from its details when the list did not include it',
      () async {
        await start();
        h.on(
          'GET',
          'chat/series/$_series',
          (_) => successReply({
            'id': _series,
            'title': 'Гарчиг',
            'memberCount': 5,
          }),
        );
        h.on('GET', _messages, (_) => successReply(messagesData([])));

        expect(repo.findCommunity(_series), isNull);
        await repo.loadRoom(_series);

        final room = repo.findCommunity(_series)!;
        expect(room.title, 'Гарчиг');
        expect(room.memberCount, 5);
        expect(repo.communities(), isEmpty, reason: 'not part of the listing');
      },
    );

    test('that is refused holds nothing and says why', () async {
      await start();
      h.on('GET', 'chat/series/$_series', (_) => errorReply(403, 'Premium'));
      h.on('GET', _messages, (_) => errorReply(403, 'Premium'));

      await repo.loadRoom(_series);

      expect(repo.history(_series).status, ChatLoad.failed);
      expect(repo.history(_series).error!.isForbidden, isTrue);
      expect(repo.messages(_series), isEmpty);
      expect(repo.findCommunity(_series), isNull);
    });

    test('ensureRoom loads once however often it is called', () async {
      await start();
      h.on('GET', 'chat/series/$_series', (_) => successReply({}));
      h.on('GET', _messages, (_) => successReply(messagesData([])));

      repo
        ..ensureRoom(_series)
        ..ensureRoom(_series);
      await pumpEventQueue();
      repo.ensureRoom(_series);
      await pumpEventQueue();

      expect(h.calls('GET', _messages), hasLength(1));
    });

    test('a refresh that overlaps adds only what is new and keeps the older cursor', () async {
      await start();
      h.on('GET', 'chat/series/$_series', (_) => successReply({}));
      var loads = 0;
      h.on('GET', _messages, (_) {
        loads++;
        return loads == 1
            ? successReply(
                messagesData([
                  chatMessageJson(n: 2),
                  chatMessageJson(n: 3),
                ], nextCursor: 'older'),
              )
            : successReply(
                messagesData([
                  chatMessageJson(n: 3),
                  chatMessageJson(n: 4),
                ], nextCursor: 'newer-page-cursor'),
              );
      });

      await repo.loadRoom(_series);
      await repo.loadRoom(_series);

      expect(ids(), [messageId(2), messageId(3), messageId(4)]);
      expect(repo.history(_series).nextCursor, 'older');
    });

    test('a refresh drops a message the page no longer lists, and only inside its span', () async {
      await start();
      h.on('GET', 'chat/series/$_series', (_) => successReply({}));
      var loads = 0;
      h.on('GET', _messages, (_) {
        loads++;
        return loads == 1
            ? successReply(
                messagesData([
                  chatMessageJson(n: 1),
                  chatMessageJson(n: 2),
                  chatMessageJson(n: 3),
                  chatMessageJson(n: 4),
                ], nextCursor: 'older'),
              )
            : successReply(
                // 3 was deleted; 1 is older than this page reaches.
                messagesData([
                  chatMessageJson(n: 2),
                  chatMessageJson(n: 4),
                  chatMessageJson(n: 5),
                ], nextCursor: 'newer-page-cursor'),
              );
      });

      await repo.loadRoom(_series);
      await repo.loadRoom(_series);

      expect(ids(), [messageId(1), messageId(2), messageId(4), messageId(5)]);
      expect(repo.history(_series).nextCursor, 'older');
    });

    test(
      'a message sent while a refresh is in flight is not dropped by it',
      () async {
        await start();
        h.on('GET', 'chat/series/$_series', (_) => successReply({}));
        final gate = Completer<ResponseBody>();
        var loads = 0;
        h.on('GET', _messages, (_) {
          loads++;
          return loads == 1
              ? successReply(
                  messagesData([chatMessageJson(n: 1), chatMessageJson(n: 2)]),
                )
              : gate.future;
        });
        h.on(
          'POST',
          _messages,
          (_) => successReply(chatMessageJson(n: 3), status: 201),
        );
        await repo.loadRoom(_series);

        final refreshing = repo.loadRoom(_series);
        await repo.sendMessage(
          conversationId: _series,
          senderId: '',
          text: 'новый',
        );
        // The page was made before the send, so it does not list message 3.
        gate.complete(
          successReply(
            messagesData([chatMessageJson(n: 1), chatMessageJson(n: 2)]),
          ),
        );
        await refreshing;

        expect(ids(), [messageId(1), messageId(2), messageId(3)]);
      },
    );

    test(
      'a refresh with no overlap may have a gap, so it replaces the history',
      () async {
        await start();
        h.on('GET', 'chat/series/$_series', (_) => successReply({}));
        var loads = 0;
        h.on('GET', _messages, (_) {
          loads++;
          return loads == 1
              ? successReply(
                  messagesData([chatMessageJson(n: 1)], nextCursor: 'old'),
                )
              : successReply(
                  messagesData([chatMessageJson(n: 9)], nextCursor: 'fresh'),
                );
        });

        await repo.loadRoom(_series);
        await repo.loadRoom(_series);

        expect(ids(), [messageId(9)]);
        expect(repo.history(_series).nextCursor, 'fresh');
      },
    );

    test(
      'a failed refresh keeps the history and reports the failure',
      () async {
        await start();
        h.on('GET', 'chat/series/$_series', (_) => successReply({}));
        var loads = 0;
        h.on('GET', _messages, (_) {
          loads++;
          return loads == 1
              ? successReply(messagesData([chatMessageJson()]))
              : errorReply(429, 'Хэт олон');
        });

        await repo.loadRoom(_series);
        await repo.loadRoom(_series);

        expect(repo.history(_series).status, ChatLoad.ready);
        expect(repo.messages(_series), hasLength(1));
        expect(repo.history(_series).error!.isRateLimited, isTrue);

        await repo.loadRoom(_series);
        expect(repo.history(_series).error, isNotNull);
      },
    );
  });

  group('older messages', () {
    Future<void> openWithOlder({String? cursor = 'c1'}) async {
      await start();
      h.on('GET', 'chat/series/$_series', (_) => successReply({}));
      h.on(
        'GET',
        _messages,
        (request) => request.queryParameters['cursor'] == null
            ? successReply(
                messagesData([
                  chatMessageJson(n: 3),
                  chatMessageJson(n: 4),
                ], nextCursor: cursor),
              )
            : successReply(
                messagesData([chatMessageJson(n: 1), chatMessageJson(n: 2)]),
              ),
      );
      await repo.loadRoom(_series);
    }

    test('follow the cursor to the beginning and then stop', () async {
      await openWithOlder();

      await repo.loadOlder(_series);

      expect(ids(), [for (var n = 1; n <= 4; n++) messageId(n)]);
      expect(repo.history(_series).hasMore, isFalse);
      final pages = h.calls('GET', _messages);
      expect(pages.last.queryParameters['cursor'], 'c1');

      await repo.loadOlder(_series);
      expect(
        h.calls('GET', _messages),
        hasLength(2),
        reason: 'no cursor, no request',
      );
    });

    test(
      'ignore duplicates, and a page that adds nothing ends the list',
      () async {
        await start();
        h.on('GET', 'chat/series/$_series', (_) => successReply({}));
        h.on(
          'GET',
          _messages,
          (request) => successReply(
            messagesData(
              [chatMessageJson(n: 5), chatMessageJson(n: 6)],
              nextCursor: request.queryParameters['cursor'] == null
                  ? 'c1'
                  : 'c2',
            ),
          ),
        );
        await repo.loadRoom(_series);

        await repo.loadOlder(_series);

        expect(ids(), [messageId(5), messageId(6)]);
        expect(repo.history(_series).hasMore, isFalse);
      },
    );

    test('a repeated cursor ends paging instead of looping', () async {
      await start();
      h.on('GET', 'chat/series/$_series', (_) => successReply({}));
      var page = 0;
      h.on('GET', _messages, (_) {
        page++;
        return successReply(
          messagesData([chatMessageJson(n: 10 - page)], nextCursor: 'same'),
        );
      });
      await repo.loadRoom(_series);
      await repo.loadOlder(_series);

      expect(repo.history(_series).hasMore, isFalse);
    });

    test(
      'a failure is reported, keeps the cursor, and can be retried',
      () async {
        await openWithOlder();
        var fail = true;
        final original = h.routes['GET $_messages']!;
        h.on('GET', _messages, (request) {
          if (request.queryParameters['cursor'] != null && fail) {
            return errorReply(500, 'Алдаа');
          }
          return original(request);
        });

        await repo.loadOlder(_series);
        expect(repo.history(_series).olderError, isNotNull);
        expect(repo.history(_series).nextCursor, 'c1');
        expect(repo.history(_series).loadingOlder, isFalse);
        expect(ids(), hasLength(2));

        fail = false;
        await repo.loadOlder(_series);
        expect(repo.history(_series).olderError, isNull);
        expect(ids(), hasLength(4));
      },
    );

    test('are not requested twice at once', () async {
      await openWithOlder();
      final gate = Completer<ResponseBody>();
      final original = h.routes['GET $_messages']!;
      h.on('GET', _messages, (request) {
        if (request.queryParameters['cursor'] != null) return gate.future;
        return original(request);
      });

      final first = repo.loadOlder(_series);
      final second = repo.loadOlder(_series);
      expect(repo.history(_series).loadingOlder, isTrue);
      gate.complete(successReply(messagesData([chatMessageJson(n: 1)])));
      await Future.wait([first, second]);

      expect(
        h
            .calls('GET', _messages)
            .where((r) => r.queryParameters['cursor'] != null),
        hasLength(1),
      );
    });
  });

  group('sending', () {
    Future<void> openRoom() async {
      await start();
      h.on('GET', 'chat/series/$_series', (_) => successReply({}));
      h.on(
        'GET',
        _messages,
        (_) => successReply(messagesData([chatMessageJson(n: 1)])),
      );
      await repo.loadRoom(_series);
    }

    test(
      'posts, then shows the saved message in order with its author',
      () async {
        await openRoom();
        h.on(
          'POST',
          _messages,
          (_) => successReply(
            chatMessageJson(
              n: 2,
              content: 'Шинэ',
              userId: h.accountId!,
              userName: 'Би',
            ),
            status: 201,
          ),
        );

        await repo.sendMessage(
          conversationId: _series,
          senderId: 'ignored',
          text: ' Шинэ ',
        );

        expect(h.calls('POST', _messages).single.data, {'content': 'Шинэ'});
        expect(ids(), [messageId(1), messageId(2)]);
        expect(repo.messages(_series).last.senderId, h.accountId);
        expect(repo.findUser(h.accountId!)!.name, 'Би');
        expect(repo.isSending(_series), isFalse);
      },
    );

    test(
      'credits a saved message with no author to the signed-in account',
      () async {
        await openRoom();
        h.on(
          'POST',
          _messages,
          (_) => successReply({
            'id': messageId(2),
            'content': 'a',
            'createdAt': '2026-10-24T09:00:00Z',
          }, status: 201),
        );

        await repo.sendMessage(
          conversationId: _series,
          senderId: '',
          text: 'a',
        );

        expect(repo.messages(_series).last.senderId, h.accountId);
        expect(repo.canDelete(repo.messages(_series).last), isTrue);
      },
    );

    test('carries the message being answered', () async {
      await openRoom();
      h.on(
        'POST',
        _messages,
        (_) => successReply(chatMessageJson(n: 2), status: 201),
      );

      await repo.sendMessage(
        conversationId: _series,
        senderId: '',
        text: 'a',
        replyToId: messageId(1),
      );

      expect(h.calls('POST', _messages).single.data, {
        'content': 'a',
        'replyToId': messageId(1),
      });
    });

    test('a second message waits for the first to be answered', () async {
      await openRoom();
      final gate = Completer<ResponseBody>();
      h.on('POST', _messages, (_) => gate.future);

      final first = repo.sendMessage(
        conversationId: _series,
        senderId: '',
        text: 'a',
      );
      expect(repo.isSending(_series), isTrue);
      await expectLater(
        repo.sendMessage(conversationId: _series, senderId: '', text: 'b'),
        throwsA(isA<ApiFailure>()),
      );

      gate.complete(successReply(chatMessageJson(n: 2), status: 201));
      await first;

      expect(h.calls('POST', _messages), hasLength(1));
      expect(repo.isSending(_series), isFalse);
    });

    test(
      'a refusal changes nothing and does not read the room again',
      () async {
        await openRoom();
        h.on('POST', _messages, (_) => errorReply(403, 'Premium'));
        final before = h.calls('GET', _messages).length;

        await expectLater(
          repo.sendMessage(conversationId: _series, senderId: '', text: 'a'),
          throwsA(
            isA<ApiFailure>().having((e) => e.isForbidden, 'forbidden', isTrue),
          ),
        );

        expect(ids(), [messageId(1)]);
        expect(repo.isSending(_series), isFalse);
        await pumpEventQueue();
        expect(h.calls('GET', _messages), hasLength(before));
      },
    );

    test(
      'chat switched off (503) is a refusal too: nothing was saved',
      () async {
        await openRoom();
        h.on(
          'POST',
          _messages,
          (_) => errorReply(503, 'Хаалттай', code: 'CHAT_DISABLED'),
        );
        final before = h.calls('GET', _messages).length;

        await expectLater(
          repo.sendMessage(conversationId: _series, senderId: '', text: 'a'),
          throwsA(isA<ApiFailure>()),
        );
        await pumpEventQueue();

        expect(h.calls('GET', _messages), hasLength(before));
      },
    );

    test(
      'with no answer the message may exist, so the room is read again',
      () async {
        await openRoom();
        h.on('POST', _messages, (request) => throw connectionDrop(request));
        // The server did save it before the connection dropped.
        var reads = 0;
        h.on('GET', _messages, (_) {
          reads++;
          return successReply(
            messagesData([
              chatMessageJson(n: 1),
              if (reads > 0) chatMessageJson(n: 2, content: 'saved'),
            ]),
          );
        });

        await expectLater(
          repo.sendMessage(
            conversationId: _series,
            senderId: '',
            text: 'saved',
          ),
          throwsA(
            isA<ApiFailure>().having(
              (e) => sendMayHaveSucceeded(e),
              'may have',
              isTrue,
            ),
          ),
        );
        await pumpEventQueue();

        expect(
          h.calls('POST', _messages),
          hasLength(1),
          reason: 'never repeated',
        );
        expect(ids(), [messageId(1), messageId(2)]);
      },
    );
  });

  group('deleting', () {
    Future<void> openRoom() async {
      await start();
      h.on('GET', 'chat/series/$_series', (_) => successReply({}));
      h.on(
        'GET',
        _messages,
        (_) => successReply(
          messagesData([
            chatMessageJson(n: 1, userId: h.accountId!),
            chatMessageJson(n: 2, userId: 'someone'),
          ]),
        ),
      );
      await repo.loadRoom(_series);
    }

    test('is offered for the viewer\'s own messages only', () async {
      await openRoom();
      final [mine, theirs] = repo.messages(_series);
      expect(repo.canDelete(mine), isTrue);
      expect(repo.canDelete(theirs), isFalse);
    });

    test('removes the message once the server has', () async {
      await openRoom();
      h.on(
        'DELETE',
        'chat/messages/${messageId(1)}',
        (_) => ResponseBody.fromString('', 204),
      );

      await repo.deleteMessage(repo.messages(_series).first);

      expect(ids(), [messageId(2)]);
    });

    test(
      'a delete that got no answer reads the room again to see if it went',
      () async {
        await start();
        h.on('GET', 'chat/series/$_series', (_) => successReply({}));
        var gone = false;
        h.on(
          'GET',
          _messages,
          (_) => successReply(
            messagesData([
              chatMessageJson(n: 1),
              if (!gone) chatMessageJson(n: 2),
              chatMessageJson(n: 3),
            ]),
          ),
        );
        h.on('DELETE', 'chat/messages/${messageId(2)}', (request) {
          gone = true;
          throw connectionDrop(request);
        });
        await repo.loadRoom(_series);
        final doomed = repo
            .messages(_series)
            .firstWhere((m) => m.id == messageId(2));

        await expectLater(
          repo.deleteMessage(doomed),
          throwsA(isA<ApiFailure>()),
        );
        await pumpEventQueue();

        expect(ids(), [messageId(1), messageId(3)]);
      },
    );

    test('treats a message the server no longer has as deleted', () async {
      await openRoom();
      h.on(
        'DELETE',
        'chat/messages/${messageId(1)}',
        (_) => errorReply(404, 'Олдсонгүй'),
      );

      await repo.deleteMessage(repo.messages(_series).first);

      expect(ids(), [messageId(2)]);
    });

    test('keeps the message and reports any other failure', () async {
      await openRoom();
      h.on(
        'DELETE',
        'chat/messages/${messageId(1)}',
        (_) => errorReply(403, 'Эрхгүй'),
      );

      await expectLater(
        repo.deleteMessage(repo.messages(_series).first),
        throwsA(
          isA<ApiFailure>().having((e) => e.isForbidden, 'forbidden', isTrue),
        ),
      );

      expect(ids(), [messageId(1), messageId(2)]);
    });
  });

  group('the account', () {
    test(
      'a different account sees none of the previous account\'s chat',
      () async {
        await start();
        h.on('GET', 'chat/series', (_) => successReply([roomJson()]));
        h.on('GET', 'chat/series/$_series', (_) => successReply({}));
        h.on(
          'GET',
          _messages,
          (_) => successReply(messagesData([chatMessageJson()])),
        );
        repo.bindUser(h.accountId);
        await repo.loadRooms();
        await repo.loadRoom(_series);
        expect(repo.communities(), isNotEmpty);

        repo.bindUser('another-account');

        expect(repo.roomsStatus, ChatLoad.idle);
        expect(repo.communities(), isEmpty);
        expect(repo.messages(_series), isEmpty);
        expect(repo.users(), isEmpty);
        expect(repo.history(_series).status, ChatLoad.idle);
      },
    );

    test('binding the same account again keeps what is loaded', () async {
      await start();
      h.on('GET', 'chat/series', (_) => successReply([roomJson()]));
      repo.bindUser(h.accountId);
      await repo.loadRooms();

      repo.bindUser(h.accountId);

      expect(repo.communities(), hasLength(1));
    });

    test('an answer that arrives after a sign-out is dropped', () async {
      await start();
      final gate = Completer<ResponseBody>();
      h.on('GET', 'chat/series', (_) => gate.future);
      repo.bindUser(h.accountId);

      final loading = repo.loadRooms();
      repo.bindUser(null);
      gate.complete(successReply([roomJson()]));
      await loading;

      expect(repo.communities(), isEmpty);
      expect(repo.roomsStatus, ChatLoad.idle);
    });

    test(
      'a room page that arrives after an account change is dropped',
      () async {
        await start();
        final gate = Completer<ResponseBody>();
        h.on('GET', 'chat/series/$_series', (_) => successReply({}));
        h.on('GET', _messages, (_) => gate.future);
        repo.bindUser(h.accountId);

        final loading = repo.loadRoom(_series);
        repo.bindUser('another-account');
        gate.complete(successReply(messagesData([chatMessageJson()])));
        await loading;

        expect(repo.messages(_series), isEmpty);
        expect(repo.history(_series).status, ChatLoad.idle);
      },
    );

    test(
      'a sent message that is saved after an account change is not shown',
      () async {
        await start();
        h.on('GET', 'chat/series/$_series', (_) => successReply({}));
        h.on('GET', _messages, (_) => successReply(messagesData([])));
        repo.bindUser(h.accountId);
        await repo.loadRoom(_series);
        final gate = Completer<ResponseBody>();
        h.on('POST', _messages, (_) => gate.future);

        final sending = repo.sendMessage(
          conversationId: _series,
          senderId: '',
          text: 'a',
        );
        repo.bindUser('another-account');
        gate.complete(successReply(chatMessageJson(), status: 201));
        await sending;

        expect(repo.messages(_series), isEmpty);
        expect(repo.isSending(_series), isFalse);
      },
    );

    test('signed out, there is no current user', () async {
      await start(signedIn: false);
      expect(repo.currentUserId, isEmpty);
    });
  });

  group('what the API does not have', () {
    test('no groups, no roster beyond who has spoken, no reactions', () async {
      await start();
      expect(repo.supportsGroups, isFalse);
      expect(repo.conversations(), isEmpty);
      expect(repo.findConversation('x'), isNull);
      await expectLater(
        repo.ensureGroup(memberIds: ['a', 'b'], title: 'x'),
        throwsA(isA<ApiFailure>()),
      );

      h.on('GET', 'chat/series/$_series', (_) => successReply({}));
      h.on(
        'GET',
        _messages,
        (_) => successReply(messagesData([chatMessageJson()])),
      );
      await repo.loadRoom(_series);
      final message = repo.messages(_series).single;
      repo.updateMessage(
        message.copyWith(
          reactions: {
            '👍': {'a'},
          },
        ),
      );
      expect(repo.messages(_series).single.reactions, isEmpty);
    });
  });

  test('listeners hear about every change', () async {
    await start();
    h.on('GET', 'chat/series', (_) => successReply([roomJson()]));
    var heard = 0;
    repo.addListener(() => heard++);

    await repo.loadRooms();

    expect(heard, greaterThanOrEqualTo(2), reason: 'loading, then ready');
  });
}
