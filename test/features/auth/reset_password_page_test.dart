import 'package:dollsmanga_mobile_app/app/app_modules.dart';
import 'package:dollsmanga_mobile_app/features/auth/auth_module.dart';
import 'package:dollsmanga_mobile_app/features/auth/auth_routes.dart';
import 'package:dollsmanga_mobile_app/features/auth/login/login_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_dolls_app.dart';

void main() {
  const email = 'name@example.com';

  Future<void> openResetPasswordPage(
    WidgetTester tester, [
    AppModules modules = const AppModules(),
  ]) => pumpDollsApp(
    tester,
    modules: modules,
    initialLocation: AuthRoutes.resetPasswordLocation(email),
  );

  testWidgets('shows a Mongolian password-requirement checklist', (
    tester,
  ) async {
    await openResetPasswordPage(tester);

    expect(find.text('Шинэ нууц үг үүсгэх'), findsOneWidget);
    expect(find.textContaining(email), findsOneWidget);
    expect(find.byKey(const ValueKey('password-requirements')), findsOneWidget);
    expect(find.text('8–100 тэмдэгт'), findsOneWidget);
    expect(find.text('Дор хаяж 1 тоо (0–9)'), findsOneWidget);
    expect(find.text('Дор хаяж 1 тусгай тэмдэгт (!@#\$%&*)'), findsOneWidget);
    expect(find.byIcon(Icons.radio_button_unchecked), findsNWidgets(5));

    await tester.enterText(find.byType(TextField).first, 'Aa1!aaaa');
    await tester.pump();

    expect(find.byIcon(Icons.check_circle_rounded), findsNWidgets(5));
    expect(find.byIcon(Icons.radio_button_unchecked), findsNothing);
  });

  testWidgets('validates and forwards a matching new password', (tester) async {
    String? submittedEmail;
    String? submittedPassword;
    await openResetPasswordPage(
      tester,
      AppModules(
        auth: AuthModule(
          onUpdatePassword: (email, password) async {
            submittedEmail = email;
            submittedPassword = password;
          },
        ),
      ),
    );

    final fields = find.byType(TextField);
    final updateButton = find.widgetWithText(
      ElevatedButton,
      'Нууц үг шинэчлэх',
    );

    await tester.enterText(fields.at(0), 'богино');
    await tester.enterText(fields.at(1), 'богино');
    await tester.ensureVisible(updateButton);
    await tester.tap(updateButton);
    await tester.pump();
    expect(find.text('Нууц үгийн 5 шаардлагыг хангана уу.'), findsOneWidget);

    await tester.enterText(fields.at(0), 'Aa1!aaaa');
    await tester.enterText(fields.at(1), 'different');
    await tester.ensureVisible(updateButton);
    await tester.tap(updateButton);
    await tester.pump();
    expect(find.text('Нууц үг таарахгүй байна.'), findsOneWidget);

    await tester.enterText(fields.at(1), 'Aa1!aaaa');
    await tester.ensureVisible(updateButton);
    await tester.tap(updateButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));

    expect(submittedEmail, email);
    expect(submittedPassword, 'Aa1!aaaa');
    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.text('Нууц үг амжилттай шинэчлэгдлээ.'), findsOneWidget);
  });

  testWidgets('new-password page fits a narrow phone', (tester) async {
    tester.view.physicalSize = const Size(280, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await openResetPasswordPage(tester);

    expect(tester.takeException(), isNull);
  });
}
