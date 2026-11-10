import 'package:dollsmanga_mobile_app/features/auth/auth_routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_dolls_app.dart';

void main() {
  for (final route in [
    AuthRoutes.login,
    AuthRoutes.register,
    AuthRoutes.forgotPassword,
  ]) {
    testWidgets(
      '$route supports large text and the keyboard on a narrow phone',
      (tester) async {
        tester.view.physicalSize = const Size(280, 700);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetViewInsets);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpDollsApp(tester, initialLocation: route);
        expect(tester.takeException(), isNull);

        final lastInput = find.byType(TextField).last;
        await tester.ensureVisible(lastInput);
        await tester.showKeyboard(lastInput);
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.pumpAndSettle();
        await tester.ensureVisible(lastInput);
        expect(tester.getRect(lastInput).bottom, lessThanOrEqualTo(400));

        final submit = find.byType(ElevatedButton);
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(SnackBar), findsNothing);
        expect(
          tester
              .widget<TextField>(find.byType(TextField).first)
              .focusNode!
              .hasFocus,
          isTrue,
        );
      },
    );

    testWidgets('$route has named inputs and accessible touch targets', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final semantics = tester.ensureSemantics();
      try {
        await pumpDollsApp(tester, initialLocation: route);
        for (final field in find.byType(TextField).evaluate()) {
          final finder = find.byWidget(field.widget);
          await tester.ensureVisible(finder);
          await tester.pumpAndSettle();
          expect(
            tester.getSemantics(finder).getSemanticsData().label,
            isNotEmpty,
          );
          expect((field.widget as TextField).autofillHints, isNotEmpty);
        }
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        final submit = find.byType(ElevatedButton);
        await tester.ensureVisible(submit);
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      } finally {
        semantics.dispose();
      }
    });
  }
}
