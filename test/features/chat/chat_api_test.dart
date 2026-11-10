import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/core/network/api_failure.dart';
import 'package:dollsmanga_mobile_app/features/chat/data/chat_api.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/chat_fixtures.dart';
import '../../helpers/community_harness.dart';

final _web = Uri.parse('https://web.example.test');

void main() {
  Future<(ApiHarness, ChatApi)> setUp({
    Uri? webOrigin,
    bool signedIn = true,
  }) async {
    final h = ApiHarness(signedIn: signedIn);
    addTearDown(h.dispose);
    await h.start();
    return (
      h,
      ChatApi(
        client: h.writer,
        webOrigin: webOrigin,
        currentUserId: () => h.accountId,
      ),
    );
  }

  group('GET /chat/series', () {
    test('lists rooms with the bearer token', () async {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'chat/series',
        (_) => successReply([
          roomJson(id: globalRoom, title: 'Нэгдсэн', memberCount: 12),
          roomJson(title: 'Серверийн манга'),
        ]),
      );

      final rooms = await api.rooms();

      expect(rooms.map((r) => r.id), [globalRoom, ApiHarness.seriesA]);
      expect(rooms.first.title, 'Нэгдсэн');
      expect(rooms.first.memberCount, 12);
      expect(rooms.last.memberCount, isNull);
      expect(
        h.bearer(h.calls('GET', 'chat/series').single),
        startsWith('Bearer '),
      );
    });

    test('joins a relative thumbnail to the web origin, not the API', () async {
      final (h, api) = await setUp(webOrigin: _web);
      h.on(
        'GET',
        'chat/series',
        (_) => successReply([roomJson(thumbnail: '/images/rooms/a.png')]),
      );

      final rooms = await api.rooms();

      expect(
        rooms.single.thumbnailUrl,
        'https://web.example.test/images/rooms/a.png',
      );
      // The API origin is https://example.test/api; it must never be used.
      expect(rooms.single.thumbnailUrl, isNot(contains('example.test/api')));
    });

    test(
      'leaves a relative thumbnail out when no web origin is known',
      () async {
        final (h, api) = await setUp();
        h.on(
          'GET',
          'chat/series',
          (_) => successReply([roomJson(thumbnail: '/images/rooms/a.png')]),
        );

        expect((await api.rooms()).single.thumbnailUrl, isNull);
      },
    );

    test('keeps absolute thumbnails and drops anything it cannot trust', () {
      expect(
        resolveChatThumbnail('https://img.example.test/a.png', null),
        'https://img.example.test/a.png',
      );
      expect(resolveChatThumbnail('//img.example.test/a.png', _web), isNull);
      expect(resolveChatThumbnail('images/a.png', _web), isNull);
      expect(resolveChatThumbnail('javascript:alert(1)', _web), isNull);
      expect(resolveChatThumbnail('file:///etc/passwd', _web), isNull);
      expect(resolveChatThumbnail('   ', _web), isNull);
      expect(resolveChatThumbnail(null, _web), isNull);
    });

    test('reads a name when the server sends one, and only then', () async {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'chat/series',
        (_) => successReply([
          {'id': 'a', 'name': 'Нэр'},
          {'id': 'b'},
        ]),
      );

      final rooms = await api.rooms();
      expect(rooms.first.title, 'Нэр');
      expect(rooms.last.title, isNull);
    });

    test('rejects a body that is not the documented envelope', () async {
      final (h, api) = await setUp();
      h.on('GET', 'chat/series', (_) => jsonReply([roomJson()]));
      await expectLater(api.rooms(), throwsA(isA<ApiFailure>()));

      h.on('GET', 'chat/series', (_) => successReply({'rooms': []}));
      await expectLater(api.rooms(), throwsA(isA<ApiFailure>()));
    });

    test('rejects a room without an id', () async {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'chat/series',
        (_) => successReply([
          {'title': 'x'},
        ]),
      );
      await expectLater(api.rooms(), throwsA(isA<ApiFailure>()));
    });
  });

  group('GET /chat/series/{id}', () {
    test('reads the member count of the unified room', () async {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'chat/series/global',
        (_) => successReply({'id': 'global', 'memberCount': 4207}),
      );

      final room = await api.room(globalRoom);

      expect(room.id, 'global');
      expect(room.memberCount, 4207);
    });

    test(
      'stays the room that was asked for when the body names another id',
      () async {
        final (h, api) = await setUp();
        h.on(
          'GET',
          'chat/series/global',
          (_) => successReply({
            'id': 'room-7',
            'title': 'Нэгдсэн',
            'memberCount': 3,
          }),
        );

        final room = await api.room(globalRoom);

        expect(room.id, 'global');
        expect((room.title, room.memberCount), ('Нэгдсэн', 3));
      },
    );

    test('falls back to the requested id when the body omits it', () async {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'chat/series/${ApiHarness.seriesA}',
        (_) => successReply({'memberCount': 3}),
      );
      expect((await api.room(ApiHarness.seriesA)).id, ApiHarness.seriesA);
    });

    test('encodes the id and refuses an empty one without a request', () async {
      final (h, api) = await setUp();
      h.on('GET', 'chat/series/a%2Fb', (_) => successReply({'id': 'a/b'}));
      await api.room('a/b');
      expect(h.calls('GET', 'chat/series/a%2Fb'), hasLength(1));

      h.requests.clear();
      await expectLater(api.room('  '), throwsA(isA<ApiFailure>()));
      expect(h.requests, isEmpty);
    });
  });

  group('GET /chat/series/{id}/messages', () {
    test(
      'asks for the first page with no cursor and the server default',
      () async {
        final (h, api) = await setUp();
        h.on(
          'GET',
          'chat/series/global/messages',
          (_) => successReply(messagesData([chatMessageJson()])),
        );

        final page = await api.messages(globalRoom);

        final request = h.calls('GET', 'chat/series/global/messages').single;
        expect(request.queryParameters, isEmpty);
        expect(page.items.single.content, 'Сайн уу');
        expect(page.nextCursor, isNull);
      },
    );

    test('forwards the cursor and keeps the page size within bounds', () async {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'chat/series/global/messages',
        (_) => successReply(messagesData([])),
      );

      await api.messages(globalRoom, cursor: messageId(9), limit: 1000);
      await api.messages(globalRoom, limit: 0);

      final queries = h
          .calls('GET', 'chat/series/global/messages')
          .map((r) => r.queryParameters)
          .toList();
      expect(queries.first, {'cursor': messageId(9), 'limit': 50});
      expect(queries.last, {'limit': 1});
    });

    test(
      'parses author, reply and an empty-string cursor as the end',
      () async {
        final (h, api) = await setUp();
        h.on(
          'GET',
          'chat/series/global/messages',
          (_) => successReply(
            messagesData([
              chatMessageJson(
                n: 2,
                userId: 'u2',
                userName: 'Бат',
                avatar: 'https://img.example.test/u.png',
                replyTo: {
                  'id': messageId(1),
                  'content': 'Эхний',
                  'user': {'id': 'u1', 'name': 'Сарнай'},
                },
              ),
            ], nextCursor: ''),
          ),
        );

        final page = await api.messages(globalRoom);

        final message = page.items.single;
        expect(message.id, messageId(2));
        expect(message.authorId, 'u2');
        expect(message.authorName, 'Бат');
        expect(message.authorAvatar, 'https://img.example.test/u.png');
        expect(message.replyToId, messageId(1));
        expect(message.replyText, 'Эхний');
        expect(message.replyName, 'Сарнай');
        expect(page.nextCursor, isNull);
      },
    );

    test('degrades gracefully when user and replyTo are missing', () async {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'chat/series/global/messages',
        (_) => successReply(
          messagesData([
            {
              'id': messageId(1),
              'content': 'x',
              'createdAt': '2026-10-24T08:00:00Z',
            },
          ]),
        ),
      );

      final message = (await api.messages(globalRoom)).items.single;
      expect(message.authorId, isEmpty);
      expect(message.authorName, 'Хэрэглэгч');
      expect(message.replyToId, isNull);
    });

    test('never trusts a non-web avatar', () async {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'chat/series/global/messages',
        (_) => successReply(
          messagesData([chatMessageJson(avatar: '/data/user/0/secret.png')]),
        ),
      );
      expect(
        (await api.messages(globalRoom)).items.single.authorAvatar,
        isNull,
      );
    });

    test(
      'rejects a message without id or date, and a non-text cursor',
      () async {
        final (h, api) = await setUp();
        h.on(
          'GET',
          'chat/series/global/messages',
          (_) => successReply(
            messagesData([
              {'content': 'x', 'createdAt': '2026-10-24T08:00:00Z'},
            ]),
          ),
        );
        await expectLater(api.messages(globalRoom), throwsA(isA<ApiFailure>()));

        h.on(
          'GET',
          'chat/series/global/messages',
          (_) => successReply(
            messagesData([
              {'id': messageId(1), 'content': 'x'},
            ]),
          ),
        );
        await expectLater(api.messages(globalRoom), throwsA(isA<ApiFailure>()));

        h.on(
          'GET',
          'chat/series/global/messages',
          (_) => successReply({'messages': [], 'nextCursor': 5}),
        );
        await expectLater(api.messages(globalRoom), throwsA(isA<ApiFailure>()));
      },
    );
  });

  group('POST /chat/series/{id}/messages', () {
    test('sends trimmed content and returns the saved message', () async {
      final (h, api) = await setUp();
      h.on(
        'POST',
        'chat/series/global/messages',
        (_) => successReply(
          chatMessageJson(n: 7, content: 'Сайн уу!'),
          status: 201,
        ),
      );

      final saved = await api.send(globalRoom, content: '  Сайн уу!  ');

      final request = h.calls('POST', 'chat/series/global/messages').single;
      expect(request.data, {'content': 'Сайн уу!'});
      expect(saved.id, messageId(7));
    });

    test('sends replyToId only when answering', () async {
      final (h, api) = await setUp();
      h.on(
        'POST',
        'chat/series/global/messages',
        (_) => successReply(chatMessageJson(n: 8), status: 201),
      );

      await api.send(globalRoom, content: 'a', replyToId: messageId(3));

      expect(h.calls('POST', 'chat/series/global/messages').single.data, {
        'content': 'a',
        'replyToId': messageId(3),
      });
    });

    test('refuses invalid content or reply ids without a request', () async {
      final (h, api) = await setUp();
      for (final content in ['', '   ', 'x' * 501]) {
        await expectLater(
          api.send(globalRoom, content: content),
          throwsA(isA<ApiFailure>()),
        );
      }
      await expectLater(
        api.send(globalRoom, content: 'a', replyToId: 'not-a-uuid'),
        throwsA(isA<ApiFailure>().having((e) => e.statusCode, 'status', 400)),
      );
      expect(h.requests, isEmpty);
    });

    test('accepts exactly 500 characters', () async {
      final (h, api) = await setUp();
      h.on(
        'POST',
        'chat/series/global/messages',
        (_) => successReply(chatMessageJson(), status: 201),
      );
      await api.send(globalRoom, content: 'x' * 500);
      expect(h.calls('POST', 'chat/series/global/messages'), hasLength(1));
    });

    test('is never repeated on a server error or a lost connection', () async {
      final (h, api) = await setUp();
      h.on(
        'POST',
        'chat/series/global/messages',
        (_) => errorReply(500, 'Алдаа'),
      );
      await expectLater(
        api.send(globalRoom, content: 'a'),
        throwsA(isA<ApiFailure>()),
      );
      h.on(
        'POST',
        'chat/series/global/messages',
        (r) => throw connectionDrop(r),
      );
      await expectLater(
        api.send(globalRoom, content: 'a'),
        throwsA(isA<ApiFailure>()),
      );

      // A repeated POST could create a second message: exactly one per call.
      expect(h.calls('POST', 'chat/series/global/messages'), hasLength(2));
    });

    test(
      'replays a 401 once with the refreshed token, as documented',
      () async {
        final (h, api) = await setUp();
        var attempts = 0;
        h.on('POST', 'chat/series/global/messages', (_) {
          attempts++;
          return attempts == 1
              ? errorReply(401, 'Access token хүчингүй', code: 'AUTH_REQUIRED')
              : successReply(chatMessageJson(), status: 201);
        });

        await api.send(globalRoom, content: 'a');

        final posts = h.calls('POST', 'chat/series/global/messages');
        expect(posts, hasLength(2));
        expect(h.bearer(posts.first), 'Bearer access-1');
        expect(h.bearer(posts.last), 'Bearer access-2');
      },
    );
  });

  group('DELETE /chat/messages/{id}', () {
    test('succeeds on 204 without reading a body', () async {
      final (h, api) = await setUp();
      h.on(
        'DELETE',
        'chat/messages/${messageId(4)}',
        (_) => ResponseBody.fromString('', 204),
      );

      await api.deleteMessage(messageId(4));

      expect(h.calls('DELETE', 'chat/messages/${messageId(4)}'), hasLength(1));
    });

    test('refuses an id that is not a UUID without a request', () async {
      final (h, api) = await setUp();
      await expectLater(
        api.deleteMessage('../series'),
        throwsA(isA<ApiFailure>().having((e) => e.statusCode, 'status', 400)),
      );
      expect(h.requests, isEmpty);
    });
  });

  group('errors', () {
    test(
      '403 shows the server message, else the Premium/staff wording',
      () async {
        final (h, api) = await setUp();
        h.on('GET', 'chat/series', (_) => errorReply(403, 'Зөвхөн Premium'));
        await expectLater(
          api.rooms(),
          throwsA(
            isA<ApiFailure>()
                .having((e) => e.message, 'message', 'Зөвхөн Premium')
                .having((e) => e.isForbidden, 'forbidden', isTrue),
          ),
        );

        h.on('GET', 'chat/series', (_) => jsonReply({}, status: 403));
        await expectLater(
          api.rooms(),
          throwsA(
            isA<ApiFailure>().having(
              (e) => e.message,
              'message',
              ApiMessages.chat.forbidden,
            ),
          ),
        );
      },
    );

    test('503 CHAT_DISABLED is reported as unavailable', () async {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'chat/series/global/messages',
        (_) => errorReply(503, 'Чат хаалттай', code: 'CHAT_DISABLED'),
      );
      await expectLater(
        api.messages(globalRoom),
        throwsA(
          isA<ApiFailure>()
              .having((e) => e.isUnavailable, 'unavailable', isTrue)
              .having((e) => e.code, 'code', 'CHAT_DISABLED'),
        ),
      );
    });

    test('503 without a message uses the chat-closed wording', () async {
      final (h, api) = await setUp();
      h.on('GET', 'chat/series', (_) => jsonReply({}, status: 503));
      await expectLater(
        api.rooms(),
        throwsA(
          isA<ApiFailure>().having(
            (e) => e.message,
            'message',
            ApiMessages.chat.unavailable,
          ),
        ),
      );
    });

    test('404 and 429 keep their meaning, and Retry-After is read', () async {
      final (h, api) = await setUp();
      h.on('GET', 'chat/series/nope', (_) => errorReply(404, 'Өрөө олдсонгүй'));
      await expectLater(
        api.room('nope'),
        throwsA(
          isA<ApiFailure>().having((e) => e.isNotFound, 'not found', isTrue),
        ),
      );

      h.on(
        'GET',
        'chat/series',
        (_) => errorReply(
          429,
          'Хэт олон',
          headers: {
            'retry-after': ['7'],
          },
        ),
      );
      await expectLater(
        api.rooms(),
        throwsA(
          isA<ApiFailure>()
              .having((e) => e.isRateLimited, 'rate limited', isTrue)
              .having(
                (e) => e.retryAfter,
                'retryAfter',
                const Duration(seconds: 7),
              ),
        ),
      );
    });

    test('reads the real 401 body, which carries no status field', () async {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'chat/series',
        (_) => jsonReply({
          'message': 'Нэвтрэх шаардлагатай',
          'code': 'AUTH_REQUIRED',
        }, status: 401),
      );
      // The refreshed token is rejected too, so the failure reaches the caller.
      await expectLater(
        api.rooms(),
        throwsA(
          isA<ApiFailure>()
              .having((e) => e.message, 'message', 'Нэвтрэх шаардлагатай')
              .having((e) => e.code, 'code', 'AUTH_REQUIRED')
              .having((e) => e.isUnauthorized, 'unauthorized', isTrue),
        ),
      );
    });

    test('a request is bound to the account it was made for', () async {
      final h = ApiHarness();
      addTearDown(h.dispose);
      await h.start();
      final api = ChatApi(
        client: h.writer,
        currentUserId: () => 'someone-else',
      );

      await expectLater(
        api.rooms(),
        throwsA(isA<ApiFailure>().having((e) => e.statusCode, 'status', 401)),
      );
      expect(h.requests, isEmpty);
    });

    test('nobody signed in: refused before any request', () async {
      final h = ApiHarness(signedIn: false);
      addTearDown(h.dispose);
      final api = ChatApi(client: h.writer, currentUserId: () => h.accountId);
      await expectLater(
        api.send(globalRoom, content: 'a'),
        throwsA(isA<ApiFailure>().having((e) => e.statusCode, 'status', 401)),
      );
      expect(h.requests, isEmpty);
    });
  });

  group('messages as the server writes them', () {
    test('names the author of a quoted message from userName, and shows text as typed', () async {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'chat/series/global/messages',
        (_) => successReply(
          messagesData([
            chatMessageJson(
              n: 2,
              content: 'Би &lt;3 чамд',
              replyTo: {
                'id': messageId(1),
                'content': 'a &gt; b',
                'userName': 'Сарнай',
              },
            ),
          ]),
        ),
      );

      final message = (await api.messages(globalRoom)).items.single;

      expect(message.replyName, 'Сарнай');
      expect(message.replyText, 'a > b');
      expect(message.content, 'Би <3 чамд');
    });
  });
}
