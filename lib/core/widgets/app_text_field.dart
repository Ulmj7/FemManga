import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    required this.label,
    required this.hint,
    required this.icon,
    required this.controller,
    this.trailing,
    this.focusNode,
    this.height = 56,
    this.labelSpacing = 8,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.obscureText = false,
    this.onSubmitted,
    this.validator,
    this.autofillHints,
    this.readOnly = false,
  });

  final String label;
  final String hint;
  final IconData icon;
  final TextEditingController controller;
  final Widget? trailing;
  final FocusNode? focusNode;
  final double height;
  final double labelSpacing;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final bool autocorrect;
  final bool enableSuggestions;
  final bool obscureText;
  final ValueChanged<String>? onSubmitted;
  final FormFieldValidator<String>? validator;
  final Iterable<String>? autofillHints;
  final bool readOnly;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  bool _showPassword = false;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: color, width: width),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            ExcludeSemantics(
              child: Text(
                widget.label,
                style: const TextStyle(
                  color: AppColors.text,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            ?widget.trailing,
          ],
        ),
        SizedBox(height: widget.labelSpacing),
        Semantics(
          label: widget.label,
          child: TextFormField(
            controller: widget.controller,
            focusNode: widget.focusNode,
            keyboardType: widget.keyboardType,
            textInputAction: widget.textInputAction,
            textCapitalization: widget.textCapitalization,
            autocorrect: !widget.obscureText && widget.autocorrect,
            enableSuggestions: !widget.obscureText && widget.enableSuggestions,
            enableIMEPersonalizedLearning: !widget.obscureText,
            obscureText: widget.obscureText && !_showPassword,
            readOnly: widget.readOnly,
            autofillHints: widget.autofillHints,
            validator: widget.validator,
            onFieldSubmitted: widget.onSubmitted,
            style: const TextStyle(color: AppColors.text, fontSize: 16),
            decoration: InputDecoration(
              constraints: BoxConstraints(minHeight: widget.height),
              hintText: widget.hint,
              hintStyle: const TextStyle(
                color: AppColors.formSecondary,
                fontSize: 16,
                fontWeight: FontWeight.w400,
              ),
              prefixIcon: Icon(
                widget.icon,
                color: AppColors.formSecondary,
                size: 20,
              ),
              prefixIconConstraints: const BoxConstraints(minWidth: 48),
              suffixIcon: widget.obscureText
                  ? IconButton(
                      onPressed: widget.readOnly
                          ? null
                          : () =>
                                setState(() => _showPassword = !_showPassword),
                      tooltip: _showPassword
                          ? 'Нууц үг нуух'
                          : 'Нууц үг харуулах',
                      color: AppColors.formSecondary,
                      icon: Icon(
                        _showPassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 20,
                      ),
                    )
                  : null,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 16,
              ),
              errorMaxLines: 3,
              errorStyle: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 13,
              ),
              enabledBorder: border(AppColors.outline),
              focusedBorder: border(AppColors.gold, 2),
              errorBorder: border(Theme.of(context).colorScheme.error),
              focusedErrorBorder: border(
                Theme.of(context).colorScheme.error,
                2,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
