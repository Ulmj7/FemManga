import 'package:flutter/material.dart';

import '../../../core/app_theme.dart';
import '../../../core/media/cover_image_provider.dart';
import 'theater_item.dart';

class TheaterPosterCard extends StatelessWidget {
  const TheaterPosterCard({
    super.key,
    required this.item,
    this.dim = 0,
    this.active = false,
  });
  final TheaterItem item;
  final double dim;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [item.fallbackColorFrom, item.fallbackColorTo],
        ),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.goldShadow,
            AppColors.gold,
            AppColors.goldLight,
            AppColors.gold,
            AppColors.goldShadow,
          ],
          stops: [0, .3, .5, .7, 1],
        ),
        boxShadow: [
          const BoxShadow(
            color: Color(0x8C000000),
            blurRadius: 40,
            offset: Offset(0, 14),
          ),
          if (active)
            BoxShadow(
              color: AppColors.gold.withValues(alpha: .45),
              blurRadius: 26,
            ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(9),
          child: Stack(
            fit: StackFit.expand,
            children: [
              fallback,
              if (item.posterAssetPath case final String path)
                Image(
                  image: coverImageProvider(path),
                  fit: BoxFit.cover,
                  excludeFromSemantics: true,
                  errorBuilder: (_, error, stack) => fallback,
                ),
              if (dim > 0)
                ColoredBox(color: Colors.black.withValues(alpha: dim)),
            ],
          ),
        ),
      ),
    );
  }
}
