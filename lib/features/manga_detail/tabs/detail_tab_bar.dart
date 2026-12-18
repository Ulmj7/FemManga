import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../../core/theme/manga_detail_theme.dart';
import 'detail_tab.dart';

/// The pinned bar that switches between the [DetailTab]s.
class DetailTabBarDelegate extends SliverPersistentHeaderDelegate {
  const DetailTabBarDelegate({
    required this.extent,
    required this.palette,
    required this.selected,
    required this.onSelected,
    this.headerVisibility,
  });

  final double extent;
  final MangaDetailPalette palette;
  final DetailTab selected;
  final ValueChanged<DetailTab> onSelected;
  final ValueListenable<double>? headerVisibility;

  @override
  double get minExtent => extent;
  @override
  double get maxExtent => extent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final tabs = Material(
      color: palette.background,
      child: Row(
        children: [
          for (final item in DetailTab.values)
            Expanded(
              child: InkWell(
                key: ValueKey('detail-tab-${item.name}'),
                onTap: () => onSelected(item),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      item.label,
                      style: TextStyle(
                        color: selected == item
                            ? palette.foreground
                            : palette.textOn(palette.background, opacity: .45),
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 4),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      height: 3,
                      width: selected == item ? 34 : 0,
                      color: palette.accent,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    final visibility = headerVisibility;
    if (visibility == null) return tabs;
    return ValueListenableBuilder<double>(
      valueListenable: visibility,
      child: tabs,
      builder: (context, opacity, child) => IgnorePointer(
        ignoring: opacity <= .01,
        child: Opacity(
          key: const ValueKey('detail-reader-tabs-opacity'),
          opacity: opacity,
          child: child,
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant DetailTabBarDelegate oldDelegate) =>
      oldDelegate.selected != selected ||
      oldDelegate.palette != palette ||
      oldDelegate.headerVisibility != headerVisibility ||
      oldDelegate.extent != extent;
}
