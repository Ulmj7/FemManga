import 'dart:async';

import 'package:dollsmanga_mobile_app/app/app_modules.dart';
import 'package:dollsmanga_mobile_app/features/auth/auth_module.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_dolls_app.dart';

void main() {
  Future<void> openForgotPasswordPage(
    WidgetTester tester,
    AppModules modules,
  ) async {
    await pumpDollsApp(
      tester,
      modules: modules,
      initialLocation: AuthModule.loginRoute,
    );
    await tester.tap(find.widgetWithText(TextButton, 'Нууц үгээ мартсан?'));
    await tester.pumpAndSettle();
  }

  testWidgets('forgot-password link opens the page and returns to login', (
    tester,
  ) async {
    await openForgotPasswordPage(tester, const AppModules());

    expect(find.text('Нууц үг сэргээх'), findsOneWidget);
    expect(
      find.text(
        'Бүртгэлтэй имэйл хаягаа оруул. Хэрэв бүртгэлтэй бол баталгаажуулах код очно.',
      ),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Код илгээх'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Нэвтрэх рүү буцах'));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNWidgets(2));
  });

  testWidgets('reset request validates and forwards the email', (tester) async {
    String? submittedEmail;
    await openForgotPasswordPage(
      tester,
      AppModules(
        auth: AuthModule(
          onRequestPasswordReset: (email) async {
            submittedEmail = email;
          },
        ),
      ),
    );

    await tester.tap(find.widgetWithText(ElevatedButton, 'Код илгээх'));
    await tester.pump();
    expect(find.text('Зөв имэйл хаяг оруулна уу.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '  name@example.com  ');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Код илгээх'));
    await tester.pump();

    expect(submittedEmail, 'name@example.com');
    expect(find.text('Код баталгаажуулах'), findsOneWidget);
    expect(find.textContaining('name@example.com'), findsOneWidget);
  });

  testWidgets('pending reset request disables duplicate submissions', (
    tester,
  ) async {
    final pendingRequest = Completer<void>();
    var requestCount = 0;
    await openForgotPasswordPage(
      tester,
      AppModules(
        auth: AuthModule(
          onRequestPasswordReset: (email) {
            requestCount++;
            return pendingRequest.future;
          },
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'name@example.com');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Код илгээх'));
    await tester.pump();

    expect(requestCount, 1);
    expect(
      tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
      isNull,
    );

    pendingRequest.complete();
    await tester.pump();
    expect(
      tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
      isNotNull,
    );
  });

  testWidgets('forgot-password layout fits a narrow phone', (tester) async {
    tester.view.physicalSize = const Size(280, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await openForgotPasswordPage(tester, const AppModules());

    expect(tester.takeException(), isNull);
  });

  testWidgets('disconnected recovery does not claim to send a code', (
    tester,
  ) async {
    await openForgotPasswordPage(tester, const AppModules());
    await tester.enterText(find.byType(TextField), 'name@example.com');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Код илгээх'));
    await tester.pumpAndSettle();
    expect(
      find.text('Нууц үг сэргээх үйлчилгээ одоогоор холбогдоогүй байна.'),
      findsOneWidget,
    );
    expect(find.text('Код баталгаажуулах'), findsNothing);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'name@example.com',
    );
  });

  testWidgets('failed recovery retains email and permits retry', (
    tester,
  ) async {
    var attempts = 0;
    await openForgotPasswordPage(
      tester,
      AppModules(
        auth: AuthModule(
          onRequestPasswordReset: (_) async {
            attempts++;
            throw StateError('offline');
          },
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'name@example.com');
    final submit = find.widgetWithText(ElevatedButton, 'Код илгээх');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(
      find.text('Код илгээхэд алдаа гарлаа. Дахин оролдоно уу.'),
      findsOneWidget,
    );
    expect(find.text('Код баталгаажуулах'), findsNothing);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'name@example.com',
    );
    await tester.tap(submit);
    await tester.pump();
    expect(attempts, 2);
  });
}
