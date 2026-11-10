import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_colors.dart';

/// One box per digit, backed by a single invisible [TextField] so typing,
/// deleting, pasting and one-time-code autofill behave like a normal field.
class PinCodeField extends StatelessWidget {
  const PinCodeField({
    super.key,
    required this.controller,
    required this.focusNode,
    this.length = 4,
    this.hasError = false,
    this.readOnly = false,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final int length;
  final bool hasError;
  final bool readOnly;
  final ValueChanged<String>? onSubmitted;

  static const _gap = 12.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final boxSize = math.min(
          60.0,
          (constraints.maxWidth - _gap * (length - 1)) / length,
        );
        return Stack(
          children: [
            ListenableBuilder(
              listenable: Listenable.merge([controller, focusNode]),
              builder: (context, _) {
                final code = controller.text;
                return ExcludeSemantics(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var index = 0; index < length; index++) ...[
                        if (index > 0) const SizedBox(width: _gap),
                        _PinBox(
                          size: boxSize,
                          digit: index < code.length ? code[index] : null,
                          isActive: focusNode.hasFocus && index == code.length,
                          hasError: hasError,
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
            Positioned.fill(
              child: Semantics(
                label: '$length оронтой баталгаажуулах код',
                child: Opacity(
                  opacity: 0,
                  alwaysIncludeSemantics: true,
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    readOnly: readOnly,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(length),
                    ],
                    showCursor: false,
                    enableInteractiveSelection: false,
                    onSubmitted: onSubmitted,
                    style: const TextStyle(color: Colors.transparent),
                    decoration: const InputDecoration(
                      filled: false,
                      isCollapsed: true,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _PinBox extends StatelessWidget {
  const _PinBox({
    required this.size,
    required this.digit,
    required this.isActive,
    required this.hasError,
  });

  final double size;
  final String? digit;
  final bool isActive;
  final bool hasError;

  @override
  Widget build(BuildContext context) {
    final borderColor = hasError
        ? AppColors.danger
        : isActive
        ? AppColors.gold
        : digit != null
        ? AppColors.labelGold
        : AppColors.fieldBorder;
    return AnimatedContainer(
      duration: Duration(
        milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 150,
      ),
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.socialButton,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: borderColor,
          width: isActive || hasError ? 1.6 : 1,
        ),
        boxShadow: [
          if (isActive)
            BoxShadow(
              color: AppColors.gold.withValues(alpha: .22),
              blurRadius: 14,
            ),
        ],
      ),
      child: Text(
        digit ?? '',
        style: TextStyle(
          color: AppColors.heading,
          fontSize: size * .42,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
