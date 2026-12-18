import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show SliverConstraints, SliverGridRegularTileLayout;

import '../../../core/app_theme.dart';
import '../../../core/catalog.dart';
import '../../../core/widgets.dart';

/// One cover in the Calendar grid.
class ManhwaTile extends StatelessWidget {
  const ManhwaTile(
    this.manga, {
    super.key,
    required this.showRelease,
    this.caption,
    this.adult = false,
    this.soon = false,
  });

  final MangaDetailData manga;
  final bool showRelease, adult, soon;

  /// Shown under the title instead of the release date.
  final String? caption;

  String? get _releaseLine {
    if (caption != null) return caption;
    final release = manga.nextRelease;
    return release == null
        ? null
        : '${release.month}-р сарын ${release.day} · '
              '${release.hour.toString().padLeft(2, '0')}:'
              '${release.minute.toString().padLeft(2, '0')}';
  }

  static const _titleStyle = TextStyle(
    color: AppColors.text,
    fontSize: 14,
    height: 1.15,
    fontWeight: FontWeight.w700,
  );
  static const _releaseStyle = TextStyle(
    color: AppColors.goldLight,
    fontSize: 11,
    fontWeight: FontWeight.w600,
  );

  static SliverGridDelegateWithMaxCrossAxisExtent gridDelegate(
    BuildContext context,
    SliverConstraints constraints, {
    required bool showRelease,
  }) {
    // Keep the original grid proportions; grow only when text needs more room.
    const original = SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: 210,
      mainAxisSpacing: 18,
      crossAxisSpacing: 10,
      childAspectRatio: .52,
    );
    final layout =
        original.getLayout(constraints) as SliverGridRegularTileLayout;
    double textHeight(String text, TextStyle style, int lines) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: DefaultTextStyle.of(context).style.merge(style),
        ),
        textScaler: MediaQuery.textScalerOf(context),
        textDirection: Directionality.of(context),
        locale: Localizations.maybeLocaleOf(context),
        maxLines: lines,
      )..layout(maxWidth: layout.childCrossAxisExtent);
      final height = painter.height;
      painter.dispose();
      return height;
    }

    final requiredHeight =
        layout.childCrossAxisExtent * 1.5 +
        8 +
        textHeight('Манга\nМанга', _titleStyle, 2) +
        (showRelease
            ? 4 + textHeight('10-р сарын 05 · 20:00', _releaseStyle, 1)
            : 0);
    final contentHeight = requiredHeight.ceilToDouble();
    if (contentHeight <= layout.childMainAxisExtent) return original;
    return SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: original.maxCrossAxisExtent,
      mainAxisSpacing: original.mainAxisSpacing,
      crossAxisSpacing: original.crossAxisSpacing,
      childAspectRatio: original.childAspectRatio,
      mainAxisExtent: contentHeight,
    );
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: manga.title,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: 2 / 3,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: adult || soon
                ? Stack(
                    fit: StackFit.expand,
                    children: [
                      MediaImage(manga.cover, fit: BoxFit.cover),
                      if (soon) const _SoonScrim(),
                      if (adult) const _AdultBadge(),
                    ],
                  )
                : MediaImage(manga.cover, fit: BoxFit.cover),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          manga.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: _titleStyle,
        ),
        if (showRelease) ...[
          if (_releaseLine case final line?) ...[
            const SizedBox(height: 4),
            Text(
              line,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _releaseStyle,
            ),
          ],
        ],
      ],
    ),
  );
}

/// Dims the poster of an announced series that cannot be opened yet. The label
/// sits at the bottom: an announcement often has no thumbnail yet, and the
/// placeholder icon is centred.
class _SoonScrim extends StatelessWidget {
  const _SoonScrim();

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0x99000000),
    child: Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsets.all(8),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'Тун удахгүй',
            style: TextStyle(
              color: AppColors.goldLight,
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    ),
  );
}

class _AdultBadge extends StatelessWidget {
  const _AdultBadge();

  @override
  Widget build(BuildContext context) => Positioned(
    top: 6,
    right: 6,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.danger,
        borderRadius: BorderRadius.circular(6),
      ),
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Text(
          '18+',
          style: TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    ),
  );
}
