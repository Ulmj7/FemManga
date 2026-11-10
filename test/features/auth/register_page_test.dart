import 'package:dollsmanga_mobile_app/app/app_modules.dart';
import 'package:dollsmanga_mobile_app/features/auth/auth_module.dart';
import 'package:dollsmanga_mobile_app/features/auth/auth_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_dolls_app.dart';

void main() {
  Future<void> openRegisterPage(WidgetTester tester, AppModules modules) async {
    await pumpDollsApp(
      tester,
      modules: modules,
      initialLocation: AuthModule.loginRoute,
    );
    await tester.ensureVisible(
      find.widgetWithText(TextButton, 'Шинээр бүртгүүлэх'),
    );
    await tester.tap(find.widgetWithText(TextButton, 'Шинээр бүртгүүлэх'));
    await tester.pumpAndSettle();
  }

  testWidgets('sign-up link opens the registration page and returns', (
    tester,
  ) async {
    await openRegisterPage(tester, const AppModules());

    expect(find.text('Хэрэглэгчийн нэр'), findsWidgets);
    expect(find.text('Нууц үг давтах'), findsOneWidget);
    expect(find.byKey(const ValueKey('password-requirements')), findsOneWidget);
    expect(find.text('Нууц үг дараах шаардлагыг хангана:'), findsOneWidget);
    expect(find.text('8–100 тэмдэгт'), findsOneWidget);
    expect(find.text('Дор хаяж 1 том латин үсэг (A–Z)'), findsOneWidget);
    expect(find.text('Дор хаяж 1 жижиг латин үсэг (a–z)'), findsOneWidget);
    expect(find.text('Дор хаяж 1 тоо (0–9)'), findsOneWidget);
    expect(find.text('Дор хаяж 1 тусгай тэмдэгт (!@#\$%&*)'), findsOneWidget);
    expect(find.byIcon(Icons.radio_button_unchecked), findsNWidgets(5));
    expect(find.byType(TextField), findsNWidgets(4));

    final loginButton = find.widgetWithText(TextButton, 'Нэвтрэх');
    await tester.ensureVisible(loginButton);
    await tester.tap(loginButton);
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNWidgets(2));
  });

  testWidgets('password requirements update as the user types', (tester) async {
    await openRegisterPage(tester, const AppModules());

    await tester.enterText(find.byType(TextField).at(2), 'A');
    await tester.pump();

    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    expect(find.byIcon(Icons.radio_button_unchecked), findsNWidgets(4));

    await tester.enterText(find.byType(TextField).at(2), 'Aa1!aaaa');
    await tester.pump();

    expect(find.byIcon(Icons.check_circle_rounded), findsNWidgets(5));
    expect(find.byIcon(Icons.radio_button_unchecked), findsNothing);
  });

  testWidgets('registration validates and forwards completed form', (
    tester,
  ) async {
    String? username;
    String? email;
    String? password;
    await openRegisterPage(
      tester,
      AppModules(
        auth: AuthModule(
          onRegister: (submittedName, submittedEmail, submittedPassword) async {
            username = submittedName;
            email = submittedEmail;
            password = submittedPassword;
          },
        ),
      ),
    );

    final session = ProviderScope.containerOf(
      tester.element(find.byType(TextField).first),
    ).read(authSessionProvider);
    session.signOut();
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '  Dolls name  ');
    await tester.enterText(find.byType(TextField).at(1), 'name@example.com');
    await tester.enterText(find.byType(TextField).at(2), 'Aa1!aaaa');
    await tester.enterText(find.byType(TextField).at(3), 'different');
    final registerButton = find.widgetWithText(ElevatedButton, 'Бүртгүүлэх');
    await tester.ensureVisible(registerButton);
    await tester.tap(registerButton);
    await tester.pump();

    expect(find.text('Нууц үг таарахгүй байна.'), findsOneWidget);
    expect(username, isNull);

    await tester.enterText(find.byType(TextField).at(3), 'Aa1!aaaa');
    await tester.ensureVisible(registerButton);
    await tester.tap(registerButton);
    await tester.pumpAndSettle();
    expect(username, 'Dolls name');
    expect(email, 'name@example.com');
    expect(password, 'Aa1!aaaa');
    expect(session.signedOut, isFalse);
    expect(find.byTooltip('Нүүр'), findsOneWidget);
  });

  testWidgets('a one-character name is refused before it is sent', (
    tester,
  ) async {
    var sent = false;
    await openRegisterPage(
      tester,
      AppModules(auth: AuthModule(onRegister: (_, _, _) async => sent = true)),
    );

    await tester.enterText(find.byType(TextField).at(0), ' Б ');
    await tester.enterText(find.byType(TextField).at(1), 'name@example.com');
    await tester.enterText(find.byType(TextField).at(2), 'Aa1!aaaa');
    await tester.enterText(find.byType(TextField).at(3), 'Aa1!aaaa');
    final registerButton = find.widgetWithText(ElevatedButton, 'Бүртгүүлэх');
    await tester.ensureVisible(registerButton);
    await tester.tap(registerButton);
    await tester.pump();

    expect(
      find.text('Нэр хамгийн багадаа 2 тэмдэгт байх ёстой.'),
      findsOneWidget,
    );
    expect(sent, isFalse);
  });

  for (final name in [
    ('я' * 51, 'Нэр хамгийн ихдээ 50 тэмдэгт байх ёстой.', false),
    ('я' * 50, null, true),
  ]) {
    testWidgets(
      'a ${name.$1.length}-character name is ${name.$3 ? 'sent' : 'refused before it is sent'}',
      (tester) async {
        var sent = false;
        await openRegisterPage(
          tester,
          AppModules(
            auth: AuthModule(onRegister: (_, _, _) async => sent = true),
          ),
        );
        await tester.enterText(find.byType(TextField).at(0), name.$1);
        await tester.enterText(
          find.byType(TextField).at(1),
          'name@example.com',
        );
        await tester.enterText(find.byType(TextField).at(2), 'Aa1!aaaa');
        await tester.enterText(find.byType(TextField).at(3), 'Aa1!aaaa');
        final registerButton = find.widgetWithText(
          ElevatedButton,
          'Бүртгүүлэх',
        );
        await tester.ensureVisible(registerButton);
        await tester.tap(registerButton);
        await tester.pumpAndSettle();
        expect(sent, name.$3);
        if (name.$2 != null) expect(find.text(name.$2!), findsOneWidget);
      },
    );
  }

  testWidgets('registration layout fits a narrow phone', (tester) async {
    tester.view.physicalSize = const Size(280, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await openRegisterPage(tester, const AppModules());

    expect(tester.takeException(), isNull);
  });
}
