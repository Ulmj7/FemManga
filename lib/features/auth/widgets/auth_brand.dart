import 'package:flutter/material.dart';

import '../../../core/widgets/app_wordmark.dart';

/// Text-only team branding used by auth recovery screens.
class AuthBrand extends StatelessWidget {
  const AuthBrand({super.key});

  @override
  Widget build(BuildContext context) {
    return const FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: AppWordmark(),
    );
  }
}
