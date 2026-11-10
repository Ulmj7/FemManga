import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_primary_button.dart';
import '../../../core/widgets/app_text_field.dart';
import '../auth_routes.dart';
import '../domain/auth_failure.dart';
import '../auth_validators.dart';
import '../widgets/auth_footer.dart';
import '../widgets/auth_scaffold.dart';
import 'widgets/auth_divider.dart';
import 'widgets/google_sign_in_button.dart';

typedef LoginHandler = Future<void> Function(String email, String password);
typedef GoogleLoginHandler = Future<void> Function();

enum _AuthAction { password, google }

class LoginPage extends StatefulWidget {
  const LoginPage({
    super.key,
    this.onLogin,
    this.onGoogleLogin,
    this.onForgotPassword,
    this.onCreateAccount,
    this.showBackButton = true,
  });

  final LoginHandler? onLogin;
  final GoogleLoginHandler? onGoogleLogin;
  final VoidCallback? onForgotPassword;
  final VoidCallback? onCreateAccount;
  final bool showBackButton;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _emailFocusNode = FocusNode();
  final _passwordFocusNode = FocusNode();
  _AuthAction? _activeAction;
  bool _submitted = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocusNode.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _submit() async {
    if (_activeAction != null) return;

    final email = _emailController.text.trim();
    setState(() => _submitted = true);
    if (!_formKey.currentState!.validate()) {
      (AuthValidators.isValidEmail(email)
              ? _passwordFocusNode
              : _emailFocusNode)
          .requestFocus();
      return;
    }
    FocusScope.of(context).unfocus();

    final onLogin = widget.onLogin;
    if (onLogin == null) {
      _showMessage('Нэвтрэх үйлчилгээ одоогоор холбогдоогүй байна.');
      return;
    }

    await _runAuthAction(
      _AuthAction.password,
      () => onLogin(email, _passwordController.text),
      'Нэвтрэхэд алдаа гарлаа. Дахин оролдоно уу.',
    );
  }

  Future<void> _loginWithGoogle() async {
    if (_activeAction != null) return;

    final onGoogleLogin = widget.onGoogleLogin;
    if (onGoogleLogin == null) {
      _showMessage('Google-ээр нэвтрэх үйлчилгээ одоогоор холбогдоогүй байна.');
      return;
    }

    await _runAuthAction(
      _AuthAction.google,
      onGoogleLogin,
      'Google-ээр нэвтрэхэд алдаа гарлаа. Дахин оролдоно уу.',
    );
  }

  Future<void> _runAuthAction(
    _AuthAction action,
    Future<void> Function() handler,
    String errorMessage,
  ) async {
    setState(() => _activeAction = action);
    try {
      await handler();
      if (action == _AuthAction.password) TextInput.finishAutofillContext();
    } catch (error) {
      if (mounted) {
        _showMessage(authErrorMessage(error, errorMessage));
      }
    } finally {
      if (mounted) {
        setState(() => _activeAction = null);
      }
    }
  }

  void _openForgotPassword() {
    final action = widget.onForgotPassword;
    if (action != null) {
      action();
    } else {
      context.push(AuthRoutes.forgotPassword);
    }
  }

  void _openCreateAccount() {
    final action = widget.onCreateAccount;
    if (action != null) {
      action();
    } else {
      context.push(AuthRoutes.register);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      autovalidateMode: _submitted
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled,
      child: AuthScaffold(
        showBackButton: widget.showBackButton,
        title: 'Нэвтрэх',
        description: 'Тавтай морил. Бүртгэлээрээ нэвтэрнэ үү.',
        children: [
          AppTextField(
            label: 'Имэйл хаяг',
            hint: 'name@example.com',
            icon: Icons.mail_outline,
            controller: _emailController,
            focusNode: _emailFocusNode,
            readOnly: _activeAction != null,
            autofillHints: const [AutofillHints.username, AutofillHints.email],
            validator: (value) => AuthValidators.isValidEmail(value ?? '')
                ? null
                : 'Зөв имэйл хаяг оруулна уу.',
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autocorrect: false,
            enableSuggestions: false,
            onSubmitted: (_) => _passwordFocusNode.requestFocus(),
          ),
          const SizedBox(height: 20),
          AppTextField(
            label: 'Нууц үг',
            hint: 'Нууц үгээ оруулна уу',
            icon: Icons.lock_outline,
            controller: _passwordController,
            focusNode: _passwordFocusNode,
            readOnly: _activeAction != null,
            autofillHints: const [AutofillHints.password],
            validator: (value) =>
                value == null || value.isEmpty ? 'Нууц үгээ оруулна уу.' : null,
            obscureText: true,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _openForgotPassword,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.gold,
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 12,
                ),
              ),
              child: const Text(
                'Нууц үгээ мартсан?',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
            ),
          ),
          const SizedBox(height: 16),
          AppPrimaryButton(
            label: 'Нэвтрэх',
            onPressed: _submit,
            isLoading: _activeAction == _AuthAction.password,
            isEnabled: _activeAction == null,
          ),
          const SizedBox(height: 24),
          const AuthDivider(),
          const SizedBox(height: 24),
          GoogleSignInButton(
            onPressed: _loginWithGoogle,
            isLoading: _activeAction == _AuthAction.google,
            isEnabled: _activeAction == null,
          ),
          const SizedBox(height: 24),
          AuthFooter(
            prompt: 'Бүртгэлгүй юу?',
            actionLabel: 'Шинээр бүртгүүлэх',
            onPressed: _openCreateAccount,
          ),
        ],
      ),
    );
  }
}
