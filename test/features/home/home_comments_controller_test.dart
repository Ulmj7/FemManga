import 'dart:async';

import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/features/home/application/home_comments_controller.dart';
import 'package:dollsmanga_mobile_app/features/home/data/api_home_comments_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/community_harness.dart';
import '../../helpers/home_comments_fixture.dart';

void main() {
  late ApiHarness server;
  late HomeCommentsController controller;
  var disposed = false;
  setUp(() {
    disposed = false;
    server = ApiHarness(signedIn: false);
    controller = HomeCommentsController(
      ApiHomeCommentsRepository(server.public),
    );
  });
  tearDown(() {
    if (!disposed) controller.dispose();
    server.dispose();
  });

  void page(List<String> ids, {String? next}) {
    server.on(
      'GET',
      'comments/home',
      (_) => successReply({
        'comments': [for (final id in ids) homeCommentJson(id: id)],
        'nextCursor': next,
      }),
    );
  }

  test(
    'pages explicitly, preserves order, deduplicates and stops at null',
    () async {
      page([homeCommentA, homeCommentA], next: homeCommentA);
      await controller.refresh();
      expect(controller.items.map((note) => note.id), [homeCommentA]);
      expect(controller.hasMore, isTrue);
      page([homeCommentA, homeCommentB]);
      await controller.loadMore();
      expect(controller.items.map((note) => note.id), [
        homeCommentA,
        homeCommentB,
      ]);
      expect(controller.hasMore, isFalse);
      expect(server.requests.last.queryParameters['cursor'], homeCommentA);
      await controller.loadMore();
      expect(server.requests, hasLength(2));
    },
  );

  test(
    'no selected comments clears old notes and never fills them automatically',
    () async {
      page([homeCommentA], next: homeCommentA);
      await controller.refresh();
      page([]);
      await controller.refresh();
      expect(controller.items, isEmpty);
      expect(controller.hasMore, isFalse);
      expect(controller.error, isNull);
    },
  );

  test(
    'a refresh failure keeps the last confirmed notes until a retry',
    () async {
      page([homeCommentA]);
      await controller.refresh();
      server.on(
        'GET',
        'comments/home',
        (_) => errorReply(503, 'Үйлчилгээ түр ажиллахгүй байна'),
      );
      await controller.refresh();
      expect(controller.items.map((note) => note.id), [homeCommentA]);
      expect(controller.error, 'Үйлчилгээ түр ажиллахгүй байна');
      expect(controller.loading, isFalse);
      page([homeCommentB]);
      await controller.refresh();
      expect(controller.error, isNull);
      expect(controller.items.map((note) => note.id), [homeCommentB]);
    },
  );

  test(
    'a rejected next page keeps notes and the cursor for an explicit retry',
    () async {
      page([homeCommentA], next: homeCommentA);
      await controller.refresh();
      server.on(
        'GET',
        'comments/home',
        (_) => errorReply(429, 'Түр хүлээнэ үү.'),
      );
      await controller.loadMore();
      expect(controller.items.map((note) => note.id), [homeCommentA]);
      expect(controller.nextCursor, homeCommentA);
      expect(controller.moreError, 'Түр хүлээнэ үү.');
      expect(controller.error, isNull);
      expect(controller.loadingMore, isFalse);
      page([homeCommentB]);
      await controller.loadMore();
      expect(controller.moreError, isNull);
      expect(controller.items.map((note) => note.id), [
        homeCommentA,
        homeCommentB,
      ]);
      expect(controller.hasMore, isFalse);
    },
  );

  test('a cursor 400 restarts the selection on retry', () async {
    page([homeCommentA], next: homeCommentA);
    await controller.refresh();
    server.on(
      'GET',
      'comments/home',
      (_) => errorReply(400, 'Cursor comment олдсонгүй'),
    );
    await controller.loadMore();
    expect(controller.items.single.id, homeCommentA);
    expect(controller.moreError, 'Cursor comment олдсонгүй');
    page([homeCommentB]);
    await controller.retry();
    expect(server.requests.last.queryParameters.containsKey('cursor'), isFalse);
    expect(controller.items.single.id, homeCommentB);
    expect(controller.moreError, isNull);
  });

  test(
    'concurrent refreshes share a request and loading is immediate',
    () async {
      final reply = Completer<ResponseBody>();
      server.on('GET', 'comments/home', (_) => reply.future);
      final first = controller.refresh();
      expect(controller.loading, isTrue);
      expect(identical(controller.refresh(), first), isTrue);
      reply.complete(successReply({'comments': [], 'nextCursor': null}));
      await first;
      expect(server.requests, hasLength(1));
      expect(controller.loading, isFalse);
    },
  );

  test('concurrent page requests send one request and acknowledge loading immediately', () async {
    page([homeCommentA], next: homeCommentA);
    await controller.refresh();
    final reply = Completer<ResponseBody>();
    server.on('GET', 'comments/home', (_) => reply.future);
    final first = controller.loadMore();
    expect(controller.loadingMore, isTrue);
    await controller.loadMore();
    reply.complete(successReply({'comments': [], 'nextCursor': null}));
    await first;
    expect(server.requests, hasLength(2));
    expect(controller.loadingMore, isFalse);
  });

  test('a late page cannot append to a newer refresh', () async {
    page([homeCommentA], next: homeCommentA);
    await controller.refresh();
    final sent = Completer<void>(), reply = Completer<ResponseBody>();
    server.on('GET', 'comments/home', (request) {
      if (request.queryParameters.containsKey('cursor')) {
        sent.complete();
        return reply.future;
      }
      return successReply({
        'comments': [homeCommentJson(id: homeCommentC)],
        'nextCursor': null,
      });
    });
    final old = controller.loadMore();
    await sent.future;
    await controller.refresh();
    reply.complete(
      successReply({
        'comments': [homeCommentJson(id: homeCommentB)],
        'nextCursor': homeCommentB,
      }),
    );
    await old;
    expect(controller.items.map((note) => note.id), [homeCommentC]);
    expect(controller.nextCursor, isNull);
    expect(controller.loading, isFalse);
    expect(controller.loadingMore, isFalse);
    expect(controller.moreError, isNull);
  });

  test(
    'repeated cursors are rejected without losing confirmed notes',
    () async {
      page([homeCommentA], next: homeCommentA);
      await controller.refresh();
      page([homeCommentB], next: homeCommentA);
      await controller.loadMore();
      expect(controller.items.map((note) => note.id), [homeCommentA]);
      expect(controller.moreError, isNotNull);
      expect(server.requests, hasLength(2));
    },
  );

  test('a cursor cycle is rejected even when the immediately preceding cursor differs', () async {
    page([homeCommentA], next: homeCommentA);
    await controller.refresh();
    page([homeCommentB], next: homeCommentB);
    await controller.loadMore();
    page([homeCommentC], next: homeCommentA);
    await controller.loadMore();
    expect(controller.items.map((note) => note.id), [
      homeCommentA,
      homeCommentB,
    ]);
    expect(controller.nextCursor, homeCommentB);
    expect(controller.moreError, isNotNull);
    expect(server.requests, hasLength(3));
  });

  test(
    'an empty page with a fresh cursor can still be advanced manually',
    () async {
      page([], next: homeCommentA);
      await controller.refresh();
      expect(controller.items, isEmpty);
      expect(controller.hasMore, isTrue);
      page([homeCommentB]);
      await controller.loadMore();
      expect(controller.items.single.id, homeCommentB);
      expect(controller.hasMore, isFalse);
    },
  );

  test('429 is shown without automatic retries', () async {
    server.on(
      'GET',
      'comments/home',
      (_) => errorReply(429, 'Түр хүлээнэ үү.'),
    );
    await controller.refresh();
    expect(controller.error, 'Түр хүлээнэ үү.');
    expect(controller.items, isEmpty);
    expect(server.requests, hasLength(1));
  });

  test(
    'disposing drops an in-flight response and sends no further notifications',
    () async {
      final sent = Completer<void>(), reply = Completer<ResponseBody>();
      server.on('GET', 'comments/home', (_) {
        sent.complete();
        return reply.future;
      });
      var notifications = 0;
      controller.addListener(() => notifications++);
      final pending = controller.refresh();
      await sent.future;
      controller.dispose();
      disposed = true;
      final before = notifications;
      reply.complete(
        successReply({
          'comments': [homeCommentJson()],
          'nextCursor': null,
        }),
      );
      await pending;
      expect(controller.items, isEmpty);
      expect(notifications, before);
    },
  );
}
