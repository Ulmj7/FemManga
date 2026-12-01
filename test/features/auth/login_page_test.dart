import 'dart:async';

import 'package:dollsmanga_mobile_app/app/app_modules.dart';
import 'package:dollsmanga_mobile_app/features/auth/auth_module.dart';
import 'package:dollsmanga_mobile_app/features/auth/auth_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_dolls_app.dart';

void main() {
  testWidgets('login form displays the reference content', (tester) async {
    await pumpDollsApp(tester, initialLocation: AuthModule.loginRoute);

    expect(find.text('Fem'), findsOneWidget);
    expect(find.text('Manga'), findsOneWidget);
    expect(find.bySemanticsLabel('FemManga'), findsOneWidget);
    expect(find.text('Имэйл хаяг'), findsOneWidget);
    expect(find.text('Нууц үг'), findsOneWidget);
    expect(find.text('Нууц үгээ мартсан?'), findsOneWidget);
    expect(find.text('эсвэл'), findsOneWidget);
    expect(find.text('Google-ээр нэвтрэх'), findsOneWidget);
    expect(find.text('Шинээр бүртгүүлэх'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
  });

  testWidgets('login form validates fields before attempting sign in', (
    tester,
  ) async {
    await pumpDollsApp(tester, initialLocation: AuthModule.loginRoute);

    await tester.tap(find.widgetWithText(ElevatedButton, 'Нэвтрэх'));
    await tester.pump();
    expect(find.text('Зөв имэйл хаяг оруулна уу.'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    expect(
      tester
          .widget<TextField>(find.byType(TextField).first)
          .focusNode!
          .hasFocus,
      isTrue,
    );

    await tester.enterText(find.byType(TextField).first, 'name@example.com');
    await tester.pump();
    expect(find.text('Зөв имэйл хаяг оруулна уу.'), findsNothing);
    await tester.tap(find.widgetWithText(ElevatedButton, 'Нэвтрэх'));
    await tester.pump();
    expect(find.text('Нууц үгээ оруулна уу.'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'password');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Нэвтрэх'));
    await tester.pump();
    expect(
      find.text('Нэвтрэх үйлчилгээ одоогоор холбогдоогүй байна.'),
      findsOneWidget,
    );
  });

  testWidgets('auth module forwards login credentials', (tester) async {
    String? submittedEmail;
    String? submittedPassword;
    await pumpDollsApp(
      tester,
      initialLocation: AuthModule.loginRoute,
      modules: AppModules(
        auth: AuthModule(
          onLogin: (email, password) async {
            submittedEmail = email;
            submittedPassword = password;
          },
        ),
      ),
    );

    await tester.enterText(
      find.byType(TextField).first,
      '  name@example.com  ',
    );
    await tester.enterText(find.byType(TextField).last, 'secret');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Нэвтрэх'));
    await tester.pump();

    expect(submittedEmail, 'name@example.com');
    expect(submittedPassword, 'secret');
  });

  testWidgets('Google login uses its own callback without form input', (
    tester,
  ) async {
    final pendingLogin = Completer<void>();
    var googleLoginCalls = 0;
    await pumpDollsApp(
      tester,
      initialLocation: AuthModule.loginRoute,
      modules: AppModules(
        auth: AuthModule(
          onGoogleLogin: () {
            googleLoginCalls++;
            return pendingLogin.future;
          },
        ),
      ),
    );

    final session = ProviderScope.containerOf(
      tester.element(find.byType(TextField).first),
    ).read(authSessionProvider);
    session.signOut();
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.widgetWithText(OutlinedButton, 'Google-ээр нэвтрэх'),
    );
    await tester.tap(find.widgetWithText(OutlinedButton, 'Google-ээр нэвтрэх'));
    await tester.pump();

    expect(googleLoginCalls, 1);
    expect(
      tester.widget<TextField>(find.byType(TextField).first).readOnly,
      isTrue,
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
      isNull,
    );

    pendingLogin.complete();
    await tester.pumpAndSettle();
    expect(session.signedOut, isFalse);
    expect(find.byTooltip('Нүүр'), findsOneWidget);
  });

  testWidgets('Google login explains when no handler is connected', (
    tester,
  ) async {
    await pumpDollsApp(tester, initialLocation: AuthModule.loginRoute);

    await tester.ensureVisible(
      find.widgetWithText(OutlinedButton, 'Google-ээр нэвтрэх'),
    );
    await tester.tap(find.widgetWithText(OutlinedButton, 'Google-ээр нэвтрэх'));
    await tester.pump();

    expect(
      find.text('Google-ээр нэвтрэх үйлчилгээ одоогоор холбогдоогүй байна.'),
      findsOneWidget,
    );
  });

  testWidgets('login layout fits a narrow phone', (tester) async {
    tester.view.physicalSize = const Size(280, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpDollsApp(tester, initialLocation: AuthModule.loginRoute);

    expect(tester.takeException(), isNull);
  });

  testWidgets('password can be revealed without changing its value', (
    tester,
  ) async {
    await pumpDollsApp(tester, initialLocation: AuthModule.loginRoute);
    final password = find.byType(TextField).last;
    await tester.enterText(password, 'My password!');
    expect(tester.widget<TextField>(password).obscureText, isTrue);
    await tester.tap(find.byTooltip('Нууц үг харуулах'));
    await tester.pump();
    expect(tester.widget<TextField>(password).obscureText, isFalse);
    expect(tester.widget<TextField>(password).controller!.text, 'My password!');
    await tester.tap(find.byTooltip('Нууц үг нуух'));
    await tester.pump();
    expect(tester.widget<TextField>(password).obscureText, isTrue);
    expect(
      tester.widget<TextField>(password).autofillHints,
      contains(AutofillHints.password),
    );
  });

  testWidgets('failed login preserves credentials and permits retry', (
    tester,
  ) async {
    var attempts = 0;
    await pumpDollsApp(
      tester,
      initialLocation: AuthModule.loginRoute,
      modules: AppModules(
        auth: AuthModule(
          onLogin: (_, _) async {
            attempts++;
            throw StateError('offline');
          },
        ),
      ),
    );
    await tester.enterText(find.byType(TextField).first, 'name@example.com');
    await tester.enterText(find.byType(TextField).last, 'secret');
    final submit = find.widgetWithText(ElevatedButton, 'Нэвтрэх');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(
      find.text('Нэвтрэхэд алдаа гарлаа. Дахин оролдоно уу.'),
      findsOneWidget,
    );
    expect(
      tester.widget<TextField>(find.byType(TextField).last).controller!.text,
      'secret',
    );
    await tester.tap(submit);
    await tester.pump();
    expect(attempts, 2);
  });
}
