import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_module.dart';
import '../admin/admin_routes.dart';
import '../home/home_routes.dart';
import 'application/mobile_auth_controller.dart';
import 'login/login_page.dart';
import 'auth_routes.dart';
import 'auth_session.dart';
import 'forgot_password/forgot_password_page.dart';
import 'register/register_page.dart';
import 'reset_password/reset_password_page.dart';
import 'verify_code/verify_reset_code_page.dart';

class AuthModule extends AppModule {
  const AuthModule({
    this.onLogin,
    this.onGoogleLogin,
    this.onForgotPassword,
    this.onCreateAccount,
    this.onRegister,
    this.onRequestPasswordReset,
    this.onVerifyResetCode,
    this.onUpdatePassword,
    this.mobileAuth,
  });

  /// [googleIdToken] asks the native Google SDK for a fresh ID token on every
  /// call (the server takes each one once) and throws an [AuthFailure] when the
  /// user cancels. Without it the Google button says the service is not
  /// connected.
  factory AuthModule.connected(
    MobileAuthController auth, {
    Future<String> Function()? googleIdToken,
  }) => AuthModule(
    mobileAuth: auth,
    onLogin: auth.signIn,
    onGoogleLogin: googleIdToken == null
        ? null
        : () async => auth.signInWithGoogle(await googleIdToken()),
    onRegister: auth.signUp,
    onRequestPasswordReset: auth.requestPasswordReset,
    onVerifyResetCode: auth.verifyResetCode,
    onUpdatePassword: auth.updatePassword,
  );

  static const loginRoute = AuthRoutes.login;
  static const registerRoute = AuthRoutes.register;
  static const forgotPasswordRoute = AuthRoutes.forgotPassword;
  static const verifyResetCodeRoute = AuthRoutes.verifyResetCode;
  static const resetPasswordRoute = AuthRoutes.resetPassword;

  final MobileAuthController? mobileAuth;
  final LoginHandler? onLogin;
  final GoogleLoginHandler? onGoogleLogin;
  final VoidCallback? onForgotPassword;
  final VoidCallback? onCreateAccount;
  final RegisterHandler? onRegister;
  final PasswordResetHandler? onRequestPasswordReset;
  final ResetCodeVerifier? onVerifyResetCode;
  final PasswordUpdateHandler? onUpdatePassword;

  @override
  List<RouteBase> get routes => [
    GoRoute(
      path: loginRoute,
      builder: (_, _) => Consumer(
        builder: (context, ref, _) => LoginPage(
          showBackButton:
              context.canPop() || !ref.read(authSessionProvider).signedOut,
          onLogin: onLogin == null
              ? null
              : (email, password) => _authenticate(
                  context,
                  ref,
                  () => onLogin!(email, password),
                ),
          onGoogleLogin: onGoogleLogin == null
              ? null
              : () => _authenticate(context, ref, onGoogleLogin!),
          onForgotPassword: onForgotPassword,
          onCreateAccount: onCreateAccount,
        ),
      ),
    ),
    GoRoute(
      path: registerRoute,
      builder: (_, _) => Consumer(
        builder: (context, ref, _) => RegisterPage(
          onRegister: onRegister == null
              ? null
              : (name, email, password) => _authenticate(
                  context,
                  ref,
                  () => onRegister!(name, email, password),
                ),
        ),
      ),
    ),
    GoRoute(
      path: forgotPasswordRoute,
      builder: (_, _) =>
          ForgotPasswordPage(onRequestPasswordReset: onRequestPasswordReset),
    ),
    GoRoute(
      path: verifyResetCodeRoute,
      redirect: (_, state) {
        final auth = mobileAuth;
        return auth != null &&
                !auth.hasResetChallenge(
                  state.uri.queryParameters['email'] ?? '',
                )
            ? forgotPasswordRoute
            : null;
      },
      builder: (_, state) {
        final email = state.uri.queryParameters['email'] ?? '';
        return VerifyResetCodePage(
          email: email,
          codeLifetime:
              mobileAuth?.resetCodeRemaining(email) ??
              const Duration(minutes: 10),
          onVerifyCode: onVerifyResetCode,
          onResendCode: onRequestPasswordReset,
        );
      },
    ),
    GoRoute(
      path: resetPasswordRoute,
      redirect: (_, state) {
        final auth = mobileAuth;
        return auth != null &&
                !auth.canResetPassword(state.uri.queryParameters['email'] ?? '')
            ? forgotPasswordRoute
            : null;
      },
      builder: (_, state) => ResetPasswordPage(
        email: state.uri.queryParameters['email'] ?? '',
        onUpdatePassword: onUpdatePassword,
      ),
    ),
  ];

  Future<void> _authenticate(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function() handler,
  ) async {
    final session = ref.read(authSessionProvider);
    await handler();
    if (!context.mounted) return;
    session.signIn();
    context.go(session.isAdmin ? AdminRoutes.home : HomeRoutes.home);
  }
}
