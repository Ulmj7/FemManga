import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/app_primary_button.dart';
import '../../../core/widgets/app_text_field.dart';
import '../auth_navigation.dart';
import '../auth_routes.dart';
import '../domain/auth_failure.dart';
import '../auth_validators.dart';
import '../widgets/auth_back_link.dart';
import '../widgets/auth_scaffold.dart';

typedef PasswordResetHandler = Future<void> Function(String email);

class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key, this.onRequestPasswordReset});

  final PasswordResetHandler? onRequestPasswordReset;

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _emailFocusNode = FocusNode();
  bool _isSubmitting = false;
  bool _submitted = false;

  @override
  void dispose() {
    _emailController.dispose();
    _emailFocusNode.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;

    final email = _emailController.text.trim();
    setState(() => _submitted = true);
    if (!_formKey.currentState!.validate()) {
      _emailFocusNode.requestFocus();
      return;
    }
    FocusScope.of(context).unfocus();

    final onRequestPasswordReset = widget.onRequestPasswordReset;
    if (onRequestPasswordReset == null) {
      _showMessage('Нууц үг сэргээх үйлчилгээ одоогоор холбогдоогүй байна.');
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await onRequestPasswordReset(email);
      if (mounted) {
        context.push(AuthRoutes.verifyResetCodeLocation(email));
      }
    } catch (error) {
      if (mounted) {
        _showMessage(
          authErrorMessage(
            error,
            'Код илгээхэд алдаа гарлаа. Дахин оролдоно уу.',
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
    return Form(
      key: _formKey,
      autovalidateMode: _submitted
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled,
      child: AuthScaffold(
        title: 'Нууц үг сэргээх',
        description: 'Бүртгэлтэй имэйл хаягаа оруул. Хэрэв бүртгэлтэй бол баталгаажуулах код очно.',
        children: [
          AppTextField(
            label: 'Имэйл хаяг',
            hint: 'name@example.com',
            icon: Icons.mail_outline,
            controller: _emailController,
            focusNode: _emailFocusNode,
            readOnly: _isSubmitting,
            autofillHints: const [AutofillHints.email],
            validator: (value) => AuthValidators.isValidEmail(value ?? '')
                ? null
                : 'Зөв имэйл хаяг оруулна уу.',
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            autocorrect: false,
            enableSuggestions: false,
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 28),
          AppPrimaryButton(
            label: 'Код илгээх',
            onPressed: _submit,
            isLoading: _isSubmitting,
          ),
          const SizedBox(height: 20),
          AuthBackLink(
            label: 'Нэвтрэх рүү буцах',
            onPressed: () => AuthNavigation.returnToLogin(context),
          ),
        ],
      ),
    );
  }
}
