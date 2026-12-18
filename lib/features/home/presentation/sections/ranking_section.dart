import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/app_theme.dart';
import '../../../../core/media/cover_image_provider.dart';
import '../../data/mock_ranking.dart';
import '../../domain/ranking.dart';
import '../edge_compressing_carousel.dart';
import '../home_design.dart';

class RankingSection extends StatelessWidget {
  const RankingSection({
    super.key,
    this.entries = MockRanking.entries,
    this.onSelected,
    this.title = 'Долоо хоногийн шилдэг 5 манга',
  });

  final Map<RankingPeriod, List<RankingEntry>> entries;
  final String title;
  final ValueChanged<String>? onSelected;

  @override
  Widget build(BuildContext context) {
    final weekly = (entries[RankingPeriod.week] ?? const <RankingEntry>[])
        .take(5)
        .toList(growable: false);
    if (weekly.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final desktop = constraints.maxWidth >= 768;
        return Padding(
          padding: const EdgeInsets.only(top: 24, bottom: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              HomeSectionHeader(title: title),
              const SizedBox(height: 14),
              Center(
                child: SizedBox(
                  width: desktop
                      ? math.min(constraints.maxWidth, 1100)
                      : constraints.maxWidth,
                  child: EdgeCompressingCarousel(
                    storageKey: const PageStorageKey('home-weekly-top-five'),
                    height:
                        (desktop ? 260.0 : 174.0) +
                        math.max(
                          48.0,
                          MediaQuery.textScalerOf(context).scale(10) * 2.6 +
                              (desktop ? 64.0 : 48.0) * .38 +
                              3,
                        ),
                    itemWidth: desktop ? 198.0 : 133.0,
                    itemSpacing: 16,
                    horizontalPadding: homeSectionInset(context),
                    borderRadius: BorderRadius.circular(12),
                    maxCoverScale: 1.025,
                    itemCount: weekly.length,
                    itemBuilder: (context, index) => _WeeklyRankCard(
                      rank: index + 1,
                      entry: weekly[index],
                      width: desktop ? 198.0 : 133.0,
                      posterHeight: desktop ? 260.0 : 174.0,
                      rankFontSize: desktop ? 64.0 : 48.0,
                      onTap: onSelected,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _WeeklyRankCard extends StatelessWidget {
  const _WeeklyRankCard({
    required this.rank,
    required this.entry,
    required this.width,
    required this.posterHeight,
    required this.rankFontSize,
    this.onTap,
  });

  final int rank;
  final RankingEntry entry;
  final double width, posterHeight, rankFontSize;
  final ValueChanged<String>? onTap;

  @override
  Widget build(BuildContext context) {
    final rankOverflow = rankFontSize * .38;
    return SizedBox(
      width: width,
      child: Semantics(
        button: onTap != null,
        label: '$rank-р байр, ${entry.title}',
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap == null ? null : () => onTap!(entry.id),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: posterHeight + rankOverflow,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.homeCardBorder),
                        boxShadow: const [
                          BoxShadow(
                            color: AppColors.homeCardShadow,
                            blurRadius: 14,
                            offset: Offset(0, 7),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: EdgeCarouselZoomedCover(
                          child: entry.coverPath.isEmpty
                              ? HomeMissingCover(
                                  key: ValueKey('ranking-missing-$rank'),
                                )
                              : Image(
                                  image: coverImageProvider(entry.coverPath),
                                  width: width,
                                  height: posterHeight,
                                  fit: BoxFit.cover,
                                  filterQuality: FilterQuality.high,
                                  errorBuilder: (_, _, _) => HomeMissingCover(
                                    key: ValueKey('ranking-missing-$rank'),
                                  ),
                                ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 3,
                      top: posterHeight - rankFontSize * .62,
                      width: rankFontSize,
                      height: rankFontSize,
                      child: _RankNumber(rank: rank, fontSize: rankFontSize),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(3, 3, 3, 0),
                child: _EdgeResponsiveTitle(
                  child: Text(
                    entry.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.text,
                      fontSize: 10,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                    ),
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

class _EdgeResponsiveTitle extends StatelessWidget {
  const _EdgeResponsiveTitle({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: edgeTitleOpacity(
      visibleFraction: EdgeCarouselMotion.visibleFractionOf(context),
      reduceMotion: MediaQuery.disableAnimationsOf(context),
    ),
    child: child,
  );
}

class _RankNumber extends StatelessWidget {
  const _RankNumber({required this.rank, required this.fontSize});

  final int rank;
  final double fontSize;

  TextStyle get _baseStyle =>
      TextStyle(fontSize: fontSize, height: 1, fontWeight: FontWeight.w900);

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    key: ValueKey('weekly-rank-number-$rank'),
    child: Text(
      '$rank',
      textScaler: TextScaler.noScaling,
      style: _baseStyle.copyWith(
        color: Colors.white,
        shadows: const [
          Shadow(color: Color(0x40000000), blurRadius: 6, offset: Offset(0, 2)),
        ],
      ),
    ),
  );
}
