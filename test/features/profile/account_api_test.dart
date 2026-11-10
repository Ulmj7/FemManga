import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/core/network/api_failure.dart';
import 'package:dollsmanga_mobile_app/features/profile/application/account_controller.dart';
import 'package:dollsmanga_mobile_app/features/profile/data/api_account_repository.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/account_profile.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/account_api_harness.dart';
import '../../helpers/mobile_auth_harness.dart';

void main() {
  late AccountHarness h;
  late AccountController account;
  setUp(() async {
    h = AccountHarness();
    await h.start();
    account = AccountController(h.repo)..bind(AuthHarness.accountId);
  });
  tearDown(() {
    account.dispose();
    h.dispose();
  });

  test(
    'direct detailed profile parses previews and preserves missing values',
    () async {
      final data = await h.repo.fetchProfile();
      expect(data.identity.id, AuthHarness.accountId);
      expect(data.points, 123);
      expect(data.premiumDaysLeft, 8);
      expect(data.bookmarkPreview.single.seriesId, AccountHarness.seriesA);
      expect(data.historyPreview.single.number, 1.5);
      final minimal = AccountProfile.fromJson(h.identity());
      expect(minimal.points, isNull);
      expect(minimal.rank, isNull);
      expect(minimal.premiumUntil, isNull);
      expect(h.requests.single.headers['Authorization'], 'Bearer access-1');
      h.handler = (_) => authReply({'data': h.profile()});
      await expectLater(h.repo.fetchProfile(), throwsFormatException);
    },
  );

  test(
    'name update sends only trimmed name and preserves profile statistics',
    () async {
      await account.load();
      await account.rename('  Шинэ нэр  ');
      final call = h.calls('user/me', method: 'PATCH').single;
      expect(call.data, {'name': 'Шинэ нэр'});
      expect(account.data!.identity.name, 'Шинэ нэр');
      expect(account.data!.points, 123);
      expect(account.data!.historyPreview, hasLength(1));
    },
  );

  test('name lengths 2 and 50 work; 1 and 51 never reach transport', () async {
    await h.repo.rename('Аб');
    await h.repo.rename(List.filled(50, 'Ө').join());
    await expectLater(h.repo.rename('А'), throwsA(isA<ApiFailure>()));
    await expectLater(
      h.repo.rename(List.filled(51, 'Ө').join()),
      throwsA(isA<ApiFailure>()),
    );
    expect(h.calls('user/me', method: 'PATCH'), hasLength(2));
  });

  test(
    'avatar presign binary PUT and final PATCH use separate credentials',
    () async {
      await account.load();
      final bytes = Uint8List.fromList([255, 216, 255, 1, 2, 3]);
      final result = await account.changeAvatar(
        AvatarFile(
          bytes: bytes,
          fileName: 'avatar.jpg',
          mimeType: 'image/jpeg',
        ),
      );
      expect(result, AccountHarness.avatarUrl);
      expect(h.calls('user/me/avatar/presign').single.data, {
        'fileName': 'avatar.jpg',
        'mimeType': 'image/jpeg',
      });
      final upload = h.storage.requests.single;
      expect(upload.uri.toString(), AccountHarness.uploadUrl);
      expect(upload.method, 'PUT');
      expect(upload.contentType, 'image/jpeg');
      expect(upload.followRedirects, isFalse);
      expect(
        upload.headers.keys.map((k) => k.toLowerCase()),
        isNot(contains('authorization')),
      );
      expect(h.storage.bodies.single, bytes);
      expect(h.calls('user/me/avatar').single.data, {
        'avatarUrl': AccountHarness.avatarUrl,
      });
      expect(account.data!.identity.avatar, AccountHarness.avatarUrl);
    },
  );

  test('expired upload tickets are rejected before storage request', () async {
    final ticket = await h.repo.presignAvatar('a.png', 'image/png');
    h.now = h.now.add(const Duration(minutes: 5));
    await expectLater(
      h.repo.uploadAvatar(
        ticket,
        AvatarFile(
          bytes: Uint8List.fromList([1]),
          fileName: 'a.png',
          mimeType: 'image/png',
        ),
      ),
      throwsA(isA<ApiFailure>()),
    );
    expect(h.storage.requests, isEmpty);
    expect(ticket.toString(), isNot(contains('signature')));
  });

  test(
    'storage failure preserves avatar and never patches a failed upload',
    () async {
      await account.load();
      h.storage.handler = (_) =>
          authReply({'message': 'signature=secret'}, status: 500);
      await expectLater(
        account.changeAvatar(
          AvatarFile(
            bytes: Uint8List.fromList([1]),
            fileName: 'a.png',
            mimeType: 'image/png',
          ),
        ),
        throwsA(
          isA<ApiFailure>().having(
            (e) => e.message,
            'safe error',
            isNot(contains('signature')),
          ),
        ),
      );
      expect(h.calls('user/me/avatar'), isEmpty);
      expect(account.data!.identity.avatar, h.avatar);
    },
  );

  test(
    'signout during upload prevents avatar PATCH and stale identity commit',
    () async {
      final entered = Completer<void>(), release = Completer<ResponseBody>();
      h.storage.handler = (_) {
        entered.complete();
        return release.future;
      };
      final operation = account.changeAvatar(
        AvatarFile(
          bytes: Uint8List.fromList([1]),
          fileName: 'a.png',
          mimeType: 'image/png',
        ),
      );
      final check = expectLater(operation, throwsA(isA<ApiFailure>()));
      await entered.future;
      account.bind(null);
      release.complete(authReply(null));
      await check;
      expect(h.calls('user/me/avatar'), isEmpty);
      expect(account.data, isNull);
    },
  );

  test(
    'age confirmation requires consent and a null response is not success',
    () async {
      await account.load();
      await expectLater(
        account.setAgeConfirmed(true),
        throwsA(isA<ApiFailure>()),
      );
      expect(h.calls('user/me/confirm-age'), isEmpty);
      h.handler = (r) => r.path == 'user/me/confirm-age'
          ? authReply({'ageConfirmedAt': null})
          : h.respond(r);
      expect(await account.setAgeConfirmed(true, consent: true), isFalse);
      expect(account.data!.ageConfirmedAt, isNull);
      expect(h.calls('user/me/confirm-age').single.data, isNull);
    },
  );

  test(
    'confirm and revoke persist server timestamps and invalidate access',
    () async {
      var changes = 0;
      account.dispose();
      account = AccountController(h.repo, onAccessChanged: () => changes++)
        ..bind(AuthHarness.accountId);
      await account.load();
      expect(await account.setAgeConfirmed(true, consent: true), isTrue);
      expect(account.data!.ageConfirmedAt, h.now);
      expect(await account.setAgeConfirmed(false), isFalse);
      expect(account.data!.ageConfirmedAt, isNull);
      expect(h.calls('user/me/revoke-age').single.data, isNull);
      expect(changes, 2);
    },
  );

  test('non-null revoke response cannot falsely clear age access', () async {
    await account.load();
    await account.setAgeConfirmed(true, consent: true);
    h.handler = (r) => r.path == 'user/me/revoke-age'
        ? authReply({'ageConfirmedAt': h.now.toIso8601String()})
        : h.respond(r);
    await expectLater(
      account.setAgeConfirmed(false),
      throwsA(isA<ApiFailure>()),
    );
    expect(account.data!.ageConfirmedAt, h.now);
  });

  test('late GET cannot overwrite acknowledged rename', () async {
    final entered = Completer<void>(), release = Completer<ResponseBody>();
    h.handler = (r) {
      if (r.path == 'user/me' && r.method == 'GET') {
        entered.complete();
        return release.future;
      }
      return h.respond(r);
    };
    final loading = account.load();
    await entered.future;
    final stale = h.profile();
    await account.rename('Хадгалсан нэр');
    release.complete(authReply(stale));
    await loading;
    expect(account.data!.identity.name, 'Хадгалсан нэр');
  });

  test('profile for another identity is never exposed', () async {
    h.handler = (_) => authReply({...h.profile(), 'id': AuthHarness.otherId});
    await account.load();
    expect(account.data, isNull);
    expect(account.error, isNotNull);
  });

  test('401 rotates once and repeats name PATCH with identical body', () async {
    h.handler = (r) => r.headers['Authorization'] == 'Bearer access-1'
        ? authReply({'message': 'Expired'}, status: 401)
        : h.respond(r);
    await account.rename('Дахин нэр');
    final calls = h.calls('user/me', method: 'PATCH');
    expect(calls, hasLength(2));
    expect(calls.map((r) => r.data), everyElement({'name': 'Дахин нэр'}));
    expect(calls.last.headers['Authorization'], 'Bearer access-2');
    expect(h.auth.calls('auth/mobile/refresh'), hasLength(1));
  });

  test(
    'account switch before token acquisition blocks a queued mutation',
    () async {
      final entered = Completer<void>(), release = Completer<void>();
      h.client.interceptors.insert(
        0,
        InterceptorsWrapper(
          onRequest: (r, next) async {
            entered.complete();
            await release.future;
            next.next(r);
          },
        ),
      );
      final operation = h.repo.rename('Хуучин account');
      final check = expectLater(operation, throwsA(isA<ApiFailure>()));
      await entered.future;
      h.auth.handler = (r) => r.path == 'auth/mobile/signin'
          ? authReply(
              h.auth.credentials(id: AuthHarness.otherId, access: 'access-B'),
            )
          : h.auth.respond(r);
      await h.auth.login();
      release.complete();
      await check;
      expect(h.calls('user/me', method: 'PATCH'), isEmpty);
    },
  );

  for (final status in [400, 429]) {
    test('$status preserves the server account error message', () async {
      h.handler = (_) => authReply({
        'message': 'Түр хүлээгээрэй',
        'code': 'ACCOUNT_ERROR',
      }, status: status);
      await expectLater(
        h.repo.rename('Алдаатай нэр'),
        throwsA(
          isA<ApiFailure>().having(
            (e) => e.message,
            'message',
            'Түр хүлээгээрэй',
          ),
        ),
      );
    });
  }

  test(
    'bookmark direct array accepts nested and direct series fixtures',
    () async {
      h.handler = (_) => authReply([
        h.bookmark(AccountHarness.seriesA),
        {'id': AccountHarness.seriesB, 'title': 'Өөр манга'},
      ]);
      expect((await h.repo.fetchBookmarks()).map((b) => b.seriesId), [
        AccountHarness.seriesA,
        AccountHarness.seriesB,
      ]);
    },
  );

  test(
    'bookmark POST accepts 201 and 200; DELETE accepts an empty 204',
    () async {
      await h.repo.addBookmark(AccountHarness.seriesA);
      await h.repo.addBookmark(AccountHarness.seriesA);
      expect(h.calls('user/bookmarks', method: 'POST'), hasLength(2));
      await h.repo.removeBookmark(AccountHarness.seriesA);
      expect(h.bookmarks, isEmpty);
      expect(
        h.calls('user/bookmarks/${AccountHarness.seriesA}').single.method,
        'DELETE',
      );
    },
  );

  test('sync validates UUIDs and 1..100 count before network', () async {
    await expectLater(h.repo.syncBookmarks([]), throwsA(isA<ApiFailure>()));
    await expectLater(
      h.repo.syncBookmarks(List.filled(101, AccountHarness.seriesA)),
      throwsA(isA<ApiFailure>()),
    );
    await expectLater(
      h.repo.syncBookmarks(['demo-manga']),
      throwsA(isA<ApiFailure>()),
    );
    expect(h.requests, isEmpty);
  });

  test('a protected repository rejects missing login before HTTP', () async {
    await h.auth.auth.logout();
    await expectLater(h.repo.fetchProfile(), throwsA(isA<ApiFailure>()));
    expect(h.requests, isEmpty);
  });

  test('storage client cannot reuse an authenticated client', () {
    expect(
      () => ApiAccountRepository(client: h.client, uploadClient: h.client),
      throwsArgumentError,
    );
  });

  group('DELETE user/bookmarks/{seriesId} answers 500 for a bookmark that is not there', () {
    test('and counts as removed when the list agrees', () async {
      h.handler = (options) => options.method == 'DELETE'
          ? authReply({
              'status': 'error',
              'message': 'Серверийн алдаа гарлаа',
            }, status: 500)
          : authReply([h.bookmark(AccountHarness.seriesB)]);

      await h.repo.removeBookmark(AccountHarness.seriesA);

      expect(
        h.calls('user/bookmarks').where((r) => r.method == 'GET'),
        hasLength(1),
      );
    });

    test(
      'and is a failure while the list still holds it, or cannot be read',
      () async {
        h.handler = (options) => options.method == 'DELETE'
            ? authReply({
                'status': 'error',
                'message': 'Серверийн алдаа гарлаа',
              }, status: 500)
            : authReply([h.bookmark(AccountHarness.seriesA)]);
        await expectLater(
          h.repo.removeBookmark(AccountHarness.seriesA),
          throwsA(isA<ApiFailure>()),
        );

        h.handler = (_) => authReply({
          'status': 'error',
          'message': 'Серверийн алдаа гарлаа',
        }, status: 500);
        await expectLater(
          h.repo.removeBookmark(AccountHarness.seriesA),
          throwsA(isA<ApiFailure>()),
        );
      },
    );
  });
}
