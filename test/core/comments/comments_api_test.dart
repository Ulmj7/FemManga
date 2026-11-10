import 'package:dollsmanga_mobile_app/core/comments/comment_models.dart';
import 'package:dollsmanga_mobile_app/core/comments/comments_api.dart';
import 'package:dollsmanga_mobile_app/core/network/api_failure.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/community_harness.dart';

void main() {
  const episode = CommentTarget.episode(ApiHarness.episodeA);

  Future<(ApiHarness, CommentsApi)> setUp({bool signedIn = true}) async {
    final h = ApiHarness(signedIn: signedIn);
    addTearDown(h.dispose);
    await h.start();
    return (
      h,
      CommentsApi(
        reader: h.reader,
        writer: h.writer,
        currentUserId: () => h.accountId,
      ),
    );
  }

  group('GET comments', () {
    test('sends targetType, targetId and the default limit of 20', () async {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'comments',
        (_) => successReply({'comments': [], 'nextCursor': null}),
      );

      final page = await api.list(episode);

      final request = h.calls('GET', 'comments').single;
      expect(request.queryParameters, {
        'targetType': 'EPISODE',
        'targetId': ApiHarness.episodeA,
        'limit': 20,
      });
      expect(request.queryParameters.containsKey('cursor'), isFalse);
      expect(page.items, isEmpty);
      expect(page.nextCursor, isNull);
    });

    test(
      'forwards the cursor and never exceeds the server maximum of 50',
      () async {
        final (h, api) = await setUp();
        h.on(
          'GET',
          'comments',
          (_) => successReply({'comments': [], 'nextCursor': null}),
        );

        await api.list(episode, cursor: 'abc', limit: 1000);
        await api.list(
          const CommentTarget.series(ApiHarness.seriesA),
          limit: 0,
        );

        final queries = h
            .calls('GET', 'comments')
            .map((r) => r.queryParameters);
        expect(queries.first['cursor'], 'abc');
        expect(queries.first['limit'], 50);
        expect(queries.last['limit'], 1);
        expect(queries.last['targetType'], 'SERIES');
      },
    );

    test(
      'attaches the access token when signed in so hasHearted is personal',
      () async {
        final (h, api) = await setUp();
        h.on(
          'GET',
          'comments',
          (_) => successReply({'comments': [], 'nextCursor': null}),
        );
        await api.list(episode);
        expect(
          h.bearer(h.calls('GET', 'comments').single),
          startsWith('Bearer '),
        );
      },
    );

    test('works without a token when signed out', () async {
      final (h, api) = await setUp(signedIn: false);
      h.on(
        'GET',
        'comments',
        (_) => successReply({'comments': [], 'nextCursor': null}),
      );
      await api.list(episode);
      expect(h.bearer(h.calls('GET', 'comments').single), isNull);
    });

    test(
      'parses a comment with its preview replies and reply-to details',
      () async {
        final (h, api) = await setUp();
        h.on(
          'GET',
          'comments',
          (_) => successReply({
            'comments': [
              commentJson(
                id: 'root',
                userId: 'user-a',
                avatar: 'https://img.example.test/a.png',
                reactionCount: 3,
                hasHearted: true,
                replyCount: 2,
                replies: [
                  commentJson(
                    id: 'r1',
                    parentId: 'root',
                    userId: 'user-b',
                    userName: 'Бат',
                    replyToUserId: 'user-a',
                    replyToName: 'Тест',
                  ),
                ],
              ),
            ],
            'nextCursor': 'root',
          }),
        );

        final page = await api.list(episode);

        expect(page.nextCursor, 'root');
        final root = page.items.single;
        expect(root.id, 'root');
        expect(root.authorId, 'user-a');
        expect(root.author.avatar, 'https://img.example.test/a.png');
        expect(root.reactionCount, 3);
        expect(root.hasHearted, isTrue);
        expect(root.replyCount, 2);
        expect(root.isReply, isFalse);
        final reply = root.replies.single;
        expect(reply.parentId, 'root');
        expect(reply.replyToUserId, 'user-a');
        expect(reply.replyToName, 'Тест');
        expect(reply.author.name, 'Бат');
      },
    );

    test(
      'reads only the documented fields when the server sends no extras',
      () async {
        final (h, api) = await setUp();
        h.on(
          'GET',
          'comments',
          (_) => successReply({
            'comments': [
              {
                'id': 'c1',
                'content': 'Hi',
                'targetType': 'SERIES',
                'targetId': ApiHarness.seriesA,
                'user': {'name': 'Нэр'},
                'reactionCount': 0,
                'hasHearted': false,
                'createdAt': '2026-10-23T19:04:11.509Z',
              },
            ],
            'nextCursor': '',
          }),
        );

        final page = await api.list(
          const CommentTarget.series(ApiHarness.seriesA),
        );

        expect(
          page.nextCursor,
          isNull,
          reason: 'an empty cursor ends the list',
        );
        final comment = page.items.single;
        expect(comment.replyCount, 0);
        expect(comment.isDeleted, isFalse);
        expect(comment.author.name, 'Нэр');
        expect(comment.author.avatar, isNull);
      },
    );

    test('rejects a response that is not the success envelope', () async {
      final (h, api) = await setUp();
      h.on('GET', 'comments', (_) => jsonReply([]));
      await expectLater(api.list(episode), throwsA(isA<ApiFailure>()));
    });

    test('rejects a comment without an id instead of inventing one', () async {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'comments',
        (_) => successReply({
          'comments': [
            {'content': 'x'},
          ],
          'nextCursor': null,
        }),
      );
      await expectLater(
        api.list(episode),
        throwsA(
          isA<ApiFailure>().having(
            (e) => e.message,
            'message',
            contains('уншиж'),
          ),
        ),
      );
    });
  });

  group('GET comments/{parentId}/replies', () {
    test('encodes the id and returns data.replies', () async {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'comments/a%2Fb/replies',
        (_) => successReply({
          'replies': [commentJson(id: 'r1', parentId: 'a/b')],
          'nextCursor': 'r1',
        }),
      );

      final page = await api.replies('a/b', cursor: 'r0', limit: 5);

      final request = h.calls('GET', 'comments/a%2Fb/replies').single;
      expect(request.queryParameters, {'cursor': 'r0', 'limit': 5});
      expect(page.items.single.id, 'r1');
      expect(page.nextCursor, 'r1');
    });
  });

  group('POST comments', () {
    test(
      'sends exactly content, targetType and targetId for a new comment',
      () async {
        final (h, api) = await setUp();
        h.on(
          'POST',
          'comments',
          (r) => successReply(
            commentJson(id: 'new', content: 'Шинэ'),
            status: 201,
          ),
        );

        final created = await api.create(target: episode, content: '  Шинэ  ');

        final request = h.calls('POST', 'comments').single;
        expect(request.data, {
          'content': 'Шинэ',
          'targetType': 'EPISODE',
          'targetId': ApiHarness.episodeA,
        });
        expect(h.bearer(request), startsWith('Bearer '));
        expect(created.id, 'new');
      },
    );

    test(
      'adds parentId and replyToUserId for a reply, and nothing else',
      () async {
        final (h, api) = await setUp();
        h.on(
          'POST',
          'comments',
          (r) => successReply(
            commentJson(id: 'reply', parentId: 'root'),
            status: 201,
          ),
        );

        await api.create(
          target: episode,
          content: 'Хариу',
          parentId: 'root',
          replyToUserId: 'user-b',
        );

        expect(h.calls('POST', 'comments').single.data, {
          'content': 'Хариу',
          'targetType': 'EPISODE',
          'targetId': ApiHarness.episodeA,
          'parentId': 'root',
          'replyToUserId': 'user-b',
        });
      },
    );

    test('does not call the server for blank text', () async {
      final (h, api) = await setUp();
      await expectLater(
        api.create(target: episode, content: '   '),
        throwsA(isA<ApiFailure>()),
      );
      expect(h.requests, isEmpty);
    });

    test(
      'a reply needs both parentId and replyToUserId, or nothing is sent',
      () async {
        final (h, api) = await setUp();
        h.on(
          'POST',
          'comments',
          (_) => successReply(commentJson(id: 'new'), status: 201),
        );

        await expectLater(
          api.create(target: episode, content: 'x', parentId: 'root'),
          throwsA(isA<ApiFailure>()),
        );
        await expectLater(
          api.create(target: episode, content: 'x', replyToUserId: 'user-a'),
          throwsA(isA<ApiFailure>()),
        );
        expect(h.requests, isEmpty);

        await api.create(
          target: episode,
          content: 'x',
          parentId: 'root',
          replyToUserId: 'user-a',
        );
        expect(
          h.calls('POST', 'comments').single.data,
          containsPair('parentId', 'root'),
        );
      },
    );

    test('refuses to send when nobody is signed in', () async {
      final h = ApiHarness(signedIn: false);
      addTearDown(h.dispose);
      final api = CommentsApi(
        reader: h.reader,
        writer: h.writer,
        currentUserId: () => h.accountId,
      );

      await expectLater(
        api.create(target: episode, content: 'x'),
        throwsA(isA<ApiFailure>().having((e) => e.statusCode, 'status', 401)),
      );
      expect(h.requests, isEmpty);
    });

    test('replays a 401 exactly once with the refreshed token', () async {
      final (h, api) = await setUp();
      var attempts = 0;
      h.on('POST', 'comments', (request) {
        attempts++;
        return attempts == 1
            ? errorReply(401, 'Access token хүчингүй', code: 'AUTH_REQUIRED')
            : successReply(commentJson(id: 'new'), status: 201);
      });

      final created = await api.create(target: episode, content: 'x');

      expect(created.id, 'new');
      final posts = h.calls('POST', 'comments');
      expect(posts, hasLength(2));
      expect(h.bearer(posts.first), 'Bearer access-1');
      expect(h.bearer(posts.last), 'Bearer access-2');
      expect(h.auth.calls('auth/mobile/refresh'), hasLength(1));
    });

    test('maps a 400 validation error to its server message', () async {
      final (h, api) = await setUp();
      h.on(
        'POST',
        'comments',
        (_) => errorReply(
          400,
          'Оруулсан мэдээллийг шалгана уу',
          code: 'VALIDATION_ERROR',
        ),
      );
      await expectLater(
        api.create(target: episode, content: 'x'),
        throwsA(
          isA<ApiFailure>()
              .having(
                (e) => e.message,
                'message',
                'Оруулсан мэдээллийг шалгана уу',
              )
              .having((e) => e.code, 'code', 'VALIDATION_ERROR')
              .having((e) => e.isBadRequest, 'bad request', isTrue),
        ),
      );
    });
  });

  group('PATCH and DELETE comments/{id}', () {
    test('PATCH sends only the content', () async {
      final (h, api) = await setUp();
      h.on(
        'PATCH',
        'comments/c1',
        (_) => successReply(commentJson(id: 'c1', content: 'Засав')),
      );

      final updated = await api.update('c1', ' Засав ');

      expect(h.calls('PATCH', 'comments/c1').single.data, {'content': 'Засав'});
      expect(updated.content, 'Засав');
    });

    test('DELETE accepts an empty 204 without decoding a body', () async {
      final (h, api) = await setUp();
      h.on('DELETE', 'comments/c1', (_) => jsonReply(null, status: 204));

      await api.delete('c1');

      final request = h.calls('DELETE', 'comments/c1').single;
      expect(request.data, isNull);
      expect(h.bearer(request), startsWith('Bearer '));
    });

    test('DELETE surfaces a 403 with the server wording', () async {
      final (h, api) = await setUp();
      h.on(
        'DELETE',
        'comments/c1',
        (_) => errorReply(403, 'Энэ үйлдлийг хийх эрхгүй'),
      );
      await expectLater(
        api.delete('c1'),
        throwsA(
          isA<ApiFailure>().having((e) => e.isForbidden, 'forbidden', isTrue),
        ),
      );
    });
  });

  group('POST comments/{id}/reactions/heart', () {
    test('toggles with no body and returns the confirmed state', () async {
      final (h, api) = await setUp();
      h.on(
        'POST',
        'comments/c1/reactions/heart',
        (_) => successReply({
          'commentId': 'c1',
          'targetId': ApiHarness.episodeA,
          'parentId': null,
          'reactionCount': 7,
          'hasHearted': true,
        }),
      );

      final result = await api.toggleHeart('c1');

      expect(
        h.calls('POST', 'comments/c1/reactions/heart').single.data,
        isNull,
      );
      expect(result.reactionCount, 7);
      expect(result.hasHearted, isTrue);
      expect(result.commentId, 'c1');
    });

    test('does not repeat the toggle after a server error', () async {
      final (h, api) = await setUp();
      h.on(
        'POST',
        'comments/c1/reactions/heart',
        (_) => errorReply(500, 'Серверийн алдаа'),
      );

      await expectLater(api.toggleHeart('c1'), throwsA(isA<ApiFailure>()));

      expect(h.calls('POST', 'comments/c1/reactions/heart'), hasLength(1));
    });

    test('treats a dropped connection as an unknown outcome', () async {
      final (h, api) = await setUp();
      h.on(
        'POST',
        'comments/c1/reactions/heart',
        (r) => throw connectionDrop(r),
      );

      await expectLater(
        api.toggleHeart('c1'),
        throwsA(
          isA<ApiFailure>().having(
            (e) => e.outcomeUnknown,
            'outcomeUnknown',
            isTrue,
          ),
        ),
      );
    });

    test('rejects an answer about another comment', () async {
      final (h, api) = await setUp();
      h.on(
        'POST',
        'comments/c1/reactions/heart',
        (_) => successReply({
          'commentId': 'c2',
          'reactionCount': 1,
          'hasHearted': true,
        }),
      );
      await expectLater(api.toggleHeart('c1'), throwsA(isA<ApiFailure>()));
    });

    test('rejects an answer that lacks hasHearted', () async {
      final (h, api) = await setUp();
      h.on(
        'POST',
        'comments/c1/reactions/heart',
        (_) => successReply({'commentId': 'c1', 'reactionCount': 1}),
      );
      await expectLater(api.toggleHeart('c1'), throwsA(isA<ApiFailure>()));
    });
  });

  group('rate limiting', () {
    test('reports 429 with the wait the server asked for', () async {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'comments',
        (_) => errorReply(
          429,
          'Түр хүлээнэ үү',
          headers: {
            'retry-after': ['9'],
          },
        ),
      );
      await expectLater(
        api.list(episode),
        throwsA(
          isA<ApiFailure>()
              .having((e) => e.isRateLimited, 'rate limited', isTrue)
              .having(
                (e) => e.retryAfter,
                'retryAfter',
                const Duration(seconds: 9),
              ),
        ),
      );
    });

    test('falls back to safe wording when the error has no message', () async {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'comments',
        (_) => jsonReply(<String, dynamic>{}, status: 404),
      );
      await expectLater(
        api.list(episode),
        throwsA(
          isA<ApiFailure>().having(
            (e) => e.message,
            'message',
            'Сэтгэгдэл эсвэл контент олдсонгүй.',
          ),
        ),
      );
    });
  });

  test(
    'a comment shows as typed: the server escapes < and > when it saves',
    () async {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'comments',
        (_) => successReply({
          'comments': [
            commentJson(
              id: 'c1',
              content: '1 &lt; 2 &amp;&amp; 3 &gt; 2 &lt;3',
            ),
          ],
          'nextCursor': null,
        }),
      );

      final page = await api.list(episode);

      // Only the two characters the server escapes are restored.
      expect(page.items.single.content, '1 < 2 &amp;&amp; 3 > 2 <3');
    },
  );
}
