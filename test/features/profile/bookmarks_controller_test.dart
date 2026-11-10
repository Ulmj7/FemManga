import 'dart:async';

import 'package:dollsmanga_mobile_app/core/local_state.dart';
import 'package:dollsmanga_mobile_app/core/network/api_failure.dart';
import 'package:dollsmanga_mobile_app/features/profile/application/bookmarks_controller.dart';
import 'package:dollsmanga_mobile_app/features/profile/data/mock_account_repository.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/account_profile.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/account_api_harness.dart';
import '../../helpers/mobile_auth_harness.dart';

String _series(int index) =>
    '00000000-0000-4000-8000-${index.toRadixString(16).padLeft(12, '0')}';

void main() {
  late AccountHarness h;
  late BookmarksController bookmarks;
  setUp(() async {
    h = AccountHarness();
    await h.start();
    bookmarks = BookmarksController(h.repo, h.local);
  });
  tearDown(() {
    bookmarks.dispose();
    h.dispose();
  });

  test(
    'one action POSTs, reads the canonical list and DELETEs with 204',
    () async {
      bookmarks.bind(AuthHarness.accountId);
      await bookmarks.setSaved(AccountHarness.seriesA, true);
      expect(bookmarks.contains(AccountHarness.seriesA), isTrue);
      expect(bookmarks.items.single.title, 'Сарны манга');
      expect(bookmarks.pendingCount, 0);
      expect(h.calls('user/bookmarks', method: 'POST').single.data, {
        'seriesId': AccountHarness.seriesA,
      });
      await bookmarks.setSaved(AccountHarness.seriesA, false);
      expect(bookmarks.items, isEmpty);
      expect(h.calls('user/bookmarks/${AccountHarness.seriesA}'), hasLength(1));
    },
  );

  test('legacy union syncs in 100/100/5 batches and skips demo ids', () async {
    for (var i = 0; i < 205; i++) {
      h.local.saved[_series(i)] = h.now;
    }
    h.local.favourites[AccountHarness.seriesA] = h.now;
    h.local.saved.remove(_series(204));
    h.local.saved['moonlit-heir'] = h.now;
    bookmarks.bind(AuthHarness.accountId);
    await bookmarks.synchronize();
    final batches = h
        .calls('user/sync/bookmarks')
        .map((r) => (r.data as Map)['seriesIds'] as List)
        .toList();
    expect(batches.map((b) => b.length), [100, 100, 5]);
    expect(batches.expand((b) => b), everyElement(isNot('moonlit-heir')));
    expect(bookmarks.items, hasLength(205));
    expect(h.local.saved, contains('moonlit-heir'));
    expect(h.calls('user/bookmarks', method: 'POST'), isEmpty);
  });

  test('one legacy bookmark still uses the merge endpoint', () async {
    h.local.favourites[AccountHarness.seriesA] = h.now;
    bookmarks.bind(AuthHarness.accountId);
    await bookmarks.synchronize();
    expect(h.calls('user/sync/bookmarks'), hasLength(1));
    expect(h.calls('user/bookmarks', method: 'POST'), isEmpty);
  });

  test('legacy lists can only be claimed by their first account', () async {
    h.local.saved[AccountHarness.seriesA] = h.now;
    bookmarks.bind(AuthHarness.accountId);
    await bookmarks.synchronize();
    bookmarks.bind(AuthHarness.otherId);
    expect(bookmarks.items, isEmpty);
    expect(bookmarks.pendingCount, 0);
    expect(h.calls('user/sync/bookmarks'), hasLength(1));
    bookmarks.bind(AuthHarness.accountId);
    expect(bookmarks.contains(AccountHarness.seriesA), isTrue);
  });

  test('offline add remains visible and survives a process restart', () async {
    bookmarks.bind(AuthHarness.accountId);
    h.handler = (_) => authReply({'message': 'Offline'}, status: 503);
    await expectLater(
      bookmarks.setSaved(AccountHarness.seriesA, true),
      throwsA(isA<ApiFailure>()),
    );
    expect(bookmarks.contains(AccountHarness.seriesA), isTrue);
    expect(bookmarks.pendingCount, 1);
    await h.local.flush();
    final restored = LocalState(h.memory);
    await restored.restore();
    addTearDown(restored.dispose);
    bookmarks.dispose();
    bookmarks = BookmarksController(h.repo, restored)
      ..bind(AuthHarness.accountId);
    expect(bookmarks.contains(AccountHarness.seriesA), isTrue);
    h.handler = null;
    await bookmarks.synchronize();
    expect(h.bookmarks, contains(AccountHarness.seriesA));
    expect(bookmarks.pendingCount, 0);
  });

  test(
    'offline delete is durable and retries without restoring the removed item',
    () async {
      bookmarks.bind(AuthHarness.accountId);
      await bookmarks.setSaved(AccountHarness.seriesA, true);
      h.handler = (_) => authReply({'message': 'Offline'}, status: 503);
      await expectLater(
        bookmarks.setSaved(AccountHarness.seriesA, false),
        throwsA(isA<ApiFailure>()),
      );
      expect(bookmarks.contains(AccountHarness.seriesA), isFalse);
      await h.local.flush();
      final restored = LocalState(h.memory);
      await restored.restore();
      addTearDown(restored.dispose);
      bookmarks.dispose();
      bookmarks = BookmarksController(h.repo, restored)
        ..bind(AuthHarness.accountId);
      expect(bookmarks.contains(AccountHarness.seriesA), isFalse);
      expect(bookmarks.pendingCount, 1);
      h.handler = null;
      await bookmarks.synchronize();
      expect(h.bookmarks, isEmpty);
    },
  );

  test(
    'a 404 for a bookmark that is already gone does not block the queue',
    () async {
      bookmarks.bind(AuthHarness.accountId);
      await bookmarks.setSaved(AccountHarness.seriesA, true);
      await bookmarks.setSaved(_series(2), true);
      h.handler = (r) =>
          r.method == 'DELETE' && r.path.endsWith(AccountHarness.seriesA)
          ? authReply({'message': 'Олдсонгүй'}, status: 404)
          : h.respond(r);
      await bookmarks.setSaved(AccountHarness.seriesA, false);
      await bookmarks.setSaved(_series(2), false);
      expect(bookmarks.pendingCount, 0);
      expect(bookmarks.error, isNull);
      expect(h.calls('user/bookmarks/${_series(2)}'), hasLength(1));
    },
  );

  test('an in-flight add cannot discard a newer remove intent', () async {
    bookmarks.bind(AuthHarness.accountId);
    final entered = Completer<void>(), release = Completer<void>();
    h.handler = (r) async {
      if (r.path == 'user/bookmarks' && r.method == 'POST') {
        entered.complete();
        await release.future;
      }
      return h.respond(r);
    };
    final add = bookmarks.setSaved(AccountHarness.seriesA, true);
    await entered.future;
    final remove = bookmarks.setSaved(AccountHarness.seriesA, false);
    expect(bookmarks.contains(AccountHarness.seriesA), isFalse);
    release.complete();
    await Future.wait([add, remove]);
    expect(bookmarks.items, isEmpty);
    expect(h.bookmarks, isEmpty);
    expect(h.calls('user/bookmarks/${AccountHarness.seriesA}'), hasLength(1));
  });

  test(
    'a delayed GET retains new local intent and synchronizes before completion',
    () async {
      bookmarks.bind(AuthHarness.accountId);
      final entered = Completer<void>(), release = Completer<void>();
      var first = true;
      h.handler = (r) async {
        if (r.path == 'user/bookmarks' && r.method == 'GET' && first) {
          first = false;
          entered.complete();
          await release.future;
          return authReply([]);
        }
        return h.respond(r);
      };
      final reading = bookmarks.synchronize();
      await entered.future;
      final adding = bookmarks.setSaved(AccountHarness.seriesA, true);
      expect(bookmarks.contains(AccountHarness.seriesA), isTrue);
      release.complete();
      await Future.wait([reading, adding]);
      expect(bookmarks.contains(AccountHarness.seriesA), isTrue);
      expect(bookmarks.pendingCount, 0);
      expect(h.bookmarks, contains(AccountHarness.seriesA));
    },
  );

  test('an old account response cannot populate the new owner cache', () async {
    bookmarks.bind(AuthHarness.accountId);
    final entered = Completer<void>(), release = Completer<void>();
    var first = true;
    h.handler = (r) async {
      if (first) {
        first = false;
        entered.complete();
        await release.future;
        return authReply([h.bookmark(AccountHarness.seriesA)]);
      }
      return authReply([h.bookmark(AccountHarness.seriesB)]);
    };
    final reading = bookmarks.synchronize();
    final check = expectLater(reading, throwsA(isA<ApiFailure>()));
    await entered.future;
    h.auth.handler = (r) => r.path == 'auth/mobile/signin'
        ? authReply(
            h.auth.credentials(id: AuthHarness.otherId, access: 'access-B'),
          )
        : h.auth.respond(r);
    await h.auth.login();
    bookmarks.bind(AuthHarness.otherId);
    await bookmarks.synchronize();
    release.complete();
    await check;
    expect(bookmarks.items.map((b) => b.seriesId), [AccountHarness.seriesB]);
    expect(bookmarks.error, isNull);
  });

  test('failure to persist an intent prevents its network mutation', () async {
    bookmarks.bind(AuthHarness.accountId);
    await h.local.flush();
    h.memory.failWrites = true;
    await expectLater(
      bookmarks.setSaved(AccountHarness.seriesA, true),
      throwsA(isA<ApiFailure>()),
    );
    expect(h.requests, isEmpty);
    expect(bookmarks.pendingCount, 1);
    expect(h.local.persistenceError, isNotNull);
  });

  test(
    'writes arriving during sync cannot bypass durable storage checks',
    () async {
      bookmarks.bind(AuthHarness.accountId);
      final entered = Completer<void>(), release = Completer<void>();
      h.handler = (r) async {
        if (r.path == 'user/bookmarks' && r.method == 'POST') {
          entered.complete();
          await release.future;
        }
        return h.respond(r);
      };
      final adding = bookmarks.setSaved(AccountHarness.seriesA, true);
      final firstCheck = expectLater(adding, throwsA(isA<ApiFailure>()));
      await entered.future;
      h.memory.failWrites = true;
      await expectLater(
        bookmarks.setSaved(AccountHarness.seriesB, true),
        throwsA(isA<ApiFailure>()),
      );
      release.complete();
      await firstCheck;
      expect(h.calls('user/bookmarks', method: 'POST'), hasLength(1));
      expect(bookmarks.contains(AccountHarness.seriesB), isTrue);
      expect(bookmarks.pendingCount, 1);
    },
  );

  test(
    'mock edits and mock bookmarks persist without entering the live namespace',
    () async {
      AccountIdentity identity() =>
          const AccountIdentity(id: AuthHarness.accountId, name: 'Уншигч');
      final mock = MockAccountRepository(
        identity: identity,
        local: h.local,
        now: () => h.now,
      );
      final mockBookmarks = BookmarksController(mock, h.local)
        ..bind(AuthHarness.accountId);
      await mock.rename('Жишээ нэр');
      await mock.confirmAge();
      await mockBookmarks.setSaved(AccountHarness.seriesA, true);
      await h.local.flush();
      mockBookmarks.dispose();
      final restored = LocalState(h.memory);
      await restored.restore();
      addTearDown(restored.dispose);
      final nextMock = MockAccountRepository(
        identity: identity,
        local: restored,
      );
      final data = await nextMock.fetchProfile();
      expect(data.identity.name, 'Жишээ нэр');
      expect(data.ageConfirmedAt, h.now);
      expect(
        (await nextMock.fetchBookmarks()).single.seriesId,
        AccountHarness.seriesA,
      );
      bookmarks.dispose();
      bookmarks = BookmarksController(h.repo, restored)
        ..bind(AuthHarness.accountId);
      await bookmarks.synchronize();
      expect(h.calls('user/sync/bookmarks'), isEmpty);
      expect(h.calls('user/bookmarks', method: 'POST'), isEmpty);
      expect(bookmarks.items, isEmpty);
    },
  );

  test(
    'signed-out and malformed bookmark changes never enter transport',
    () async {
      await expectLater(
        bookmarks.setSaved(AccountHarness.seriesA, true),
        throwsA(isA<ApiFailure>()),
      );
      bookmarks.bind(AuthHarness.accountId);
      await expectLater(
        bookmarks.setSaved('demo-id', true),
        throwsA(isA<ApiFailure>()),
      );
      expect(h.requests, isEmpty);
    },
  );
}
