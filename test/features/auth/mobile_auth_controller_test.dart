import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/core/network/api_client.dart';
import 'package:dollsmanga_mobile_app/features/auth/data/mobile_auth_store.dart';
import 'package:dollsmanga_mobile_app/features/auth/domain/auth_failure.dart';
import 'package:dollsmanga_mobile_app/features/auth/domain/mobile_auth.dart';
import 'package:dollsmanga_mobile_app/features/auth/domain/password_policy.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mobile_auth_harness.dart';

void main() {
  AuthHarness harness({
    MemoryAuthStorage? memory,
    MobilePlatform? platform = MobilePlatform.android,
  }) {
    final h = AuthHarness(memory: memory, platform: platform);
    addTearDown(h.auth.dispose);
    return h;
  }

  test(
    'signup sends the contract and persists one secure token pair',
    () async {
      final h = harness();
      await h.auth.signUp(
        '  Уншигч  ',
        ' reader@example.com ',
        'ReaderPass123!',
      );
      final request = h.calls('auth/mobile/signup').single;
      expect(
        request.uri.toString(),
        'https://example.test/api/auth/mobile/signup',
      );
      expect(request.headers.containsKey('Authorization'), isFalse);
      final body = request.data as Map;
      expect(body.keys.toSet(), {
        'email',
        'password',
        'name',
        'deviceId',
        'platform',
      });
      expect(body['email'], 'reader@example.com');
      expect(body['name'], 'Уншигч');
      expect(body['platform'], 'ANDROID');
      expect(
        body['deviceId'],
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          ),
        ),
      );
      expect(h.auth.user?.id, AuthHarness.accountId);
      final saved =
          jsonDecode(h.memory.values[MobileAuthStore.sessionKey]!) as Map;
      expect(saved['accessToken'], 'access-1');
      expect(saved['refreshToken'], 'refresh-1');
      expect(h.memory.values.values.join(), isNot(contains('ReaderPass123!')));
    },
  );

  // api-dev takes a trimmed name of 2–50 characters (checked live).
  for (final name in [' Б ', 'я' * 51]) {
    test(
      'signup refuses the ${name.trim().length}-character name the API would reject, without a request',
      () async {
        final h = harness();
        await expectLater(
          h.auth.signUp(name, 'reader@example.com', 'ReaderPass123!'),
          throwsA(isA<AuthFailure>()),
        );
        expect(h.requests, isEmpty);
      },
    );
  }

  for (final name in ['Бо', ' ${'я' * 50} ']) {
    test('signup sends the ${name.trim().length}-character name', () async {
      final h = harness();
      await h.auth.signUp(name, 'reader@example.com', 'ReaderPass123!');
      expect(
        (h.calls('auth/mobile/signup').single.data as Map)['name'],
        name.trim(),
      );
    });
  }

  test('a bad-credentials 401 has no code and is shown as written', () async {
    final h = harness();
    // Captured from api-dev for an address nobody owns: no `code`, no `details`.
    h.handler = (_) => authReply({
      'status': 'error',
      'message': 'И-мэйл эсвэл нууц үг буруу байна',
    }, status: 401);
    await expectLater(
      h.login(),
      throwsA(
        isA<AuthFailure>()
            .having(
              (e) => e.message,
              'message',
              'И-мэйл эсвэл нууц үг буруу байна',
            )
            .having((e) => e.statusCode, 'status', 401)
            .having((e) => e.code, 'code', isNull),
      ),
    );
    // Never repeated: each failed try is one of 10 an hour for that email.
    expect(h.calls('auth/mobile/signin'), hasLength(1));
    expect(h.auth.authenticated, isFalse);
    expect(h.memory.values.containsKey(MobileAuthStore.sessionKey), isFalse);
  });

  test(
    'a validation 400 shows its first issue, not the generic message',
    () async {
      final h = harness();
      // Shape captured from api-dev: `message` is generic, the reason is in issues.
      h.handler = (_) => authReply({
        'status': 'error',
        'message': 'Оруулсан мэдээллийг шалгана уу',
        'code': 'VALIDATION_ERROR',
        'details': {
          'issues': [
            {
              'path': ['body', 'password'],
              'message': 'Нууц үг багадаа нэг том үсэг агуулсан байх ёстой',
              'code': 'invalid_format',
            },
            {
              'path': ['body', 'name'],
              'message': 'Нэр шаардлагатай',
              'code': 'too_small',
            },
          ],
        },
      }, status: 400);
      await expectLater(
        h.auth.signUp('Уншигч', 'reader@example.com', 'ReaderPass123!'),
        throwsA(
          isA<AuthFailure>()
              .having(
                (e) => e.message,
                'message',
                'Нууц үг багадаа нэг том үсэг агуулсан байх ёстой',
              )
              .having((e) => e.code, 'code', 'VALIDATION_ERROR')
              .having((e) => e.statusCode, 'statusCode', 400),
        ),
      );
      expect(h.auth.authenticated, isFalse);
      expect(h.memory.values.containsKey(MobileAuthStore.sessionKey), isFalse);
    },
  );

  test(
    'signin sends IOS and reuses the installation UUID across logout/restart',
    () async {
      final h = harness(platform: MobilePlatform.ios);
      final ids = await Future.wait(
        List.generate(8, (_) => h.store.deviceId()),
      );
      expect(ids.toSet(), hasLength(1));
      await h.login();
      expect(
        (h.calls('auth/mobile/signin').single.data as Map)['platform'],
        'IOS',
      );
      await h.auth.logout();
      expect(h.auth.authenticated, isFalse);
      expect(h.memory.values.containsKey(MobileAuthStore.sessionKey), isFalse);
      expect(await MobileAuthStore(h.memory).deviceId(), ids.first);
      expect(h.memory.deleted, [MobileAuthStore.sessionKey]);
      await h.login();
      expect(
        (h.calls('auth/mobile/signin').last.data as Map)['deviceId'],
        ids.first,
      );
      expect(
        (h.calls('auth/mobile/signin').last.data as Map).containsKey('name'),
        isFalse,
      );
    },
  );

  test(
    'unsupported platforms do not masquerade as Android or send credentials',
    () async {
      final h = harness(platform: null);
      await expectLater(h.login(), throwsA(isA<AuthFailure>()));
      expect(h.requests, isEmpty);
      expect(h.memory.values, isEmpty);
    },
  );

  test(
    'GET me uses a bearer and refreshes the cached user on restore',
    () async {
      final first = harness();
      await first.login();
      final h = harness(memory: first.memory);
      h.handler = (request) => request.path == 'auth/mobile/me'
          ? authReply(h.user(name: 'Шинэ нэр'))
          : h.respond(request);
      await h.auth.restore();
      expect(h.auth.user?.name, 'Шинэ нэр');
      final request = h.calls('auth/mobile/me').single;
      expect(request.method, 'GET');
      expect(request.headers['Authorization'], 'Bearer access-1');
      expect(h.calls('auth/mobile/refresh'), isEmpty);
    },
  );

  group('launch validates the cached session with /me', () {
    Future<AuthHarness> cached() async {
      final first = harness();
      await first.login();
      return harness(memory: first.memory);
    }

    // Only the death of the session may sign the user out at launch. A /me that
    // is slow, refused for another reason or unreadable must not.
    for (final answer in <Object>[429, 500, 503, 'offline', 'malformed']) {
      test('a /me that answers $answer keeps the cached account', () async {
        final h = await cached();
        h.handler = (request) {
          if (request.path != 'auth/mobile/me') return h.respond(request);
          if (answer is int) {
            return authReply({'message': 'No', 'code': 'X'}, status: answer);
          }
          if (answer == 'malformed') return authReply({'id': 'only-an-id'});
          throw DioException.connectionError(
            requestOptions: request,
            reason: 'offline',
          );
        };
        await h.auth.restore();
        expect(h.auth.authenticated, isTrue);
        expect(h.auth.user?.name, 'Уншигч');
        expect((await h.store.readSession())?.refreshToken, 'refresh-1');
        expect(h.calls('auth/mobile/me'), hasLength(1));
      });
    }

    test('a revoked session is found at launch and signs out', () async {
      final h = await cached();
      h.handler = (request) => switch (request.path) {
        'auth/mobile/me' => authReply({
          'message': 'Токен хүчингүй байна',
          'code': 'ACCESS_TOKEN_INVALID',
        }, status: 401),
        'auth/mobile/refresh' => authReply({
          'status': 'error',
          'message': 'Refresh token хүчингүй байна',
          'code': 'REFRESH_TOKEN_INVALID',
        }, status: 401),
        _ => h.respond(request),
      };
      await h.auth.restore();
      expect(h.auth.authenticated, isFalse);
      expect(await h.store.readSession(), isNull);
      // The refusal ended it, so the retry never left.
      expect(h.calls('auth/mobile/me'), hasLength(1));
    });

    test('a /me rejected once is retried with the rotated token', () async {
      final h = await cached();
      h.handler = (request) {
        if (request.path != 'auth/mobile/me') return h.respond(request);
        return request.headers['Authorization'] == 'Bearer access-1'
            ? authReply({
                'message': 'Токен хүчингүй байна',
                'code': 'ACCESS_TOKEN_INVALID',
              }, status: 401)
            : authReply(h.user(name: 'Шинэ нэр'));
      };
      await h.auth.restore();
      expect(h.auth.user?.name, 'Шинэ нэр');
      expect(h.calls('auth/mobile/refresh'), hasLength(1));
      expect(h.calls('auth/mobile/me').map((r) => r.headers['Authorization']), [
        'Bearer access-1',
        'Bearer access-2',
      ]);
      expect((await h.store.readSession())?.refreshToken, 'refresh-2');
    });
  });

  test(
    'parallel expired requests await one refresh and persist the rotated pair',
    () async {
      final h = harness();
      await h.login();
      h.now = h.now.add(const Duration(minutes: 15));
      final started = Completer<void>(), response = Completer<ResponseBody>();
      h.handler = (request) {
        if (request.path == 'auth/mobile/refresh') {
          if (!started.isCompleted) started.complete();
          return response.future;
        }
        return h.respond(request);
      };
      final requests = Future.wait(
        List.generate(5, (i) => h.client.get('private/$i')),
      );
      await started.future;
      expect(h.calls('auth/mobile/refresh'), hasLength(1));
      expect(h.requests.where((r) => r.path.startsWith('private/')), isEmpty);
      response.complete(
        authReply(h.credentials(access: 'access-2', refresh: 'refresh-2')),
      );
      await requests;
      expect(h.calls('auth/mobile/refresh'), hasLength(1));
      expect(h.calls('auth/mobile/refresh').single.data, {
        'refreshToken': 'refresh-1',
      });
      expect(
        h
            .calls('auth/mobile/refresh')
            .single
            .headers
            .containsKey('Authorization'),
        isFalse,
      );
      for (final request in h.requests.where(
        (r) => r.path.startsWith('private/'),
      )) {
        expect(request.headers['Authorization'], 'Bearer access-2');
      }
      final saved = await h.store.readSession();
      expect(saved?.accessToken, 'access-2');
      expect(saved?.refreshToken, 'refresh-2');
    },
  );

  test(
    'parallel 401 responses trigger one rotation and retry with the new token',
    () async {
      final h = harness();
      await h.login();
      final started = Completer<void>(), response = Completer<ResponseBody>();
      h.handler = (request) {
        if (request.path == 'auth/mobile/refresh') {
          if (!started.isCompleted) started.complete();
          return response.future;
        }
        if (request.path.startsWith('private/') &&
            request.headers['Authorization'] == 'Bearer access-1') {
          return authReply({
            'message': 'Expired',
            'code': 'EXPIRED',
          }, status: 401);
        }
        return h.respond(request);
      };
      final requests = Future.wait(
        List.generate(4, (i) => h.client.get('private/$i')),
      );
      await started.future;
      response.complete(
        authReply(h.credentials(access: 'access-2', refresh: 'refresh-2')),
      );
      await requests;
      expect(h.calls('auth/mobile/refresh'), hasLength(1));
      for (var i = 0; i < 4; i++) {
        expect(
          h.calls('private/$i').last.headers['Authorization'],
          'Bearer access-2',
        );
      }
    },
  );

  test(
    'a delayed old 401 does not rotate an already rotated token again',
    () async {
      final h = harness();
      await h.login();
      final pending = Completer<ResponseBody>(), sent = Completer<void>();
      h.handler = (request) {
        if (request.path == 'private/late' &&
            request.headers['Authorization'] == 'Bearer access-1') {
          sent.complete();
          return pending.future;
        }
        if (request.path == 'private/fast' &&
            request.headers['Authorization'] == 'Bearer access-1') {
          return authReply({'message': 'Expired'}, status: 401);
        }
        return h.respond(request);
      };
      final late = h.client.get('private/late');
      await sent.future;
      await h.client.get('private/fast');
      pending.complete(authReply({'message': 'Expired'}, status: 401));
      await late;
      expect(h.calls('auth/mobile/refresh'), hasLength(1));
      expect(
        h.calls('private/late').last.headers['Authorization'],
        'Bearer access-2',
      );
    },
  );

  test(
    'a second 401 after retry clears the session without a refresh loop',
    () async {
      final h = harness();
      await h.login();
      h.handler = (request) => request.path == 'private/denied'
          ? authReply({'message': 'Revoked'}, status: 401)
          : h.respond(request);
      await expectLater(
        h.client.get('private/denied'),
        throwsA(isA<DioException>()),
      );
      expect(h.calls('private/denied'), hasLength(2));
      expect(h.calls('auth/mobile/refresh'), hasLength(1));
      expect(h.auth.authenticated, isFalse);
      expect(await h.store.readSession(), isNull);
    },
  );

  for (final status in [400, 401]) {
    test(
      'refresh failure $status clears both credentials and requires login',
      () async {
        final h = harness();
        await h.login();
        h.now = h.now.add(const Duration(minutes: 15));
        h.handler = (request) => request.path == 'auth/mobile/refresh'
            ? authReply({
                'message': 'Cannot renew',
                'code': 'REFRESH_FAILED',
              }, status: status)
            : h.respond(request);
        await expectLater(
          h.client.get('private/data'),
          throwsA(isA<DioException>()),
        );
        expect(h.auth.authenticated, isFalse);
        expect(await h.store.readSession(), isNull);
        expect(h.calls('private/data'), isEmpty);
      },
    );
  }

  // None of these judges the token: 429, 5xx and no answer are outages, and the
  // other 4xx are not answers the contract documents for refresh (400, 401, 429).
  for (final outage in <Object>[403, 404, 408, 409, 429, 500, 503, 'offline']) {
    test(
      'a refresh that does not judge the token ($outage) keeps the pair for the next request',
      () async {
        final h = harness();
        await h.login();
        h.now = h.now.add(const Duration(minutes: 15));
        var recovered = false;
        h.handler = (request) {
          if (request.path != 'auth/mobile/refresh') return h.respond(request);
          if (recovered) {
            return authReply(
              h.credentials(access: 'access-2', refresh: 'refresh-2'),
            );
          }
          if (outage is int) {
            return authReply({
              'message': 'Down',
              'code': 'DOWN',
            }, status: outage);
          }
          throw DioException.connectionError(
            requestOptions: request,
            reason: 'offline',
          );
        };
        await expectLater(
          h.client.get('private/data'),
          throwsA(isA<DioException>()),
        );
        expect(h.auth.authenticated, isTrue);
        expect((await h.store.readSession())?.refreshToken, 'refresh-1');
        expect(h.calls('private/data'), isEmpty);

        recovered = true;
        await h.client.get('private/data');
        expect(
          h
              .calls('auth/mobile/refresh')
              .map((r) => (r.data as Map)['refreshToken']),
          ['refresh-1', 'refresh-1'],
        );
        expect(
          h.calls('private/data').single.headers['Authorization'],
          'Bearer access-2',
        );
        expect((await h.store.readSession())?.refreshToken, 'refresh-2');
      },
    );
  }

  test(
    'launching offline with an expired access token stays signed in',
    () async {
      final first = harness();
      await first.login();
      final h = harness(memory: first.memory);
      h.now = h.now.add(const Duration(minutes: 20));
      h.handler = (request) => throw DioException.connectionError(
        requestOptions: request,
        reason: 'offline',
      );
      await h.auth.restore();
      expect(h.auth.authenticated, isTrue);
      expect(h.auth.user?.id, AuthHarness.accountId);
      expect((await h.store.readSession())?.refreshToken, 'refresh-1');
    },
  );

  test(
    'an invalid refresh response cannot leave the old pair authenticated',
    () async {
      final h = harness();
      await h.login();
      h.now = h.now.add(const Duration(minutes: 15));
      h.handler = (request) => request.path == 'auth/mobile/refresh'
          ? authReply({'accessToken': 'incomplete'})
          : h.respond(request);
      await expectLater(h.auth.readAccessToken(), throwsA(isA<AuthFailure>()));
      expect(h.auth.authenticated, isFalse);
      expect(await h.store.readSession(), isNull);
    },
  );

  test('a stale refresh cannot overwrite a newer successful login', () async {
    final h = harness();
    await h.login();
    h.now = h.now.add(const Duration(minutes: 15));
    final pending = Completer<ResponseBody>(), started = Completer<void>();
    h.handler = (request) {
      if (request.path == 'auth/mobile/refresh') {
        started.complete();
        return pending.future;
      }
      if (request.path == 'auth/mobile/signin') {
        return authReply(
          h.credentials(
            id: AuthHarness.otherId,
            access: 'new-user-access',
            refresh: 'new-user-refresh',
          ),
        );
      }
      return h.respond(request);
    };
    final old = h.auth.readAccessToken();
    final failed = expectLater(old, throwsA(isA<AuthFailure>()));
    await started.future;
    await h.login();
    pending.complete(
      authReply(h.credentials(access: 'old-rotated', refresh: 'old-refresh')),
    );
    await failed;
    expect(h.auth.user?.id, AuthHarness.otherId);
    expect((await h.store.readSession())?.accessToken, 'new-user-access');
  });

  test('logout waits for an active rotation and revokes only the returned refresh token', () async {
    final h = harness();
    await h.login();
    h.now = h.now.add(const Duration(minutes: 15));
    final pending = Completer<ResponseBody>(), started = Completer<void>();
    h.handler = (request) {
      if (request.path == 'auth/mobile/refresh') {
        started.complete();
        return pending.future;
      }
      return h.respond(request);
    };
    final refreshing = h.auth.readAccessToken();
    await started.future;
    final logout = h.auth.logout();
    expect(identical(logout, h.auth.logout()), isTrue);
    expect(h.calls('auth/mobile/logout'), isEmpty);
    pending.complete(
      authReply(h.credentials(access: 'access-2', refresh: 'refresh-2')),
    );
    await refreshing;
    await logout;
    final request = h.calls('auth/mobile/logout').single;
    expect(request.data, {'refreshToken': 'refresh-2'});
    expect(request.headers.containsKey('Authorization'), isFalse);
    expect(h.auth.authenticated, isFalse);
    expect(await h.store.readSession(), isNull);
  });

  test(
    'unsuccessful logout retains credentials so the user can retry',
    () async {
      final h = harness();
      await h.login();
      h.handler = (request) => request.path == 'auth/mobile/logout'
          ? authReply({'message': 'Try later'}, status: 429)
          : h.respond(request);
      await expectLater(h.auth.logout(), throwsA(isA<AuthFailure>()));
      expect(h.auth.authenticated, isTrue);
      expect((await h.store.readSession())?.refreshToken, 'refresh-1');
      expect(h.auth.loggingOut, isFalse);
    },
  );

  // REUSED is what a stale token gets after a lost refresh response; either
  // way the server no longer has a live session to revoke.
  for (final code in ['REFRESH_TOKEN_INVALID', 'REFRESH_TOKEN_REUSED']) {
    test(
      'logout treats a 401 ($code) as an already ended session and clears it',
      () async {
        final h = harness();
        await h.login();
        h.handler = (request) => request.path == 'auth/mobile/logout'
            ? authReply({'message': 'Session ended', 'code': code}, status: 401)
            : h.respond(request);
        await h.auth.logout();
        expect(h.auth.authenticated, isFalse);
        expect(await h.store.readSession(), isNull);
        expect(h.auth.loggingOut, isFalse);
      },
    );
  }

  // Sign-out revokes on the server first. Anything but a 204 or a 401 leaves the
  // user signed in with an error and the same token, so the revoke can be
  // retried. That includes a 400, which a malformed stored token would answer.
  for (final failure in <Object>[400, 403, 500, 503, 'offline']) {
    test(
      'logout that fails with $failure keeps the session and can be retried',
      () async {
        final h = harness();
        await h.login();
        var recovered = false;
        h.handler = (request) {
          if (request.path != 'auth/mobile/logout' || recovered) {
            return h.respond(request);
          }
          if (failure is int) {
            return authReply({
              'message': 'No',
              'code': 'REFUSED',
            }, status: failure);
          }
          throw DioException.connectionError(
            requestOptions: request,
            reason: 'offline',
          );
        };
        await expectLater(h.auth.logout(), throwsA(isA<AuthFailure>()));
        expect(h.auth.authenticated, isTrue);
        expect(h.auth.loggingOut, isFalse);
        expect((await h.store.readSession())?.refreshToken, 'refresh-1');

        recovered = true;
        await h.auth.logout();
        final sent = h
            .calls('auth/mobile/logout')
            .map((r) => (r.data as Map)['refreshToken']);
        expect(sent, ['refresh-1', 'refresh-1']);
        expect(h.auth.authenticated, isFalse);
        expect(await h.store.readSession(), isNull);
      },
    );
  }

  test(
    'protected client refuses to send a bearer to another origin or path',
    () async {
      final h = harness();
      await h.login();
      for (final url in [
        'https://elsewhere.test/api/private',
        'https://example.test/other/private',
      ]) {
        await expectLater(h.client.get(url), throwsA(isA<DioException>()));
      }
      expect(h.requests, hasLength(1));
      expect(h.auth.authenticated, isTrue);
    },
  );

  test('forgot, verification and reset forward the exact challenge and reset token', () async {
    final h = harness();
    await h.login();
    await h.auth.requestPasswordReset(' reader@example.com ');
    expect(h.auth.hasResetChallenge('READER@example.com'), isTrue);
    expect(await h.auth.verifyResetCode('reader@example.com', '0012'), isTrue);
    expect(h.calls('auth/mobile/verify-reset-code').single.data, {
      'challengeId': 'challenge-1',
      'code': '0012',
    });
    expect(h.auth.canResetPassword('reader@example.com'), isTrue);
    expect(h.memory.values.values.join(), isNot(contains('reset-secret')));
    await h.auth.updatePassword('reader@example.com', 'NewReaderPass123!');
    expect(h.calls('auth/mobile/reset-password').single.data, {
      'resetToken': 'reset-secret',
      'password': 'NewReaderPass123!',
      'confirmPassword': 'NewReaderPass123!',
    });
    expect(h.auth.authenticated, isFalse);
    expect(h.auth.canResetPassword('reader@example.com'), isFalse);
    expect(await h.store.readSession(), isNull);
    for (final request in h.requests) {
      expect(request.uri.query, isEmpty);
      expect(request.headers.containsKey('Authorization'), isFalse);
    }
  });

  group('forgot-password', () {
    const path = 'auth/mobile/forgot-password';

    test('sends only the trimmed email, with no bearer', () async {
      final h = harness();
      await h.auth.requestPasswordReset(' Reader@Example.com ');
      final request = h.calls(path).single;
      expect(request.method, 'POST');
      // The case is kept as typed; the server's own matching is unverified.
      expect(request.data, {'email': 'Reader@Example.com'});
      expect(request.headers.containsKey('Authorization'), isFalse);
      expect(h.auth.hasResetChallenge('reader@example.com'), isTrue);
    });

    test('an address the app cannot send never reaches the network', () async {
      final h = harness();
      await expectLater(
        h.auth.requestPasswordReset('nobody'),
        throwsA(isA<AuthFailure>()),
      );
      expect(h.requests, isEmpty);
    });

    // Every try, answered or not, forgets the pending challenge first, so the
    // verify page says the code expired until a new request succeeds. On
    // api-dev each valid try also costs one of 10 per 15 min for that email.
    for (final failure in <Object>[400, 429, 503, 'offline']) {
      test(
        'a request that fails with $failure discards the challenge',
        () async {
          final h = harness();
          await h.auth.requestPasswordReset('reader@example.com');
          expect(h.auth.hasResetChallenge('reader@example.com'), isTrue);
          h.handler = (request) {
            if (request.path != path) return h.respond(request);
            if (failure is int) {
              return authReply({
                'status': 'error',
                'message': 'No',
                'code': 'REFUSED',
              }, status: failure);
            }
            throw DioException.connectionError(
              requestOptions: request,
              reason: 'offline',
            );
          };
          await expectLater(
            h.auth.requestPasswordReset('reader@example.com'),
            throwsA(isA<AuthFailure>()),
          );
          expect(h.auth.hasResetChallenge('reader@example.com'), isFalse);
          await expectLater(
            h.auth.verifyResetCode('reader@example.com', '1234'),
            throwsA(isA<AuthFailure>()),
          );
          expect(h.calls('auth/mobile/verify-reset-code'), isEmpty);

          h.handler = null;
          await h.auth.requestPasswordReset('reader@example.com');
          expect(h.auth.hasResetChallenge('reader@example.com'), isTrue);
        },
      );
    }

    for (final body in <Object?>[
      {'message': 'Generic'},
      {'message': 'Generic', 'challengeId': '  '},
      'not an object',
    ]) {
      test(
        'a 200 without a usable challengeId stores nothing: $body',
        () async {
          final h = harness();
          h.handler = (request) =>
              request.path == path ? authReply(body) : h.respond(request);
          await expectLater(
            h.auth.requestPasswordReset('reader@example.com'),
            throwsA(
              isA<AuthFailure>().having(
                (e) => e.code,
                'code',
                'INVALID_RESPONSE',
              ),
            ),
          );
          expect(h.auth.hasResetChallenge('reader@example.com'), isFalse);
        },
      );
    }
  });

  test(
    'a reset can never be submitted without successful verification',
    () async {
      final h = harness();
      await h.auth.requestPasswordReset('reader@example.com');
      await expectLater(
        h.auth.updatePassword('reader@example.com', 'NewReaderPass123!'),
        throwsA(isA<AuthFailure>()),
      );
      expect(h.calls('auth/mobile/reset-password'), isEmpty);
      await expectLater(
        h.auth.verifyResetCode('another@example.com', '1234'),
        throwsA(isA<AuthFailure>()),
      );
      expect(h.calls('auth/mobile/verify-reset-code'), isEmpty);
    },
  );

  group('reset-password', () {
    const path = 'auth/mobile/reset-password';

    Future<AuthHarness> verified({bool signedIn = false}) async {
      final h = harness();
      if (signedIn) await h.login();
      await h.auth.requestPasswordReset('reader@example.com');
      await h.auth.verifyResetCode('reader@example.com', '1234');
      return h;
    }

    // Nothing here changed the password, so nothing may cost the user the reset
    // token or a session that is still signed in: a rejected password is
    // retried with the same token, and so is a network that comes back.
    for (final failure in <Object>['password', 'token', 429, 503, 'offline']) {
      test(
        'a reset that fails with $failure keeps the token and the session',
        () async {
          final h = await verified(signedIn: true);
          var recovered = false;
          h.handler = (request) {
            if (request.path != path || recovered) return h.respond(request);
            return switch (failure) {
              'password' => authReply({
                'status': 'error',
                'message': 'Оруулсан мэдээллийг шалгана уу',
                'code': 'VALIDATION_ERROR',
                'details': {
                  'issues': [
                    {
                      'path': ['body', 'password'],
                      'message': 'Нууц үг хэт урт байна',
                      'code': 'too_big',
                    },
                  ],
                },
              }, status: 400),
              'token' => authReply({
                'status': 'error',
                'message': 'Token хүчингүй байна',
                'code': 'RESET_TOKEN_INVALID',
              }, status: 400),
              int status => authReply({
                'status': 'error',
                'message': 'No',
                'code': 'REFUSED',
              }, status: status),
              _ => throw DioException.connectionError(
                requestOptions: request,
                reason: 'offline',
              ),
            };
          };
          await expectLater(
            h.auth.updatePassword('reader@example.com', 'NewReaderPass123!'),
            throwsA(isA<AuthFailure>()),
          );
          expect(h.auth.authenticated, isTrue);
          expect(h.auth.canResetPassword('reader@example.com'), isTrue);
          expect((await h.store.readSession())?.refreshToken, 'refresh-1');

          recovered = true;
          await h.auth.updatePassword(
            'reader@example.com',
            'NewReaderPass123!',
          );
          expect(h.calls(path).map((r) => (r.data as Map)['resetToken']), [
            'reset-secret',
            'reset-secret',
          ]);
          expect(h.auth.authenticated, isFalse);
        },
      );
    }

    test('a reset that worked is not reported as failed when the stored pair '
        'cannot be deleted', () async {
      final h = await verified(signedIn: true);
      h.memory.failingDeleteKey = MobileAuthStore.sessionKey;
      await h.auth.updatePassword('reader@example.com', 'NewReaderPass123!');
      expect(h.auth.authenticated, isFalse);
      expect(h.auth.canResetPassword('reader@example.com'), isFalse);

      // The dead pair is still stored; the next launch finds out and clears it.
      h.memory.failingDeleteKey = null;
      final next = harness(memory: h.memory);
      next.handler = (request) =>
          request.path == 'auth/mobile/me' ||
              request.path == 'auth/mobile/refresh'
          ? authReply({
              'status': 'error',
              'message': 'Session ended',
              'code': 'REFRESH_TOKEN_INVALID',
            }, status: 401)
          : next.respond(request);
      await next.auth.restore();
      expect(next.auth.authenticated, isFalse);
      expect(await next.store.readSession(), isNull);
    });
  });

  group('verify-reset-code', () {
    const path = 'auth/mobile/verify-reset-code';

    Future<AuthHarness> pending() async {
      final h = harness();
      await h.auth.requestPasswordReset('reader@example.com');
      return h;
    }

    // api-dev takes exactly four ASCII digits, and the app filters to the same
    // before anything is sent. Each refused try would also cost one of 20 per
    // 15 min for the whole client address.
    for (final code in ['123', '12345', '12a4', ' 123', '١٢٣٤']) {
      test('the code "$code" never leaves the app', () async {
        final h = await pending();
        await expectLater(
          h.auth.verifyResetCode('reader@example.com', code),
          throwsA(isA<AuthFailure>()),
        );
        expect(h.calls(path), isEmpty);
        expect(h.auth.hasResetChallenge('reader@example.com'), isTrue);
      });
    }

    // A code the server did not judge wrong must not cost the user the
    // challenge: the emailed code is still good, so the same try can be repeated.
    for (final failure in <Object>[429, 503, 'offline']) {
      test(
        'a verify that fails with $failure keeps the challenge for a retry',
        () async {
          final h = await pending();
          var recovered = false;
          h.handler = (request) {
            if (request.path != path || recovered) return h.respond(request);
            if (failure is int) {
              return authReply({
                'status': 'error',
                'message': 'No',
                'code': 'REFUSED',
              }, status: failure);
            }
            throw DioException.connectionError(
              requestOptions: request,
              reason: 'offline',
            );
          };
          await expectLater(
            h.auth.verifyResetCode('reader@example.com', '1234'),
            throwsA(isA<AuthFailure>()),
          );
          expect(h.auth.hasResetChallenge('reader@example.com'), isTrue);
          expect(h.auth.canResetPassword('reader@example.com'), isFalse);

          recovered = true;
          expect(
            await h.auth.verifyResetCode('reader@example.com', '1234'),
            isTrue,
          );
          expect(h.calls(path).map((r) => (r.data as Map)['challengeId']), [
            'challenge-1',
            'challenge-1',
          ]);
          expect(h.auth.canResetPassword('reader@example.com'), isTrue);
        },
      );
    }

    // The reset token is the only key to reset-password, so a 200 that is not
    // exactly {resetToken, expiresIn} must open nothing.
    for (final body in <Object?>[
      <String, Object?>{},
      {'resetToken': 'secret'},
      {'resetToken': 'secret', 'expiresIn': 0},
      {'resetToken': 'secret', 'expiresIn': '600'},
      {'resetToken': '  ', 'expiresIn': 600},
    ]) {
      test('a 200 that is not a usable token opens nothing: $body', () async {
        final h = await pending();
        h.handler = (request) =>
            request.path == path ? authReply(body) : h.respond(request);
        await expectLater(
          h.auth.verifyResetCode('reader@example.com', '1234'),
          throwsA(
            isA<AuthFailure>().having(
              (e) => e.code,
              'code',
              'INVALID_RESPONSE',
            ),
          ),
        );
        expect(h.auth.canResetPassword('reader@example.com'), isFalse);
      });
    }
  });

  test('a wrong reset code answers false; other 400s stay errors', () async {
    final h = harness();
    await h.auth.requestPasswordReset('reader@example.com');
    ResponseBody rejected(String code, String message) => authReply({
      'status': 'error',
      'message': message,
      'code': code,
    }, status: 400);
    // Shapes captured from api-dev.
    h.handler = (request) => request.path == 'auth/mobile/verify-reset-code'
        ? rejected('RESET_CODE_INVALID', 'Код буруу байна')
        : h.respond(request);
    expect(await h.auth.verifyResetCode('reader@example.com', '1234'), isFalse);
    expect(h.auth.canResetPassword('reader@example.com'), isFalse);
    expect(h.auth.hasResetChallenge('reader@example.com'), isTrue);

    h.handler = (request) => request.path == 'auth/mobile/verify-reset-code'
        ? rejected('VALIDATION_ERROR', 'Шалгана уу')
        : h.respond(request);
    await expectLater(
      h.auth.verifyResetCode('reader@example.com', '1234'),
      throwsA(isA<AuthFailure>()),
    );
  });

  test(
    'resend replaces the challenge and invalidates any reset token',
    () async {
      final h = harness();
      await h.auth.requestPasswordReset('reader@example.com');
      await h.auth.verifyResetCode('reader@example.com', '1234');
      h.handler = (request) => request.path == 'auth/mobile/forgot-password'
          ? authReply({'message': 'Generic', 'challengeId': 'challenge-2'})
          : h.respond(request);
      await h.auth.requestPasswordReset('reader@example.com');
      expect(h.auth.canResetPassword('reader@example.com'), isFalse);
      await h.auth.verifyResetCode('reader@example.com', '0012');
      expect(h.calls('auth/mobile/verify-reset-code').last.data, {
        'challengeId': 'challenge-2',
        'code': '0012',
      });
    },
  );

  test(
    'a verify response from before resend cannot activate an old reset token',
    () async {
      final h = harness();
      await h.auth.requestPasswordReset('reader@example.com');
      final pending = Completer<ResponseBody>(), started = Completer<void>();
      h.handler = (request) {
        if (request.path == 'auth/mobile/verify-reset-code') {
          started.complete();
          return pending.future;
        }
        return h.respond(request);
      };
      final verification = expectLater(
        h.auth.verifyResetCode('reader@example.com', '1234'),
        throwsA(isA<AuthFailure>()),
      );
      await started.future;
      await h.auth.requestPasswordReset('reader@example.com');
      pending.complete(
        authReply({'resetToken': 'stale-reset', 'expiresIn': 600}),
      );
      await verification;
      expect(h.auth.canResetPassword('reader@example.com'), isFalse);
    },
  );

  test(
    'challenge expires after ten minutes and reset token uses expiresIn',
    () async {
      final h = harness();
      await h.auth.requestPasswordReset('reader@example.com');
      h.now = h.now.add(const Duration(minutes: 10));
      await expectLater(
        h.auth.verifyResetCode('reader@example.com', '1234'),
        throwsA(isA<AuthFailure>()),
      );
      expect(h.calls('auth/mobile/verify-reset-code'), isEmpty);
      await h.auth.requestPasswordReset('reader@example.com');
      await h.auth.verifyResetCode('reader@example.com', '1234');
      h.now = h.now.add(const Duration(seconds: 600));
      await expectLater(
        h.auth.updatePassword('reader@example.com', 'NewReaderPass123!'),
        throwsA(isA<AuthFailure>()),
      );
      expect(h.calls('auth/mobile/reset-password'), isEmpty);
    },
  );

  test('secure storage failure prevents a false successful login', () async {
    final h = harness();
    h.memory.failingWriteKey = MobileAuthStore.sessionKey;
    await expectLater(h.login(), throwsA(isA<AuthFailure>()));
    expect(h.auth.authenticated, isFalse);
    expect(h.memory.values.containsKey(MobileAuthStore.sessionKey), isFalse);
  });

  test('a device id that cannot be stored is never sent', () async {
    final h = harness();
    h.memory.failingWriteKey = MobileAuthStore.deviceKey;
    await expectLater(
      h.auth.signUp('Уншигч', 'reader@example.com', 'ReaderPass123!'),
      throwsA(
        isA<AuthFailure>().having(
          (e) => e.code,
          'code',
          'SECURE_STORAGE_FAILED',
        ),
      ),
    );
    // An id kept only in memory would register a new device on every launch.
    expect(h.requests, isEmpty);
    expect(h.auth.authenticated, isFalse);
  });

  test(
    'corrupt persisted credentials are cleared without inventing an account',
    () async {
      final h = harness();
      h.memory.values[MobileAuthStore.sessionKey] = '{broken';
      await h.auth.restore();
      expect(h.auth.authenticated, isFalse);
      expect(await h.store.readSession(), isNull);
      expect(h.requests, isEmpty);
    },
  );

  test(
    'invalid or expired refresh credentials never leave the device',
    () async {
      final h = harness();
      await h.login();
      h.now = h.now.add(const Duration(days: 2));
      await expectLater(h.auth.readAccessToken(), throwsA(isA<AuthFailure>()));
      expect(h.calls('auth/mobile/refresh'), isEmpty);
      expect(h.auth.authenticated, isFalse);
    },
  );

  test(
    'a concurrent me response cannot overwrite a pair being rotated in storage',
    () async {
      final h = harness();
      await h.login();
      final writing = Completer<void>(), release = Completer<void>();
      h.memory.beforeWrite = (key, value) async {
        if (key == MobileAuthStore.sessionKey &&
            (jsonDecode(value) as Map)['refreshToken'] == 'refresh-2' &&
            !writing.isCompleted) {
          writing.complete();
          await release.future;
        }
      };
      final rotation = h.auth.refreshAccessToken('access-1');
      await writing.future;
      final me = h.auth.loadCurrentUser();
      await Future<void>.delayed(Duration.zero);
      release.complete();
      await Future.wait([rotation, me]);
      final saved = await h.store.readSession();
      expect(saved?.accessToken, 'access-2');
      expect(saved?.refreshToken, 'refresh-2');
      expect(await h.auth.readAccessToken(), 'access-2');
    },
  );

  group('Google sign-in', () {
    test('sends only the contract and commits one secure pair', () async {
      final h = harness();
      await h.auth.signInWithGoogle('google-id-token-1');
      final request = h.calls('auth/mobile/google').single;
      expect(
        request.uri.toString(),
        'https://example.test/api/auth/mobile/google',
      );
      expect(request.headers.containsKey('Authorization'), isFalse);
      // deviceName and appVersion are optional, and the server answers 400 to
      // a null, so they are left out rather than sent empty.
      final body = request.data as Map;
      expect(body.keys.toSet(), {'idToken', 'deviceId', 'platform'});
      expect(body['idToken'], 'google-id-token-1');
      expect(body['platform'], 'ANDROID');
      expect(body['deviceId'], await h.store.deviceId());
      expect(h.auth.user?.id, AuthHarness.accountId);
      final saved =
          jsonDecode(h.memory.values[MobileAuthStore.sessionKey]!) as Map;
      expect(saved['accessToken'], 'access-1');
      expect(saved['refreshToken'], 'refresh-1');
      expect(
        h.memory.values.values.join(),
        isNot(contains('google-id-token-1')),
      );
    });

    for (final status in [200, 201]) {
      test('a $status is a session, whether the user is new or not', () async {
        final h = harness();
        h.handler = (_) => authReply({
          ...h.credentials(),
          'isNewUser': status == 201,
        }, status: status);
        await h.auth.signInWithGoogle('google-id-token-1');
        expect(h.auth.authenticated, isTrue);
        expect((await h.store.readSession())?.refreshToken, 'refresh-1');
      });
    }

    test('another 2xx is not guessed at', () async {
      final h = harness();
      h.handler = (_) => authReply(h.credentials(), status: 202);
      await expectLater(
        h.auth.signInWithGoogle('google-id-token-1'),
        throwsA(
          isA<AuthFailure>().having((e) => e.code, 'code', 'INVALID_RESPONSE'),
        ),
      );
      expect(h.auth.authenticated, isFalse);
      expect(h.memory.values.containsKey(MobileAuthStore.sessionKey), isFalse);
    });

    for (final token in ['', '   ']) {
      test('the blank token "$token" never reaches the network', () async {
        final h = harness();
        await expectLater(
          h.auth.signInWithGoogle(token),
          throwsA(isA<AuthFailure>()),
        );
        expect(h.requests, isEmpty);
        expect(h.auth.authenticated, isFalse);
      });
    }

    test('a browser or desktop build refuses without a request', () async {
      final h = harness(platform: null);
      await expectLater(
        h.auth.signInWithGoogle('google-id-token-1'),
        throwsA(
          isA<AuthFailure>().having(
            (e) => e.code,
            'code',
            'UNSUPPORTED_PLATFORM',
          ),
        ),
      );
      expect(h.requests, isEmpty);
    });

    test('a second sign-in while one is in flight is refused', () async {
      final h = harness();
      final release = Completer<void>();
      h.handler = (request) async {
        await release.future;
        return h.respond(request);
      };
      final first = h.auth.signInWithGoogle('google-id-token-1');
      await Future<void>.delayed(Duration.zero);
      await expectLater(
        h.auth.signInWithGoogle('google-id-token-2'),
        throwsA(isA<AuthFailure>()),
      );
      release.complete();
      await first;
      expect(h.calls('auth/mobile/google'), hasLength(1));
      expect(h.auth.authenticated, isTrue);
    });

    // The server takes each Google token once, so a refused attempt must never
    // be repeated with the same token: one request, the server's own words, and
    // no session. 503 `GOOGLE_AUTH_DISABLED` is the live api-dev answer.
    for (final failure in [
      (409, 'GOOGLE_ACCOUNT_LINK_REQUIRED', 'Энэ имэйлээр бүртгэл байна.'),
      (409, 'GOOGLE_IDENTITY_CONFLICT', 'Google бүртгэл өөр хэрэглэгчтэй.'),
      (409, 'GOOGLE_TOKEN_REUSED', 'Google токен ашиглагдсан байна.'),
      (503, 'GOOGLE_AUTH_DISABLED', 'Google нэвтрэлт идэвхгүй байна'),
      (503, 'GOOGLE_AUTH_UNAVAILABLE', 'Google түр ажиллахгүй байна.'),
    ]) {
      test(
        '${failure.$1} ${failure.$2} keeps its code and text, once',
        () async {
          final h = harness();
          h.handler = (_) => authReply({
            'status': 'error',
            'message': failure.$3,
            'code': failure.$2,
          }, status: failure.$1);
          await expectLater(
            h.auth.signInWithGoogle('google-id-token-1'),
            throwsA(
              isA<AuthFailure>()
                  .having((e) => e.statusCode, 'status', failure.$1)
                  .having((e) => e.code, 'code', failure.$2)
                  .having((e) => e.message, 'message', failure.$3),
            ),
          );
          expect(h.calls('auth/mobile/google'), hasLength(1));
          expect(h.auth.authenticated, isFalse);
          expect(
            h.memory.values.containsKey(MobileAuthStore.sessionKey),
            isFalse,
          );
        },
      );
    }

    test('429 keeps Retry-After and signs nobody in', () async {
      final h = harness();
      h.handler = (_) => ResponseBody.fromString(
        jsonEncode({'status': 'error', 'message': 'Хэт олон хүсэлт'}),
        429,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
          'retry-after': ['30'],
        },
      );
      await expectLater(
        h.auth.signInWithGoogle('google-id-token-1'),
        throwsA(
          isA<AuthFailure>()
              .having((e) => e.statusCode, 'status', 429)
              .having(
                (e) => e.retryAfter,
                'retry after',
                const Duration(seconds: 30),
              ),
        ),
      );
      expect(h.auth.authenticated, isFalse);
    });
  });

  group('Google link', () {
    const link = 'auth/mobile/google/link';

    Future<AuthHarness> signedIn() async {
      final h = harness();
      await h.login();
      return h;
    }

    Future<void> run(AuthHarness h) => h.auth.linkGoogle(
      idToken: 'google-id-token-1',
      currentPassword: 'ReaderPass123!',
    );

    test(
      'sends the bearer and the contract, and leaves the session alone',
      () async {
        final h = await signedIn();
        await run(h);
        final request = h.calls(link).single;
        expect(request.method, 'POST');
        expect(request.uri.toString(), 'https://example.test/api/$link');
        expect(request.headers['Authorization'], 'Bearer access-1');
        expect((request.data as Map).keys.toSet(), {
          'idToken',
          'currentPassword',
        });
        expect(request.extra[apiExpectedUserKey], AuthHarness.accountId);
        // No new session: the pair is still the one from signin.
        final saved = await h.store.readSession();
        expect(saved?.accessToken, 'access-1');
        expect(saved?.refreshToken, 'refresh-1');
        expect(h.calls('auth/mobile/signin'), hasLength(1));
        expect(h.calls('auth/mobile/refresh'), isEmpty);
        expect(h.calls('auth/mobile/google'), isEmpty);
        final stored = h.memory.values.values.join();
        expect(stored, isNot(contains('ReaderPass123!')));
        expect(stored, isNot(contains('google-id-token-1')));
      },
    );

    test(
      'refreshes an expiring access token before sending, not after',
      () async {
        final h = await signedIn();
        h.now = h.now.add(const Duration(minutes: 15));
        await run(h);
        expect(h.calls('auth/mobile/refresh'), hasLength(1));
        expect(h.calls(link), hasLength(1));
        expect(
          h.calls(link).single.headers['Authorization'],
          'Bearer access-2',
        );
      },
    );

    test(
      'a reused refresh token ends the session before any link request',
      () async {
        final h = await signedIn();
        h.now = h.now.add(const Duration(minutes: 15));
        h.handler = (request) => request.path == 'auth/mobile/refresh'
            ? authReply({
                'message': 'Session revoked',
                'code': 'REFRESH_TOKEN_REUSED',
              }, status: 401)
            : h.respond(request);
        await expectLater(
          run(h),
          throwsA(
            isA<AuthFailure>().having(
              (e) => e.code,
              'code',
              'REFRESH_TOKEN_REUSED',
            ),
          ),
        );
        expect(h.calls(link), isEmpty);
        expect(h.auth.authenticated, isFalse);
        expect(await h.store.readSession(), isNull);
      },
    );

    test('without a session it fails before any request', () async {
      final h = harness();
      await expectLater(
        run(h),
        throwsA(
          isA<AuthFailure>().having((e) => e.code, 'code', 'SESSION_EXPIRED'),
        ),
      );
      expect(h.requests, isEmpty);
    });

    for (final input in [
      ('', 'ReaderPass123!'),
      ('   ', 'ReaderPass123!'),
      ('google-id-token-1', ''),
    ]) {
      test(
        'a blank token or password never reaches the network: $input',
        () async {
          final h = await signedIn();
          await expectLater(
            h.auth.linkGoogle(idToken: input.$1, currentPassword: input.$2),
            throwsA(isA<AuthFailure>()),
          );
          expect(h.calls(link), isEmpty);
          expect(h.auth.authenticated, isTrue);
        },
      );
    }

    test('another 2xx is not guessed at', () async {
      final h = await signedIn();
      h.handler = (request) =>
          request.path == link ? authReply({'ok': true}) : h.respond(request);
      await expectLater(
        run(h),
        throwsA(
          isA<AuthFailure>().having((e) => e.code, 'code', 'INVALID_RESPONSE'),
        ),
      );
      expect(h.auth.authenticated, isTrue);
    });

    // A 401 here can be a wrong password, so none of these may rotate the
    // refresh token, resend the single-use Google token or end the session.
    // The token codes are included on purpose: they are not retried either.
    for (final failure in [
      (400, 'VALIDATION_ERROR', 'Оруулсан мэдээллийг шалгана уу'),
      (401, 'INVALID_CREDENTIALS', 'Нууц үг буруу байна.'),
      (401, 'ACCESS_TOKEN_INVALID', 'Токен хүчингүй байна'),
      (409, 'GOOGLE_ACCOUNT_LINK_REQUIRED', 'Имэйл таарахгүй байна.'),
      (409, 'GOOGLE_IDENTITY_CONFLICT', 'Google бүртгэл өөр хэрэглэгчтэй.'),
      (409, 'GOOGLE_TOKEN_REUSED', 'Google токен ашиглагдсан байна.'),
      (429, 'RATE_LIMITED', 'Хэт олон хүсэлт'),
      (503, 'GOOGLE_AUTH_DISABLED', 'Google нэвтрэлт идэвхгүй байна'),
      (503, 'GOOGLE_AUTH_UNAVAILABLE', 'Google түр ажиллахгүй байна.'),
    ]) {
      test(
        '${failure.$1} ${failure.$2} keeps its text and the session, once',
        () async {
          final h = await signedIn();
          h.handler = (request) => request.path == link
              ? authReply({
                  'message': failure.$3,
                  'code': failure.$2,
                }, status: failure.$1)
              : h.respond(request);
          await expectLater(
            run(h),
            throwsA(
              isA<AuthFailure>()
                  .having((e) => e.statusCode, 'status', failure.$1)
                  .having((e) => e.code, 'code', failure.$2)
                  .having((e) => e.message, 'message', failure.$3),
            ),
          );
          expect(h.calls(link), hasLength(1));
          expect(h.calls('auth/mobile/refresh'), isEmpty);
          expect(h.auth.authenticated, isTrue);
          expect((await h.store.readSession())?.refreshToken, 'refresh-1');
          expect(await h.auth.readAccessToken(), 'access-1');
        },
      );
    }
  });

  test('the rotated pair is persisted before a 401 is retried', () async {
    final h = harness();
    await h.login();
    h.handler = (request) =>
        request.path == 'private/0' &&
            request.headers['Authorization'] == 'Bearer access-1'
        ? authReply({'message': 'Expired', 'code': 'EXPIRED'}, status: 401)
        : h.respond(request);
    final writing = Completer<void>(), release = Completer<void>();
    h.memory.beforeWrite = (key, value) async {
      if (key == MobileAuthStore.sessionKey &&
          (jsonDecode(value) as Map)['refreshToken'] == 'refresh-2' &&
          !writing.isCompleted) {
        writing.complete();
        await release.future;
      }
    };
    final request = h.client.get('private/0');
    await writing.future;
    // The new pair is still being written, so the retry must not have left,
    // however long the event queue gets to run.
    await pumpEventQueue();
    expect(h.calls('private/0'), hasLength(1));
    release.complete();
    await request;
    expect(h.calls('private/0'), hasLength(2));
    expect(
      h.calls('private/0').last.headers['Authorization'],
      'Bearer access-2',
    );
    expect((await h.store.readSession())?.refreshToken, 'refresh-2');
  });

  test(
    'REFRESH_TOKEN_REUSED ends the session locally and is not retried',
    () async {
      final h = harness();
      await h.auth.signInWithGoogle('google-id-token-1');
      // Reuse revokes the whole mobile session on the server, the replacement
      // token included: the only way forward is a new sign-in.
      h.handler = (request) => request.path == 'auth/mobile/refresh'
          ? authReply({
              'status': 'error',
              'message': 'Session revoked',
              'code': 'REFRESH_TOKEN_REUSED',
            }, status: 401)
          : h.respond(request);
      await expectLater(
        h.auth.refreshAccessToken('access-1'),
        throwsA(
          isA<AuthFailure>().having(
            (e) => e.code,
            'code',
            'REFRESH_TOKEN_REUSED',
          ),
        ),
      );
      expect(h.auth.authenticated, isFalse);
      expect(await h.store.readSession(), isNull);
      expect(h.calls('auth/mobile/refresh'), hasLength(1));

      h.handler = null;
      await h.auth.signInWithGoogle('google-id-token-2');
      expect(h.auth.authenticated, isTrue);
      expect(
        (h.calls('auth/mobile/google').last.data as Map)['idToken'],
        'google-id-token-2',
      );
    },
  );

  test('password policy accepts 8 and 100 characters and rejects 101', () {
    final ninetySix = 'a' * 96;
    final ninetySeven = 'a' * 97;
    expect(PasswordPolicy.isValid('Aa1!aaaa'), isTrue);
    expect(PasswordPolicy.isValid('Aa1!$ninetySix'), isTrue);
    expect(PasswordPolicy.isValid('Aa1!$ninetySeven'), isFalse);
    expect(PasswordPolicy.isValid('Aa1!aaa'), isFalse);
  });

  test('password policy counts only ASCII 0-9 as digits', () {
    // api-dev answers "needs a digit" to Arabic-Indic digits (checked live).
    expect(
      PasswordPolicy.isValid('Aa!\u0663\u0664\u0665\u0666\u0667\u0668'),
      isFalse,
    );
    expect(PasswordPolicy.isValid('Aa!12345'), isTrue);
  });

  test('password policy measures length in UTF-16 units like the server', () {
    // 48 emoji are 96 units, so 100 in all; one more and api-dev says "too long".
    expect(PasswordPolicy.isValid('Aa1!${'😀' * 48}'), isTrue);
    expect(PasswordPolicy.isValid('Aa1!${'😀' * 49}'), isFalse);
  });

  test('password policy does not count Cyrillic as upper or lower case', () {
    // api-dev rejects this password: it has no Latin upper or lower case letter.
    expect(PasswordPolicy.isValid('ӨҮөү1234!'), isFalse);
    expect(PasswordPolicy.isValid('ӨҮөүAa1!'), isTrue);
  });
}
