import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../../core/theme/app_colors.dart';
import '../../../domain/manga.dart';
import '../../manga_labels.dart';
import '../../widgets/manga_cover.dart';

enum CatalogView { grid, list }

/// [width] is the content viewport width before its horizontal padding.
int catalogGridColumns(double width, double textScale) {
  final columns = switch (width) {
    < 340 => 2,
    < 900 => 3,
    _ => 4,
  };
  return textScale >= 1.5 ? math.max(1, columns - 1) : columns;
}

double catalogGridMainAxisExtent(double tileWidth, double textScale) {
  final scale = math.max(1.0, textScale);
  return tileWidth * 1.5 + 8 + 14 * 1.4 * 2 * scale;
}

class CatalogResultGridTile extends StatelessWidget {
  const CatalogResultGridTile({super.key, required this.manga, this.onTap});

  final Manga manga;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final titleHeight = MediaQuery.textScalerOf(context).scale(14) * 1.4 * 2;
    return Semantics(
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('catalog-grid-${manga.id}'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 2 / 3,
                child: MangaCover(manga: manga, borderRadius: 12),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: titleHeight,
                child: Text(
                  manga.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CatalogResultListTile extends StatelessWidget {
  const CatalogResultListTile({super.key, required this.manga, this.onTap});

  final Manga manga;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('catalog-list-${manga.id}'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: 56,
                  height: 84,
                  child: MangaCover(manga: manga, borderRadius: 12),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        manga.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.text,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          height: 1.4,
                        ),
                      ),
                      if (manga.genres.isNotEmpty ||
                          manga.catalogGenres.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          manga.catalogGenres.isNotEmpty
                              ? manga.catalogGenres
                                    .map((genre) => genre.name)
                                    .join(' · ')
                              : manga.genres
                                    .map((genre) => genre.label)
                                    .join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.text.withValues(alpha: 0.7),
                            fontSize: 12,
                            height: 1.4,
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
  }
}

/// A still placeholder avoids distracting motion while the local catalog loads.
class CatalogResultsSkeleton extends StatelessWidget {
  const CatalogResultsSkeleton({super.key, required this.view});

  final CatalogView view;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Манга ачаалж байна',
      liveRegion: true,
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (view == CatalogView.list) {
              return Column(
                children: List.generate(
                  3,
                  (index) => Padding(
                    padding: EdgeInsets.only(bottom: index == 2 ? 0 : 8),
                    child: const _CatalogListSkeleton(),
                  ),
                ),
              );
            }
            final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
            // The surrounding results area supplies 16px horizontal insets.
            final columns = catalogGridColumns(
              constraints.maxWidth + 32,
              scale,
            );
            final tileWidth =
                (constraints.maxWidth - (columns - 1) * 14) / columns;
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              itemCount: columns * 2,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: 14,
                mainAxisSpacing: 20,
                mainAxisExtent: catalogGridMainAxisExtent(tileWidth, scale),
              ),
              itemBuilder: (context, index) => const _CatalogGridSkeleton(),
            );
          },
        ),
      ),
    );
  }
}

class _CatalogGridSkeleton extends StatelessWidget {
  const _CatalogGridSkeleton();

  @override
  Widget build(BuildContext context) {
    final scale = math.max(
      1.0,
      MediaQuery.textScalerOf(context).scale(14) / 14,
    );
    return Column(
      key: const ValueKey('catalog-grid-skeleton-card'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const AspectRatio(
          aspectRatio: 2 / 3,
          child: _SkeletonBlock(radius: 12),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 14 * 1.4 * 2 * scale,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FractionallySizedBox(
                widthFactor: 0.9,
                child: _SkeletonBlock(height: 14 * scale),
              ),
              FractionallySizedBox(
                widthFactor: 0.65,
                child: _SkeletonBlock(height: 14 * scale),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CatalogListSkeleton extends StatelessWidget {
  const _CatalogListSkeleton();

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    return Padding(
      key: const ValueKey('catalog-list-skeleton-card'),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const _SkeletonBlock(width: 56, height: 84, radius: 12),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: scaler.scale(14) * 1.4 * 2,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SkeletonBlock(height: scaler.scale(14)),
                      FractionallySizedBox(
                        widthFactor: 0.65,
                        child: _SkeletonBlock(height: scaler.scale(14)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                FractionallySizedBox(
                  widthFactor: 0.8,
                  child: _SkeletonBlock(height: scaler.scale(12) * 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SkeletonBlock extends StatelessWidget {
  const _SkeletonBlock({this.width, this.height, this.radius = 4});

  final double? width;
  final double? height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.raised,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}
