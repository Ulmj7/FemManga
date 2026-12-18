import 'package:flutter/material.dart';

import '../../../../core/app_theme.dart';

/// Banner shown at the top of Home when the catalog feed fails to load.
class HomeFeedError extends StatelessWidget {
  const HomeFeedError({super.key, this.message, this.onRetry});

  final String? message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: .82),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.homeCardBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            const Icon(Icons.cloud_off_rounded, color: AppColors.muted),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message ?? 'Контент ачаалж чадсангүй.',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            if (onRetry != null)
              TextButton(
                onPressed: onRetry,
                child: const Text('Дахин оролдох'),
              ),
          ],
        ),
      ),
    ),
  );
}
