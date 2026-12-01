import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

class AppWordmark extends StatelessWidget {
  const AppWordmark({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'FemManga',
      excludeSemantics: true,
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Fem',
            style: TextStyle(
              color: AppColors.heading,
              fontSize: 21,
              fontStyle: FontStyle.italic,
              fontWeight: FontWeight.w600,
              height: 1,
            ),
          ),
          SizedBox(width: 2),
          Text(
            'Manga',
            style: TextStyle(
              color: AppColors.gold,
              fontSize: 12,
              fontWeight: FontWeight.w900,
              letterSpacing: 3.3,
              height: 1,
            ),
          ),
        ],
      ),
    );
  }
}
