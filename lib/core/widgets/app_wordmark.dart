import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

class AppWordmark extends StatelessWidget {
  const AppWordmark({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Novelle',
      excludeSemantics: true,
      child: const Text(
        'Novelle',
        style: TextStyle(
          color: AppColors.gold,
          fontSize: 21,
          fontStyle: FontStyle.italic,
          fontWeight: FontWeight.w600,
          height: 1,
        ),
      ),
    );
  }
}
