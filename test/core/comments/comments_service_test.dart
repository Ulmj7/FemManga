import 'dart:async';

import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/core/comments/comment_models.dart';
import 'package:dollsmanga_mobile_app/core/comments/comments_api.dart';
import 'package:dollsmanga_mobile_app/core/comments/comments_service.dart';
import 'package:dollsmanga_mobile_app/core/network/api_failure.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/community_harness.dart';

void main() {
  const episode = CommentTarget.episode(ApiHarness.episodeA);
  const me = 'user-me';

  late ApiHarness h;
  late CommentsService service;
  late DateTime clock;

  Future<void> boot({String user = me}) async {
    h = ApiHarness();
    clock = DateTime.utc(2026, 10, 24, 12);
    await h.start();
    service = CommentsService(
      api: CommentsApi(
        reader: h.reader,
        writer: h.writer,
        currentUserId: () => h.accountId,
      ),
      currentUserId: () => user,
      now: () => clock,
    );
    addTearDown(() {
      service.dispose();
      h.dispose();
    });
  }

  ResponseBody page(List<Map<String, dynamic>> items, [String? next]) =>
      successReply({'comments': items, 'nextCursor': next});

  ResponseBody repliesPage(List<Map<String, dynamic>> items, [String? next]) =>
      successReply({'replies': items, 'nextCursor': next});

  Map<String, dynamic> c(
    String id, {
    String user = 'user-a',
    int hearts = 0,
    bool hearted = false,
    int? replies,
    List<Map<String, dynamic>>? preview,
  }) => commentJson(
    id: id,
    content: 'text $id',
    userId: user,
    reactionCount: hearts,
    hasHearted: hearted,
    replyCount: replies,
    replies: preview,
  );

  group('listing and pagination', () {
    test('loads page one, then follows nextCursor until it is null', () async {
      await boot();
      h.on('GET', 'comments', (r) {
        return r.queryParameters['cursor'] == 'c2'
            ? page([c('c3')])
            : page([c('c1'), c('c2')], 'c2');
      });

      await service.load(episode);
      var thread = service.thread(episode);
      expect(thread.status, CommentLoad.ready);
      expect(thread.comments.map((e) => e.id), ['c1', 'c2']);
      expect(thread.hasMore, isTrue);

      await service.loadMore(episode);
      thread = service.thread(episode);
      expect(thread.comments.map((e) => e.id), ['c1', 'c2', 'c3']);
      expect(thread.hasMore, isFalse);

      await service.loadMore(episode);
      expect(
        h.calls('GET', 'comments'),
        hasLength(2),
        reason: 'a null cursor ends paging',
      );
    });

    test('drops duplicates and stops when a page adds nothing new', () async {
      await boot();
      h.on('GET', 'comments', (r) => page([c('c1')], 'c1'));

      await service.load(episode);
      await service.loadMore(episode);

      final thread = service.thread(episode);
      expect(thread.comments.map((e) => e.id), ['c1']);
      expect(
        thread.hasMore,
        isFalse,
        reason: 'a repeating cursor must not page forever',
      );
    });

    test('a failed first load is reported and can be retried', () async {
      await boot();
      h.on('GET', 'comments', (_) => errorReply(429, 'Түр хүлээнэ үү.'));
      await service.load(episode);
      expect(service.thread(episode).status, CommentLoad.failed);
      expect(service.thread(episode).error!.message, 'Түр хүлээнэ үү.');

      h.on('GET', 'comments', (_) => page([c('c1')]));
      await service.load(episode);
      expect(service.thread(episode).status, CommentLoad.ready);
      expect(service.thread(episode).error, isNull);
    });

    test('a failed next page keeps the list and can be retried', () async {
      await boot();
      h.on(
        'GET',
        'comments',
        (r) => r.queryParameters['cursor'] == null
            ? page([c('c1')], 'c1')
            : errorReply(500, 'Алдаа'),
      );
      await service.load(episode);
      await service.loadMore(episode);

      var thread = service.thread(episode);
      expect(thread.comments, hasLength(1));
      expect(thread.moreError, isNotNull);
      expect(thread.hasMore, isTrue);

      h.on('GET', 'comments', (_) => page([c('c2')]));
      await service.loadMore(episode);
      thread = service.thread(episode);
      expect(thread.comments.map((e) => e.id), ['c1', 'c2']);
      expect(thread.moreError, isNull);
    });

    test(
      'a page requested before a refresh cannot overwrite the refreshed list',
      () async {
        await boot();
        final slow = Completer<ResponseBody>();
        var first = true;
        h.on('GET', 'comments', (r) {
          if (r.queryParameters['cursor'] != null) return slow.future;
          if (first) {
            first = false;
            return page([c('c1')], 'c1');
          }
          return page([c('fresh')]);
        });
        await service.load(episode);
        final loadingMore = service.loadMore(episode);
        await service.load(episode, silent: true);

        slow.complete(page([c('late')]));
        await loadingMore;

        final thread = service.thread(episode);
        expect(thread.comments.map((e) => e.id), ['fresh']);
        expect(thread.loadingMore, isFalse);
      },
    );

    test(
      'a response that arrives after the account changed is discarded',
      () async {
        await boot();
        final slow = Completer<ResponseBody>();
        h.on('GET', 'comments', (_) => slow.future);
        final loading = service.load(episode);

        service.bindUser('someone-else');
        slow.complete(page([c('old-account')]));
        await loading;

        expect(
          service.peek(episode),
          isNull,
          reason: 'the old threads were cleared',
        );
        expect(service.thread(episode).comments, isEmpty);
      },
    );

    test(
      'ensureLoaded loads once and reloads silently only after it goes stale',
      () async {
        await boot();
        h.on('GET', 'comments', (_) => page([c('c1')]));

        service.ensureLoaded(episode);
        service.ensureLoaded(episode);
        await pumpEventQueue();
        expect(h.calls('GET', 'comments'), hasLength(1));

        service.ensureLoaded(episode);
        await pumpEventQueue();
        expect(h.calls('GET', 'comments'), hasLength(1), reason: 'still fresh');

        clock = clock.add(const Duration(minutes: 3));
        service.ensureLoaded(episode);
        await pumpEventQueue();
        expect(h.calls('GET', 'comments'), hasLength(2));
        expect(service.thread(episode).status, CommentLoad.ready);
      },
    );
  });

  group('writing', () {
    test('a new comment appears first and is not added twice', () async {
      await boot();
      h.on('GET', 'comments', (_) => page([c('old')]));
      h.on(
        'POST',
        'comments',
        (_) => successReply(c('new', user: me), status: 201),
      );
      await service.load(episode);

      await service.post(episode, 'Шинэ');

      expect(service.thread(episode).comments.map((e) => e.id), ['new', 'old']);
      await service.load(episode, silent: true);
      expect(service.thread(episode).comments.map((e) => e.id), [
        'old',
      ], reason: 'the refreshed server list wins');
    });

    test(
      'a post that got no answer refreshes the list to show if it saved',
      () async {
        await boot();
        var saved = false;
        h.on(
          'GET',
          'comments',
          (_) => page([if (saved) c('new', user: me), c('old')]),
        );
        h.on('POST', 'comments', (request) {
          saved = true;
          throw connectionDrop(request);
        });
        await service.load(episode);

        await expectLater(
          service.post(episode, 'Шинэ'),
          throwsA(isA<ApiFailure>()),
        );
        for (var i = 0; i < 20; i++) {
          await Future<void>.delayed(Duration.zero);
        }

        expect(service.thread(episode).comments.map((e) => e.id), [
          'new',
          'old',
        ]);
      },
    );

    test('an edit that changes nothing sends nothing', () async {
      await boot();
      h.on('GET', 'comments', (_) => page([c('root', user: me)]));
      await service.load(episode);
      final root = service.find(episode, 'root')!;

      final same = await service.edit(episode, root, '  ${root.content} ');

      expect(same.id, 'root');
      expect(h.calls('PATCH', 'comments/root'), isEmpty);
    });

    test(
      'an edit that got no answer refreshes the list to show if it saved',
      () async {
        await boot();
        var saved = false;
        h.on(
          'GET',
          'comments',
          (_) => page([
            commentJson(
              id: 'root',
              content: saved ? 'Засав' : 'text root',
              userId: me,
            ),
          ]),
        );
        h.on('PATCH', 'comments/root', (request) {
          saved = true;
          throw connectionDrop(request);
        });
        await service.load(episode);

        await expectLater(
          service.edit(episode, service.find(episode, 'root')!, 'Засав'),
          throwsA(isA<ApiFailure>()),
        );
        for (var i = 0; i < 20; i++) {
          await Future<void>.delayed(Duration.zero);
        }

        expect(service.find(episode, 'root')!.content, 'Засав');
      },
    );

    test('a refusal, which saved nothing, does not refresh', () async {
      await boot();
      h.on('GET', 'comments', (_) => page([c('old')]));
      h.on('POST', 'comments', (_) => errorReply(429, 'Хэт олон хүсэлт'));
      await service.load(episode);

      await expectLater(
        service.post(episode, 'Шинэ'),
        throwsA(isA<ApiFailure>()),
      );
      await Future<void>.delayed(Duration.zero);

      expect(h.calls('GET', 'comments'), hasLength(1));
    });

    test('a reply to an author with no id is not sent', () async {
      await boot();
      final nobody = ApiComment.fromJson({
        'id': 'root',
        'content': 'x',
        'targetType': 'EPISODE',
        'targetId': ApiHarness.episodeA,
        'createdAt': '2026-10-12T15:23:26.226Z',
      });

      await expectLater(
        service.reply(episode, to: nobody, content: 'hello'),
        throwsA(isA<ApiFailure>()),
      );

      expect(h.calls('POST', 'comments'), isEmpty);
    });

    test('a second submit while one is in flight is refused', () async {
      await boot();
      final gate = Completer<ResponseBody>();
      h.on('POST', 'comments', (_) => gate.future);

      final first = service.post(episode, 'один');
      await expectLater(
        service.post(episode, 'два'),
        throwsA(isA<ApiFailure>()),
      );
      gate.complete(successReply(c('new'), status: 201));
      await first;

      expect(h.calls('POST', 'comments'), hasLength(1));
    });

    test(
      'a reply to a reply joins the root thread and names who it answers',
      () async {
        await boot();
        final root = c(
          'root',
          user: 'user-a',
          replies: 1,
          preview: [
            commentJson(
              id: 'r1',
              parentId: 'root',
              userId: 'user-b',
              userName: 'Бат',
              replyCount: 0,
            ),
          ],
        );
        h.on('GET', 'comments', (_) => page([root]));
        h.on(
          'POST',
          'comments',
          (_) => successReply(
            commentJson(id: 'r2', parentId: 'root', userId: me),
            status: 201,
          ),
        );
        await service.load(episode);
        final target = service.repliesOf(episode, 'root')!.items.single;

        await service.reply(episode, to: target, content: 'Хариу');

        expect(
          h.calls('POST', 'comments').single.data,
          containsPair('parentId', 'root'),
        );
        expect(
          h.calls('POST', 'comments').single.data,
          containsPair('replyToUserId', 'user-b'),
        );
        expect(service.repliesOf(episode, 'root')!.items.map((e) => e.id), [
          'r1',
          'r2',
        ]);
        expect(service.find(episode, 'root')!.replyCount, 2);
      },
    );

    test(
      'replying to a top-level comment sends its own id as the parent',
      () async {
        await boot();
        h.on('GET', 'comments', (_) => page([c('root', user: 'user-a')]));
        h.on(
          'POST',
          'comments',
          (_) => successReply(
            commentJson(id: 'r1', parentId: 'root', userId: me),
            status: 201,
          ),
        );
        await service.load(episode);

        await service.reply(
          episode,
          to: service.find(episode, 'root')!,
          content: 'Хариу',
        );

        final body = h.calls('POST', 'comments').single.data as Map;
        expect(body['parentId'], 'root');
        expect(body['replyToUserId'], 'user-a');
        expect(service.find(episode, 'root')!.replyCount, 1);
      },
    );

    test(
      'editing replaces the text but keeps the thread bookkeeping',
      () async {
        await boot();
        h.on(
          'GET',
          'comments',
          (_) => page([c('root', user: me, replies: 4, hearts: 2)]),
        );
        // The edit answer repeats neither the reply count nor the preview.
        h.on(
          'PATCH',
          'comments/root',
          (_) => successReply(
            commentJson(
              id: 'root',
              content: 'Засав',
              userId: me,
              reactionCount: 2,
            ),
          ),
        );
        await service.load(episode);

        await service.edit(episode, service.find(episode, 'root')!, 'Засав');

        final after = service.find(episode, 'root')!;
        expect(after.content, 'Засав');
        expect(after.replyCount, 4);
        expect(after.reactionCount, 2);
      },
    );

    test('deleting a reply removes it and lowers the count', () async {
      await boot();
      h.on(
        'GET',
        'comments',
        (_) => page([
          c(
            'root',
            replies: 1,
            preview: [commentJson(id: 'r1', parentId: 'root', userId: me)],
          ),
        ]),
      );
      h.on('DELETE', 'comments/r1', (_) => jsonReply(null, status: 204));
      await service.load(episode);
      final reply = service.repliesOf(episode, 'root')!.items.single;

      await service.delete(episode, reply);

      expect(service.repliesOf(episode, 'root')!.items, isEmpty);
      expect(service.find(episode, 'root')!.replyCount, 0);
    });

    test('a deleted comment that has replies stays as a placeholder', () async {
      await boot();
      h.on('GET', 'comments', (_) => page([c('root', user: me, replies: 2)]));
      h.on('DELETE', 'comments/root', (_) => jsonReply(null, status: 204));
      await service.load(episode);

      await service.delete(episode, service.find(episode, 'root')!);

      final kept = service.find(episode, 'root')!;
      expect(kept.isDeleted, isTrue);
      expect(kept.content, isEmpty);
      expect(kept.replyCount, 2);
    });

    test('a deleted comment without replies disappears', () async {
      await boot();
      h.on('GET', 'comments', (_) => page([c('root', user: me), c('other')]));
      h.on('DELETE', 'comments/root', (_) => jsonReply(null, status: 204));
      await service.load(episode);

      await service.delete(episode, service.find(episode, 'root')!);

      expect(service.thread(episode).comments.map((e) => e.id), ['other']);
    });

    test('deleting the last reply of a deleted comment removes the placeholder too', () async {
      await boot();
      h.on(
        'GET',
        'comments',
        (_) => page([
          c(
            'root',
            replies: 1,
            preview: [commentJson(id: 'r1', parentId: 'root', userId: me)],
          ),
          c('other'),
        ]),
      );
      h.on('DELETE', 'comments/root', (_) => jsonReply(null, status: 204));
      h.on('DELETE', 'comments/r1', (_) => jsonReply(null, status: 204));
      await service.load(episode);
      // The author deletes the comment first: it has a reply, so it stays as a placeholder.
      await service.delete(episode, service.find(episode, 'root')!);
      expect(service.find(episode, 'root')!.isDeleted, isTrue);

      await service.delete(
        episode,
        service.repliesOf(episode, 'root')!.items.single,
      );

      expect(service.thread(episode).comments.map((e) => e.id), ['other']);
      expect(service.repliesOf(episode, 'root'), isNull);
    });

    test(
      'a reply deleted from a live comment leaves the comment in place',
      () async {
        await boot();
        h.on(
          'GET',
          'comments',
          (_) => page([
            c(
              'root',
              replies: 1,
              preview: [commentJson(id: 'r1', parentId: 'root', userId: me)],
            ),
          ]),
        );
        h.on('DELETE', 'comments/r1', (_) => jsonReply(null, status: 204));
        await service.load(episode);

        await service.delete(
          episode,
          service.repliesOf(episode, 'root')!.items.single,
        );

        expect(service.find(episode, 'root'), isNotNull);
        expect(service.find(episode, 'root')!.replyCount, 0);
      },
    );

    test('a delete that finds the comment gone removes it from view', () async {
      await boot();
      h.on('GET', 'comments', (_) => page([c('root', user: me), c('other')]));
      h.on(
        'DELETE',
        'comments/root',
        (_) => errorReply(404, 'Сэтгэгдэл олдсонгүй'),
      );
      await service.load(episode);

      await service.delete(episode, service.find(episode, 'root')!);

      expect(service.thread(episode).comments.map((e) => e.id), ['other']);
    });

    test(
      'a delete that got no answer refreshes the list to show if it went',
      () async {
        await boot();
        var gone = false;
        h.on(
          'GET',
          'comments',
          (_) => page([if (!gone) c('root', user: me), c('other')]),
        );
        h.on('DELETE', 'comments/root', (request) {
          gone = true;
          throw connectionDrop(request);
        });
        await service.load(episode);

        await expectLater(
          service.delete(episode, service.find(episode, 'root')!),
          throwsA(isA<ApiFailure>()),
        );
        for (var i = 0; i < 20; i++) {
          await Future<void>.delayed(Duration.zero);
        }

        expect(service.thread(episode).comments.map((e) => e.id), ['other']);
      },
    );

    test('a failed delete changes nothing', () async {
      await boot();
      h.on('GET', 'comments', (_) => page([c('root', user: me)]));
      h.on(
        'DELETE',
        'comments/root',
        (_) => errorReply(403, 'Энэ үйлдлийг хийх эрхгүй'),
      );
      await service.load(episode);

      await expectLater(
        service.delete(episode, service.find(episode, 'root')!),
        throwsA(isA<ApiFailure>()),
      );

      expect(service.find(episode, 'root'), isNotNull);
      expect(service.isBusy('root'), isFalse);
    });
  });

  group('replies', () {
    test(
      'the first page replaces the preview but keeps replies written here',
      () async {
        await boot();
        h.on(
          'GET',
          'comments',
          (_) => page([
            c(
              'root',
              replies: 3,
              preview: [commentJson(id: 'r1', parentId: 'root')],
            ),
          ]),
        );
        h.on(
          'GET',
          'comments/root/replies',
          (r) => r.queryParameters['cursor'] == 'r2'
              ? repliesPage([commentJson(id: 'r3', parentId: 'root')])
              : repliesPage([
                  commentJson(id: 'r1', parentId: 'root'),
                  commentJson(id: 'r2', parentId: 'root'),
                ], 'r2'),
        );
        await service.load(episode);
        expect(service.hasUnloadedReplies(episode, 'root'), isTrue);

        await service.loadReplies(episode, 'root');
        expect(service.repliesOf(episode, 'root')!.items.map((e) => e.id), [
          'r1',
          'r2',
        ]);
        expect(
          service.hasUnloadedReplies(episode, 'root'),
          isTrue,
          reason: 'a cursor remains',
        );

        await service.loadReplies(episode, 'root', more: true);
        expect(service.repliesOf(episode, 'root')!.items.map((e) => e.id), [
          'r1',
          'r2',
          'r3',
        ]);
        expect(service.hasUnloadedReplies(episode, 'root'), isFalse);
        await service.loadReplies(episode, 'root', more: true);
        expect(h.calls('GET', 'comments/root/replies'), hasLength(2));
      },
    );

    test('a reply failure leaves the preview and reports the error', () async {
      await boot();
      h.on(
        'GET',
        'comments',
        (_) => page([
          c(
            'root',
            replies: 3,
            preview: [commentJson(id: 'r1', parentId: 'root')],
          ),
        ]),
      );
      h.on(
        'GET',
        'comments/root/replies',
        (_) => errorReply(404, 'Parent comment олдсонгүй'),
      );
      await service.load(episode);

      await service.loadReplies(episode, 'root');

      final state = service.repliesOf(episode, 'root')!;
      expect(state.items.map((e) => e.id), ['r1']);
      expect(state.error!.message, 'Parent comment олдсонгүй');
      expect(state.loading, isFalse);
    });
  });

  group('hearts', () {
    test('shows the new state at once, then the server count wins', () async {
      await boot();
      final gate = Completer<ResponseBody>();
      h.on('GET', 'comments', (_) => page([c('c1', hearts: 2)]));
      h.on('POST', 'comments/c1/reactions/heart', (_) => gate.future);
      await service.load(episode);

      final pending = service.toggleHeart(episode, 'c1');
      expect(service.find(episode, 'c1')!.hasHearted, isTrue);
      expect(service.find(episode, 'c1')!.reactionCount, 3);
      expect(service.isHearting('c1'), isTrue);

      gate.complete(
        successReply({
          'commentId': 'c1',
          'reactionCount': 9,
          'hasHearted': true,
        }),
      );
      await pending;

      expect(service.find(episode, 'c1')!.reactionCount, 9);
      expect(service.isHearting('c1'), isFalse);
    });

    test('a second tap while the first is in flight sends nothing', () async {
      await boot();
      final gate = Completer<ResponseBody>();
      h.on('GET', 'comments', (_) => page([c('c1')]));
      h.on('POST', 'comments/c1/reactions/heart', (_) => gate.future);
      await service.load(episode);

      final first = service.toggleHeart(episode, 'c1');
      await service.toggleHeart(episode, 'c1');
      gate.complete(
        successReply({
          'commentId': 'c1',
          'reactionCount': 1,
          'hasHearted': true,
        }),
      );
      await first;

      expect(h.calls('POST', 'comments/c1/reactions/heart'), hasLength(1));
    });

    test('removing a heart works from the confirmed server state', () async {
      await boot();
      h.on('GET', 'comments', (_) => page([c('c1', hearts: 4, hearted: true)]));
      h.on(
        'POST',
        'comments/c1/reactions/heart',
        (_) => successReply({
          'commentId': 'c1',
          'reactionCount': 3,
          'hasHearted': false,
        }),
      );
      await service.load(episode);

      await service.toggleHeart(episode, 'c1');

      expect(service.find(episode, 'c1')!.hasHearted, isFalse);
      expect(service.find(episode, 'c1')!.reactionCount, 3);
    });

    test('a refused toggle is undone and not repeated', () async {
      await boot();
      h.on('GET', 'comments', (_) => page([c('c1', hearts: 2)]));
      h.on(
        'POST',
        'comments/c1/reactions/heart',
        (_) => errorReply(403, 'Энэ үйлдлийг хийх эрхгүй'),
      );
      await service.load(episode);

      await expectLater(
        service.toggleHeart(episode, 'c1'),
        throwsA(isA<ApiFailure>()),
      );

      expect(service.find(episode, 'c1')!.hasHearted, isFalse);
      expect(service.find(episode, 'c1')!.reactionCount, 2);
      expect(service.isHearting('c1'), isFalse);
      expect(h.calls('POST', 'comments/c1/reactions/heart'), hasLength(1));
      expect(
        h.calls('GET', 'comments'),
        hasLength(1),
        reason: 'a definite refusal needs no resync',
      );
    });

    test(
      'an unknown outcome resyncs from the server instead of retrying',
      () async {
        await boot();
        var reads = 0;
        h.on('GET', 'comments', (_) {
          reads++;
          // The first toggle actually succeeded on the server before the drop.
          return page([
            c('c1', hearts: reads == 1 ? 0 : 1, hearted: reads != 1),
          ]);
        });
        h.on(
          'POST',
          'comments/c1/reactions/heart',
          (r) => throw connectionDrop(r),
        );
        await service.load(episode);

        await expectLater(
          service.toggleHeart(episode, 'c1'),
          throwsA(isA<ApiFailure>()),
        );
        await pumpEventQueue();

        expect(h.calls('POST', 'comments/c1/reactions/heart'), hasLength(1));
        expect(service.find(episode, 'c1')!.hasHearted, isTrue);
        expect(service.find(episode, 'c1')!.reactionCount, 1);
      },
    );

    test('hearts a reply that is on screen', () async {
      await boot();
      h.on(
        'GET',
        'comments',
        (_) => page([
          c(
            'root',
            replies: 1,
            preview: [commentJson(id: 'r1', parentId: 'root')],
          ),
        ]),
      );
      h.on(
        'POST',
        'comments/r1/reactions/heart',
        (_) => successReply({
          'commentId': 'r1',
          'parentId': 'root',
          'reactionCount': 1,
          'hasHearted': true,
        }),
      );
      await service.load(episode);
      service.repliesOf(episode, 'root');

      await service.toggleHeart(episode, 'r1');

      expect(
        service.repliesOf(episode, 'root')!.items.single.hasHearted,
        isTrue,
      );
      expect(service.find(episode, 'root')!.hasHearted, isFalse);
    });
  });

  test('ownership is decided by the signed-in account id', () async {
    await boot();
    h.on('GET', 'comments', (_) => page([c('mine', user: me), c('theirs')]));
    await service.load(episode);
    expect(service.owns(service.find(episode, 'mine')!), isTrue);
    expect(service.owns(service.find(episode, 'theirs')!), isFalse);
  });

  test(
    'DioException from the adapter never leaks past the API layer',
    () async {
      await boot();
      h.on(
        'GET',
        'comments',
        (r) => throw DioException(
          requestOptions: r,
          type: DioExceptionType.receiveTimeout,
        ),
      );
      await service.load(episode);
      expect(service.thread(episode).status, CommentLoad.failed);
      expect(service.thread(episode).error, isA<ApiFailure>());
    },
  );
}
