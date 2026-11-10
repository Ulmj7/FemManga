import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'auth_routes.dart';
import 'auth_session.dart';
import 'domain/auth_failure.dart';

export 'auth_session.dart';

abstract final class AuthNavigation {
  static Future<void> signOut(BuildContext context, WidgetRef ref) async {
    final session = ref.read(authSessionProvider);
    if (session.loggingOut) return;
    try {
      await session.signOut();
      if (context.mounted) context.go(AuthRoutes.login);
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                authErrorMessage(
                  error,
                  'Гарахад алдаа гарлаа. Дахин оролдоно уу.',
                ),
              ),
            ),
          );
      }
    }
  }

  static void back(
    BuildContext context, {
    String fallbackLocation = AuthRoutes.login,
  }) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(fallbackLocation);
    }
  }

  static void returnToLogin(BuildContext context) => back(context);
}
