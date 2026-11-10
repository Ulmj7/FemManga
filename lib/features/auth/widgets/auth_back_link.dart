import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

class AuthBackLink extends StatelessWidget {
  const AuthBackLink({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: TextButton.icon(
        onPressed: onPressed,
        icon: const Icon(Icons.arrow_back, size: 18),
        label: Text(label),
        style: TextButton.styleFrom(
          foregroundColor: AppColors.formSecondary,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          textStyle: Theme.of(context).textTheme.labelLarge
              ?.copyWith(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
