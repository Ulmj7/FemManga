import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/widgets/app_primary_button.dart';
import '../../../core/widgets/app_text_field.dart';
import '../auth_navigation.dart';
import '../domain/auth_failure.dart';
import '../auth_validators.dart';
import '../domain/password_policy.dart';
import '../widgets/auth_footer.dart';
import '../widgets/auth_scaffold.dart';
import '../widgets/password_requirements_panel.dart';

typedef RegisterHandler = Future<void> Function(
  String username,
  String email,
  String password,
);

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key, this.onRegister});

  final RegisterHandler? onRegister;

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _nameFocusNode = FocusNode();
  final _emailFocusNode = FocusNode();
  final _passwordFocusNode = FocusNode();
  final _confirmPasswordFocusNode = FocusNode();
  bool _isSubmitting = false;
  bool _submitted = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _nameFocusNode.dispose();
    _emailFocusNode.dispose();
    _passwordFocusNode.dispose();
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

    final username = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    setState(() => _submitted = true);
    if (!_formKey.currentState!.validate()) {
      final focus = !AuthValidators.isValidName(username)
          ? _nameFocusNode
          : !AuthValidators.isValidEmail(email)
          ? _emailFocusNode
          : !PasswordPolicy.isValid(password)
          ? _passwordFocusNode
          : _confirmPasswordFocusNode;
      focus.requestFocus();
      return;
    }
    FocusScope.of(context).unfocus();

    final onRegister = widget.onRegister;
    if (onRegister == null) {
      _showMessage('Бүртгүүлэх үйлчилгээ одоогоор холбогдоогүй байна.');
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await onRegister(username, email, password);
      TextInput.finishAutofillContext();
    } catch (error) {
      if (mounted) {
        _showMessage(
          authErrorMessage(
            error,
            'Бүртгүүлэхэд алдаа гарлаа. Дахин оролдоно уу.',
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  void _openLogin() {
    AuthNavigation.returnToLogin(context);
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      autovalidateMode: _submitted
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled,
      child: AuthScaffold(
        title: 'Бүртгүүлэх',
        description: 'Имэйл хаягаараа шинэ бүртгэл үүсгэнэ үү.',
        children: [
          AppTextField(
            label: 'Хэрэглэгчийн нэр',
            hint: 'Хэрэглэгчийн нэр',
            icon: Icons.person_outline,
            controller: _nameController,
            focusNode: _nameFocusNode,
            readOnly: _isSubmitting,
            autofillHints: const [AutofillHints.newUsername],
            validator: (value) => AuthValidators.isValidName(value ?? '')
                ? null
                : (value ?? '').trim().length > AuthValidators.nameMaximum
                ? 'Нэр хамгийн ихдээ ${AuthValidators.nameMaximum} тэмдэгт байх ёстой.'
                : 'Нэр хамгийн багадаа ${AuthValidators.nameMinimum} тэмдэгт байх ёстой.',
            keyboardType: TextInputType.name,
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => _emailFocusNode.requestFocus(),
          ),
          const SizedBox(height: 20),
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
            textInputAction: TextInputAction.next,
            autocorrect: false,
            enableSuggestions: false,
            onSubmitted: (_) => _passwordFocusNode.requestFocus(),
          ),
          const SizedBox(height: 20),
          AppTextField(
            label: 'Нууц үг',
            hint: 'Нууц үг үүсгэх',
            icon: Icons.lock_outline,
            controller: _passwordController,
            focusNode: _passwordFocusNode,
            readOnly: _isSubmitting,
            autofillHints: const [AutofillHints.newPassword],
            validator: (value) => PasswordPolicy.isValid(value ?? '')
                ? null
                : 'Нууц үгийн 5 шаардлагыг хангана уу.',
            obscureText: true,
            enableSuggestions: false,
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => _confirmPasswordFocusNode.requestFocus(),
          ),
          const SizedBox(height: 12),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _passwordController,
            builder: (context, value, child) =>
                PasswordRequirementsPanel(password: value.text),
          ),
          const SizedBox(height: 20),
          AppTextField(
            label: 'Нууц үг давтах',
            hint: 'Нууц үгээ дахин оруулна уу',
            icon: Icons.lock_outline,
            controller: _confirmPasswordController,
            focusNode: _confirmPasswordFocusNode,
            readOnly: _isSubmitting,
            autofillHints: const [AutofillHints.newPassword],
            validator: (value) => value == null || value.isEmpty
                ? 'Нууц үгээ дахин оруулна уу.'
                : value != _passwordController.text
                ? 'Нууц үг таарахгүй байна.'
                : null,
            obscureText: true,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 28),
          AppPrimaryButton(
            label: 'Бүртгүүлэх',
            onPressed: _submit,
            isLoading: _isSubmitting,
          ),
          const SizedBox(height: 20),
          AuthFooter(
            prompt: 'Бүртгэлтэй юу?',
            actionLabel: 'Нэвтрэх',
            onPressed: _openLogin,
          ),
        ],
      ),
    );
  }
}
