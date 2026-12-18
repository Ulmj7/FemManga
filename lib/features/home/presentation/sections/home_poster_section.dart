import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/app_theme.dart';
import '../../../../core/home_feed_data.dart';
import '../../../../core/media/cover_image_provider.dart';
import '../edge_compressing_carousel.dart';
import '../home_design.dart';
import 'skeleton_bar.dart';

class HomePosterSection extends StatelessWidget {
  const HomePosterSection({
    super.key,
    required this.title,
    required this.items,
    required this.onSelected,
    this.onMore,
    this.placeholder = false,
    this.posterHeight = 200,
    this.chapter = false,
    this.onPreviewSelected,
  });

  final String title;
  final List<MangaPreview> items;
  final ValueChanged<String> onSelected;
  final VoidCallback? onMore;
  final bool placeholder;
  final double posterHeight;
  final bool chapter;
  final ValueChanged<MangaPreview>? onPreviewSelected;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        HomeSectionHeader(title: title, onMore: onMore),
        const SizedBox(height: 14),
        EdgeCompressingCarousel(
          storageKey: PageStorageKey('poster-row-$title'),
          height: posterHeight,
          itemWidth: 135,
          itemSpacing: 16,
          horizontalPadding: homeSectionInset(context),
          borderRadius: BorderRadius.circular(15),
          maxCoverScale: 1.025,
          itemCount: placeholder ? 5 : math.min(10, items.length),
          itemBuilder: (context, index) {
            final item = placeholder ? null : items[index];
            return Semantics(
              key: ValueKey(
                'home-poster-$title-${item?.chapterId ?? item?.id ?? index}',
              ),
              button: item != null,
              label: item?.title,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.raised,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: AppColors.homeCardBorder),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(1),
                  child: Material(
                    color: AppColors.raised,
                    borderRadius: BorderRadius.circular(14),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: item == null
                          ? null
                          : () => onPreviewSelected != null
                                ? onPreviewSelected!(item)
                                : onSelected(item.id),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (item?.posterAssetPath case final String path)
                            EdgeCarouselZoomedCover(
                              child: Image(
                                image: coverImageProvider(path),
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) =>
                                    const HomeMissingCover(),
                              ),
                            )
                          else if (item != null)
                            const HomeMissingCover(),
                          if (item == null)
                            const Center(child: SkeletonBar(width: 88)),
                          if (chapter && item?.chapterLabel != null)
                            Positioned(
                              left: 8,
                              right: 8,
                              bottom: 8,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: Colors.black87,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(6),
                                  child: Text(
                                    item!.chapterLabel!,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ),
                          if (item?.statusName != null || item?.status != null)
                            Positioned(
                              top: 10,
                              left: 9,
                              child: _FigmaStatusPill(
                                status: item?.status,
                                label: item?.statusName,
                                color: item?.statusColor,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    ),
  );
}

class _FigmaStatusPill extends StatelessWidget {
  const _FigmaStatusPill({this.status, this.label, this.color});

  final MangaStatus? status;
  final String? label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final (defaultLabel, defaultColor) = switch (status) {
      MangaStatus.completed => ('дууссан', const Color(0xD9058E63)),
      MangaStatus.ongoing => ('үргэлжилж буй', const Color(0xD951575B)),
      MangaStatus.incomplete => ('гаргалт тулсан', const Color(0xD9067590)),
      MangaStatus.hiatus => ('түр зогссон', const Color(0xD951575B)),
      null => ('', const Color(0xD951575B)),
    };
    final label = this.label ?? defaultLabel;
    final color = this.color ?? defaultColor;
    return Container(
      height: 18,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: const Color(0x33FFFFFF)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 8.5,
          height: 1.2,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
