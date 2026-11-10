import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/manga.dart';
import '../manga_labels.dart';
import 'manga_cover.dart';
import 'manga_status_badge.dart';

class MangaListCard extends StatelessWidget {
  const MangaListCard({super.key, required this.manga, this.onTap});

  final Manga manga;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // The live API sends no rating and no total on lists: show only real numbers.
    final stats = [
      if (manga.chapterCount > 0) '${manga.chapterCount} бүлэг',
      if (manga.rating > 0) '★ ${manga.rating.toStringAsFixed(1)}',
    ].join('  ·  ');
    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 300;
        return Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: Ink(
              height: 132,
              decoration: BoxDecoration(
                color: AppColors.socialButton,
                border: Border.all(color: AppColors.fieldBorder),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Padding(
                padding: const EdgeInsets.all(9),
                child: Row(
                  children: [
                    SizedBox(
                      width: 79,
                      height: double.infinity,
                      child: MangaCover(manga: manga, borderRadius: 8),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            manga.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.heading,
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              height: 1.15,
                            ),
                          ),
                          if (!isCompact) ...[
                            const SizedBox(height: 3),
                            Text(
                              manga.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.muted,
                                fontSize: 10,
                              ),
                            ),
                          ],
                          const Spacer(),
                          MangaStatusBadge(
                            status: manga.status,
                            label: manga.serverStatus?.name,
                          ),
                          const SizedBox(height: 5),
                          Text(
                            manga.genres
                                .map((genre) => genre.label)
                                .join(' • '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontSize: 10,
                            ),
                          ),
                          if (stats.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              stats,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.gold,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
