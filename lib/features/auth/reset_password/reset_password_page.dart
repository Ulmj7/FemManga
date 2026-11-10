import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_primary_button.dart';
import '../../../core/widgets/app_text_field.dart';
import '../auth_routes.dart';
import '../domain/auth_failure.dart';
import '../domain/password_policy.dart';
import '../widgets/auth_scaffold.dart';
import '../widgets/password_requirements_panel.dart';

typedef PasswordUpdateHandler = Future<void> Function(
  String email,
  String newPassword,
);

/// Final password-recovery step.
///
/// A successful backend handler is required before claiming a password change.
class ResetPasswordPage extends StatefulWidget {
  const ResetPasswordPage({
    super.key,
    required this.email,
    this.onUpdatePassword,
  });

  final String email;
  final PasswordUpdateHandler? onUpdatePassword;

  @override
  State<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends State<ResetPasswordPage> {
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _confirmPasswordFocusNode = FocusNode();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _confirmPasswordFocusNode.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;

    FocusScope.of(context).unfocus();
    final password = _passwordController.text;
    if (!PasswordPolicy.isValid(password)) {
      _showMessage('Нууц үгийн 5 шаардлагыг хангана уу.');
      return;
    }
    if (password != _confirmPasswordController.text) {
      _showMessage('Нууц үг таарахгүй байна.');
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final action = widget.onUpdatePassword;
      if (action == null) {
        throw const AuthFailure(
          'Нууц үг шинэчлэх үйлчилгээ одоогоор холбогдоогүй байна.',
        );
      }
      await action(widget.email, password);
      if (!mounted) return;
      _showMessage('Нууц үг амжилттай шинэчлэгдлээ.');
      context.go(AuthRoutes.login);
    } catch (error) {
      if (mounted) {
        _showMessage(
          authErrorMessage(
            error,
            'Нууц үг шинэчлэхэд алдаа гарлаа. Дахин оролдоно уу.',
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final destination = widget.email.isEmpty ? 'таны бүртгэл' : widget.email;
    return AuthScaffold(
      title: 'Шинэ нууц үг үүсгэх',
      titleSpacing: 8,
      children: [
        Text(
          '$destination хаягийн шинэ нууц үгийг үүсгэнэ үү.',
          style: const TextStyle(
            color: AppColors.muted,
            fontSize: 13,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 22),
        AppTextField(
          label: 'ШИНЭ НУУЦ ҮГ',
          hint: '••••••••',
          icon: Icons.lock_outline,
          controller: _passwordController,
          obscureText: true,
          enableSuggestions: false,
          textInputAction: TextInputAction.next,
          onSubmitted: (_) => _confirmPasswordFocusNode.requestFocus(),
        ),
        const SizedBox(height: 8),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _passwordController,
          builder: (context, value, child) =>
              PasswordRequirementsPanel(password: value.text),
        ),
        const SizedBox(height: 18),
        AppTextField(
          label: 'ШИНЭ НУУЦ ҮГЭЭ ДАВТАНА УУ',
          hint: '••••••••',
          icon: Icons.lock_outline,
          controller: _confirmPasswordController,
          focusNode: _confirmPasswordFocusNode,
          obscureText: true,
          enableSuggestions: false,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 20),
        AppPrimaryButton(
          label: 'Нууц үг шинэчлэх',
          onPressed: _submit,
          isLoading: _isSubmitting,
        ),
      ],
    );
  }
}
