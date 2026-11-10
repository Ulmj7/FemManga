import 'package:dollsmanga_mobile_app/app/app_modules.dart';
import 'package:dollsmanga_mobile_app/features/auth/auth_module.dart';
import 'package:dollsmanga_mobile_app/features/auth/auth_routes.dart';
import 'package:dollsmanga_mobile_app/features/auth/reset_password/reset_password_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_dolls_app.dart';

void main() {
  const email = 'name@example.com';

  // The countdown ticks every second, so this page is pumped, never settled.
  Future<void> openCodePage(
    WidgetTester tester, [
    AppModules modules = const AppModules(),
  ]) => pumpDollsApp(
    tester,
    modules: modules,
    initialLocation: AuthRoutes.verifyResetCodeLocation(email),
    settle: false,
  );

  VoidCallback? resendAction(WidgetTester tester) => tester
      .widget<TextButton>(
        find.ancestor(
          of: find.textContaining('Дахин илгээх'),
          matching: find.byType(TextButton),
        ),
      )
      .onPressed;

  TextEditingController codeController(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).controller!;

  testWidgets('shows the email, counts down, then unlocks resend', (
    tester,
  ) async {
    final resent = <String>[];
    await openCodePage(
      tester,
      AppModules(
        auth: AuthModule(
          onRequestPasswordReset: (value) async => resent.add(value),
        ),
      ),
    );

    expect(find.text('Код баталгаажуулах'), findsOneWidget);
    expect(find.textContaining(email), findsOneWidget);
    expect(find.text('Код хүчинтэй: 10:00'), findsOneWidget);
    expect(find.text('Дахин илгээх (01:00)'), findsOneWidget);
    expect(resendAction(tester), isNull);

    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Код хүчинтэй: 09:59'), findsOneWidget);

    await tester.pump(const Duration(seconds: 59));
    expect(find.text('Код хүчинтэй: 09:00'), findsOneWidget);
    expect(resendAction(tester), isNotNull);

    await tester.tap(find.text('Дахин илгээх'));
    await tester.pump();
    await tester.pump();

    expect(resent, [email]);
    expect(find.text('Шинэ код илгээлээ. Имэйлээ шалгана уу.'), findsOneWidget);
    expect(find.text('Код хүчинтэй: 10:00'), findsOneWidget);
    expect(resendAction(tester), isNull);
  });

  testWidgets('only digits are accepted and every digit is required', (
    tester,
  ) async {
    await openCodePage(tester);

    await tester.enterText(find.byType(TextField), '1a2b');
    await tester.pump();
    expect(codeController(tester).text, '12');

    await tester.tap(find.widgetWithText(ElevatedButton, 'Баталгаажуулах'));
    await tester.pump();
    expect(find.text('Кодын 4 оронг бүрэн оруулна уу.'), findsOneWidget);
  });

  testWidgets('an expired code cannot be verified', (tester) async {
    await openCodePage(tester);

    await tester.pump(const Duration(minutes: 10));
    expect(find.text('Кодын хугацаа дууслаа'), findsOneWidget);
    expect(resendAction(tester), isNotNull);

    await tester.enterText(find.byType(TextField), '1234');
    await tester.pump();

    expect(
      find.text('Кодын хугацаа дууссан. Шинэ код авна уу.'),
      findsOneWidget,
    );
    expect(find.byType(ResetPasswordPage), findsNothing);
  });

  testWidgets('a wrong code is cleared; the right code opens password reset', (
    tester,
  ) async {
    final checked = <String>[];
    await openCodePage(
      tester,
      AppModules(
        auth: AuthModule(
          onVerifyResetCode: (value, code) async {
            checked.add('$value:$code');
            return code == '4321';
          },
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), '1111');
    await tester.pump();
    await tester.pump();

    expect(find.text('Код буруу байна. Дахин оролдоно уу.'), findsOneWidget);
    expect(codeController(tester).text, isEmpty);

    await tester.enterText(find.byType(TextField), '4321');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));

    expect(checked, ['$email:1111', '$email:4321']);
    expect(find.byType(ResetPasswordPage), findsOneWidget);
  });

  testWidgets('code page fits a narrow phone', (tester) async {
    tester.view.physicalSize = const Size(280, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await openCodePage(tester);

    expect(tester.takeException(), isNull);
  });
}
