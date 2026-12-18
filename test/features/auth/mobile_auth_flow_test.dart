import 'package:dollsmanga_mobile_app/app/app_modules.dart';
import 'package:dollsmanga_mobile_app/app/dolls_app.dart';
import 'package:dollsmanga_mobile_app/core/catalog.dart';
import 'package:dollsmanga_mobile_app/core/local_state.dart';
import 'package:dollsmanga_mobile_app/features/admin/admin_routes.dart';
import 'package:dollsmanga_mobile_app/features/auth/auth_module.dart';
import 'package:dollsmanga_mobile_app/features/auth/auth_routes.dart';
import 'package:dollsmanga_mobile_app/features/auth/auth_session.dart';
import 'package:dollsmanga_mobile_app/features/auth/data/mobile_auth_store.dart';
import 'package:dollsmanga_mobile_app/features/auth/domain/auth_failure.dart';
import 'package:dollsmanga_mobile_app/features/auth/login/login_page.dart';
import 'package:dollsmanga_mobile_app/features/auth/reset_password/reset_password_page.dart';
import 'package:dollsmanga_mobile_app/features/auth/verify_code/verify_reset_code_page.dart';
import 'package:dollsmanga_mobile_app/features/chat/data/mock_chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/chat/domain/chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/chat/domain/chat_user.dart';
import 'package:dollsmanga_mobile_app/features/profile/presentation/profile_page.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mobile_auth_harness.dart';
import '../../helpers/pump_dolls_app.dart';

void main() {
  Future<void> mount(
    WidgetTester tester,
    AuthHarness h, {
    String route = AuthRoutes.login,
    Future<String> Function()? googleIdToken,
  }) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    addTearDown(h.auth.dispose);
    final state = LocalState(InMemoryStorage());
    await state.restore();
    // Legacy flags must not grant access to a real mobile account.
    state.setFeature('auth.session.v1', {'signedOut': false});
    addTearDown(state.dispose);
    final session = AuthSession(state, mobileAuth: h.auth);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStateProvider.overrideWithValue(state),
          catalogProvider.overrideWithValue(const LocalCatalog()),
          chatRepositoryProvider.overrideWithValue(MockChatRepository()),
          authSessionProvider.overrideWithValue(session),
          currentAccountChatUserProvider.overrideWith((ref) {
            void changed() => ref.invalidateSelf();
            h.auth.addListener(changed);
            ref.onDispose(() => h.auth.removeListener(changed));
            final user = h.auth.user;
            return user == null
                ? null
                : ChatUser(
                    id: user.id,
                    name: user.name,
                    avatarPath: '',
                    memberSince: user.createdAt,
                    isOnline: true,
                  );
          }),
        ],
        child: DollsApp(
          modules: AppModules(
            auth: AuthModule.connected(h.auth, googleIdToken: googleIdToken),
          ),
          initialLocation: route,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> login(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField).at(0), 'reader@example.com');
    await tester.enterText(find.byType(TextField).at(1), 'ReaderPass123!');
    final submit = find.widgetWithText(ElevatedButton, 'Нэвтрэх');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
  }

  Future<void> tapGoogle(WidgetTester tester) async {
    final button = find.widgetWithText(OutlinedButton, 'Google-ээр нэвтрэх');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets('a real session never trusts a legacy demo flag', (tester) async {
    final h = AuthHarness();
    await mount(tester, h, route: '/home');
    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.byTooltip('Нүүр'), findsNothing);
    expect(h.requests, isEmpty);
  });

  testWidgets('signin opens Home and the authenticated profile identity', (
    tester,
  ) async {
    final h = AuthHarness();
    await mount(tester, h);
    await login(tester);
    expect(h.auth.authenticated, isTrue);
    expect(h.calls('auth/mobile/signin'), hasLength(1));
    expect(find.byTooltip('Нүүр'), findsOneWidget);
    await tester.tap(find.byTooltip('Миний бүртгэл'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<ProfilePage>(find.byType(ProfilePage)).userId,
      AuthHarness.accountId,
    );
    expect(find.text('Уншигч'), findsWidgets);
    expect(find.byKey(const ValueKey('profile-sign-out')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('an ADMIN sign-in opens Novelle Admin and can sign out', (
    tester,
  ) async {
    final h = AuthHarness();
    h.handler = (request) => request.path == 'auth/mobile/signin'
        ? authReply({
            ...h.credentials(),
            'user': {...h.user(), 'role': 'ADMIN'},
          })
        : h.respond(request);
    await mount(tester, h);
    await login(tester);
    expect(find.text('Novelle Admin'), findsOneWidget);
    expect(find.text('Reader catalog'), findsOneWidget);

    await tester.tap(find.byTooltip('Sign out'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.text('Novelle Admin'), findsNothing);
  });

  testWidgets('admin routes require sign-in and the ADMIN role', (
    tester,
  ) async {
    final h = AuthHarness();
    await mount(tester, h, route: AdminRoutes.home);
    expect(find.byType(LoginPage), findsOneWidget);
    await login(tester);

    GoRouter.of(tester.element(find.byTooltip('Нүүр'))).go(AdminRoutes.home);
    await tester.pumpAndSettle();
    expect(find.text('Novelle Admin'), findsNothing);
    expect(find.byTooltip('Нүүр'), findsOneWidget);
  });

  testWidgets('Google sign-in sends the SDK token and opens Home', (
    tester,
  ) async {
    final h = AuthHarness();
    await mount(tester, h, googleIdToken: () async => 'google-token-1');
    await tapGoogle(tester);
    final request = h.calls('auth/mobile/google').single;
    expect((request.data as Map)['idToken'], 'google-token-1');
    expect(h.auth.authenticated, isTrue);
    expect(find.byType(LoginPage), findsNothing);
    expect(find.byTooltip('Нүүр'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a refused Google token stays on Login; the next try is a new token',
    (tester) async {
      final h = AuthHarness();
      var issued = 0;
      await mount(
        tester,
        h,
        googleIdToken: () async => 'google-token-${++issued}',
      );
      h.handler = (_) => authReply({
        'status': 'error',
        'message': 'Энэ имэйлээр бүртгэл байна.',
        'code': 'GOOGLE_ACCOUNT_LINK_REQUIRED',
      }, status: 409);
      await tapGoogle(tester);
      expect(find.text('Энэ имэйлээр бүртгэл байна.'), findsOneWidget);
      expect(find.byType(LoginPage), findsOneWidget);
      expect(h.auth.authenticated, isFalse);

      // The server takes a Google token once: a retry must not reuse it.
      h.handler = null;
      await tapGoogle(tester);
      final tokens = [
        for (final request in h.calls('auth/mobile/google'))
          (request.data as Map)['idToken'],
      ];
      expect(tokens, ['google-token-1', 'google-token-2']);
      expect(h.auth.authenticated, isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('cancelling Google sends nothing to the API', (tester) async {
    final h = AuthHarness();
    await mount(
      tester,
      h,
      googleIdToken: () async =>
          throw const AuthFailure('Google нэвтрэлт цуцлагдлаа.'),
    );
    await tapGoogle(tester);
    expect(find.text('Google нэвтрэлт цуцлагдлаа.'), findsOneWidget);
    expect(find.byType(LoginPage), findsOneWidget);
    expect(h.requests, isEmpty);
  });

  testWidgets('without a token source Google says it is not connected', (
    tester,
  ) async {
    final h = AuthHarness();
    await mount(tester, h);
    await tapGoogle(tester);
    expect(
      find.text('Google-ээр нэвтрэх үйлчилгээ одоогоор холбогдоогүй байна.'),
      findsOneWidget,
    );
    expect(h.requests, isEmpty);
  });

  testWidgets('registration commits a 201 response before entering Home', (
    tester,
  ) async {
    final h = AuthHarness();
    await mount(tester, h, route: AuthRoutes.register);
    await tester.enterText(find.byType(TextField).at(0), 'Уншигч');
    await tester.enterText(find.byType(TextField).at(1), 'reader@example.com');
    await tester.enterText(find.byType(TextField).at(2), 'ReaderPass123!');
    await tester.enterText(find.byType(TextField).at(3), 'ReaderPass123!');
    final submit = find.widgetWithText(ElevatedButton, 'Бүртгүүлэх');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(h.calls('auth/mobile/signup'), hasLength(1));
    expect(h.memory.values.containsKey(MobileAuthStore.sessionKey), isTrue);
    expect(find.byTooltip('Нүүр'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  for (final status in [401, 429]) {
    testWidgets('signin shows the backend error $status and stays signed out', (
      tester,
    ) async {
      final h = AuthHarness();
      h.handler = (request) => authReply({
        'status': 'error',
        'message': 'Дахин оролдоно уу.',
        'code': 'AUTH_REJECTED',
        'details': <String, dynamic>{},
      }, status: status);
      await mount(tester, h);
      await login(tester);
      expect(find.text('Дахин оролдоно уу.'), findsOneWidget);
      expect(find.byType(LoginPage), findsOneWidget);
      expect(h.auth.authenticated, isFalse);
      expect(h.memory.values.containsKey(MobileAuthStore.sessionKey), isFalse);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets(
    'the complete reset flow uses challengeId and a private resetToken',
    (tester) async {
      final h = AuthHarness();
      await mount(tester, h, route: AuthRoutes.forgotPassword);
      await tester.enterText(find.byType(TextField), 'reader@example.com');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Код илгээх'));
      await tester.pumpAndSettle();
      expect(find.byType(VerifyResetCodePage), findsOneWidget);
      expect(find.text('Код хүчинтэй: 10:00'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '0012');
      await tester.pumpAndSettle();
      expect(find.byType(ResetPasswordPage), findsOneWidget);
      final context = tester.element(find.byType(ResetPasswordPage));
      final uri = GoRouterState.of(context).uri.toString();
      expect(uri, isNot(contains('reset-secret')));
      expect(uri, isNot(contains('challenge-1')));
      await tester.enterText(find.byType(TextField).at(0), 'NewReaderPass123!');
      await tester.enterText(find.byType(TextField).at(1), 'NewReaderPass123!');
      final submit = find.widgetWithText(ElevatedButton, 'Нууц үг шинэчлэх');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.text('Нууц үг амжилттай шинэчлэгдлээ.'), findsOneWidget);
      expect(h.calls('auth/mobile/reset-password'), hasLength(1));
      expect(h.auth.authenticated, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final route in [
    AuthRoutes.verifyResetCodeLocation('reader@example.com'),
    AuthRoutes.resetPasswordLocation('reader@example.com'),
  ]) {
    testWidgets(
      'a reset deep link without its backend challenge is guarded: $route',
      (tester) async {
        final h = AuthHarness();
        await mount(tester, h, route: route);
        expect(find.text('Нууц үг сэргээх'), findsOneWidget);
        expect(find.byType(ResetPasswordPage), findsNothing);
        expect(find.byType(VerifyResetCodePage), findsNothing);
      },
    );
  }

  testWidgets('refresh rejection redirects an open account back to Login', (
    tester,
  ) async {
    final h = AuthHarness();
    await mount(tester, h);
    await login(tester);
    h.now = h.now.add(const Duration(minutes: 15));
    h.handler = (request) => request.path == 'auth/mobile/refresh'
        ? authReply({'message': 'Session revoked'}, status: 401)
        : h.respond(request);
    var completed = false;
    final failure = expectLater(
      h.client.get('private/account'),
      throwsA(isA<DioException>()),
    ).whenComplete(() => completed = true);
    for (var i = 0; i < 100 && !completed; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(completed, isTrue);
    await failure;
    await tester.pumpAndSettle();
    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.byTooltip('Нүүр'), findsNothing);
    expect(h.memory.values.containsKey(MobileAuthStore.sessionKey), isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('logout failure permits retry and 204 clears the real session', (
    tester,
  ) async {
    final h = AuthHarness();
    await mount(tester, h);
    await login(tester);
    GoRouter.of(tester.element(find.byTooltip('Нүүр'))).go('/settings');
    await tester.pumpAndSettle();
    h.handler = (request) => request.path == 'auth/mobile/logout'
        ? authReply({'message': 'Түр хүлээнэ үү.'}, status: 429)
        : h.respond(request);
    final button = find.byKey(const ValueKey('settings-sign-out'));
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Түр хүлээнэ үү.'), findsOneWidget);
    expect(h.auth.authenticated, isTrue);
    h.handler = null;
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byType(LoginPage), findsOneWidget);
    expect(h.auth.authenticated, isFalse);
    expect(h.calls('auth/mobile/logout'), hasLength(2));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a disconnected verifier never accepts an arbitrary complete code',
    (tester) async {
      await pumpDollsApp(
        tester,
        initialLocation: AuthRoutes.verifyResetCodeLocation(
          'reader@example.com',
        ),
        settle: false,
      );
      await tester.enterText(find.byType(TextField), '1234');
      await tester.pump();
      await tester.pump();
      expect(find.byType(ResetPasswordPage), findsNothing);
      expect(
        find.text('Код шалгах үйлчилгээ одоогоор холбогдоогүй байна.'),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('a disconnected reset form cannot claim a password change', (
    tester,
  ) async {
    await pumpDollsApp(
      tester,
      initialLocation: AuthRoutes.resetPasswordLocation('reader@example.com'),
    );
    await tester.enterText(find.byType(TextField).at(0), 'NewReaderPass123!');
    await tester.enterText(find.byType(TextField).at(1), 'NewReaderPass123!');
    final submit = find.widgetWithText(ElevatedButton, 'Нууц үг шинэчлэх');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.byType(ResetPasswordPage), findsOneWidget);
    expect(find.text('Нууц үг амжилттай шинэчлэгдлээ.'), findsNothing);
    expect(
      find.text('Нууц үг шинэчлэх үйлчилгээ одоогоор холбогдоогүй байна.'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
  });
}
