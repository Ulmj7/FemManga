import 'package:flutter/material.dart';

import '../../../core/app_theme.dart';
import '../../../core/media/cover_image_provider.dart';
import 'theater_item.dart';

class TheaterPosterCard extends StatelessWidget {
  const TheaterPosterCard({super.key, required this.item});

  final TheaterItem item;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth > 550;
      return DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xFF0F0B14),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: const Color(0xFFDBB482), width: 2),
          boxShadow: const [
            BoxShadow(
              color: Color(0xC9000000),
              blurRadius: 18,
              spreadRadius: 5,
            ),
            BoxShadow(color: Color(0x65E6A578), blurRadius: 35),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Stack(
              fit: StackFit.expand,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [item.fallbackColorTo, item.fallbackColorFrom],
                    ),
                  ),
                ),
                if (item.posterAssetPath case final String path)
                  Align(
                    alignment: Alignment.centerRight,
                    child: FractionallySizedBox(
                      widthFactor: wide ? .66 : .68,
                      heightFactor: 1,
                      child: Image(
                        image: coverImageProvider(path),
                        fit: BoxFit.cover,
                        alignment: const Alignment(0, -.46),
                        excludeFromSemantics: true,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Color(0xFF130C18),
                        Color(0xFF201221),
                        Color(0xC7221424),
                        Color(0x10221424),
                      ],
                      stops: [0, .32, .54, .94],
                    ),
                  ),
                ),
                if (!item.placeholder)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: wide ? .55 : .61,
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: wide ? 34 : 14,
                        ),
                        child: ExcludeSemantics(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Онцлох бүтээл',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: AppColors.goldLight,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Flexible(
                                child: Text(
                                  item.title,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: AppColors.heading,
                                    fontSize: wide ? 38 : 22,
                                    fontWeight: FontWeight.w800,
                                    height: 1.12,
                                    letterSpacing: -.4,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Дэлгэрэнгүй →',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: AppColors.goldLight,
                                  fontSize: wide ? 15 : 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
