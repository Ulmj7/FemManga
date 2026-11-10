import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// The COIN balance within the identity header: the app's only currency.
class ProfileBalances extends StatelessWidget {
  const ProfileBalances({super.key, required this.coins});

  final int coins;

  @override
  Widget build(BuildContext context) {
    final amount = coins.toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return Semantics(
      key: const ValueKey('profile-coin-balance'),
      container: true,
      label: 'COIN, $amount.',
      child: ExcludeSemantics(
        child: SizedBox(
          width: double.infinity,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Icon(
                  Icons.toll_rounded,
                  size: 20,
                  color: AppColors.goldLight,
                ),
                Text(
                  amount,
                  style: const TextStyle(
                    color: AppColors.goldLight,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const Text(
                  'Coin',
                  style: TextStyle(
                    color: AppColors.formSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
