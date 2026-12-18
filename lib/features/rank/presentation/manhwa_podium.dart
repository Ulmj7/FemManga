import 'package:flutter/material.dart';

import '../../../core/home_feed_data.dart';
import '../../../core/media/cover_image_provider.dart';
import 'rank_style.dart';

/// The top three manhwa Admin chose: #1 raised in the middle, #2 on the left
/// and #3 on the right, like the readers' podium.
class ManhwaPodium extends StatelessWidget {
  const ManhwaPodium({super.key, required this.items, required this.onOpen});

  /// In rank order; only the first three are shown.
  final List<MangaPreview> items;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) => Padding(
    // Room for the raised #1 and its badge below the subtitle.
    padding: const EdgeInsets.only(top: 64, bottom: 32),
    child: LayoutBuilder(
      builder: (context, constraints) {
        const gap = 10.0;
        final slot = ((constraints.maxWidth - gap * 2) / 3)
            .clamp(0.0, 160.0)
            .toDouble();
        Widget place(int index) => SizedBox(
          width: slot,
          child: Transform.translate(
            offset: Offset(0, index == 0 ? -28 : 0),
            child: _PodiumManhwa(
              item: items[index],
              place: index + 1,
              onOpen: onOpen,
            ),
          ),
        );
        final count = items.length.clamp(0, 3);
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (count > 1) ...[place(1), const SizedBox(width: gap)],
            if (count > 0) place(0),
            if (count > 2) ...[const SizedBox(width: gap), place(2)],
          ],
        );
      },
    ),
  );
}

class _PodiumManhwa extends StatelessWidget {
  const _PodiumManhwa({
    required this.item,
    required this.place,
    required this.onOpen,
  });

  final MangaPreview item;
  final int place;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final first = place == 1;
    final color = switch (place) {
      1 => RankStyle.gold,
      2 => RankStyle.silver,
      _ => RankStyle.bronze,
    };
    final badge = first ? 34.0 : 28.0;
    final cover = item.posterAssetPath;
    return Semantics(
      button: true,
      label: '$place-р байр, ${item.title}',
      excludeSemantics: true,
      child: GestureDetector(
        key: ValueKey('manhwa-rank-$place'),
        behavior: HitTestBehavior.opaque,
        onTap: () => onOpen(item.id),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.topCenter,
              children: [
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: color, width: first ? 3 : 2),
                    boxShadow: [
                      BoxShadow(
                        color: first
                            ? RankStyle.gold.withValues(alpha: .35)
                            : Colors.black.withValues(alpha: .35),
                        blurRadius: first ? 24 : 14,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(first ? 11 : 12),
                    child: AspectRatio(
                      aspectRatio: 3 / 4,
                      child: cover == null || cover.isEmpty
                          ? const _MissingCover()
                          : Image(
                              image: coverImageProvider(cover),
                              fit: BoxFit.cover,
                              filterQuality: FilterQuality.high,
                              errorBuilder: (_, _, _) => const _MissingCover(),
                            ),
                    ),
                  ),
                ),
                Positioned(
                  top: -badge / 2,
                  child: Container(
                    width: badge,
                    height: badge,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF1A1C23),
                      border: Border.all(color: color, width: 2),
                    ),
                    child: Text(
                      '#$place',
                      style: RankStyle.type(
                        first ? 13 : 11,
                        weight: FontWeight.w900,
                        color: color,
                        height: 1,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              item.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: RankStyle.type(
                first ? 15 : 13,
                weight: FontWeight.w800,
                color: first ? RankStyle.gold : RankStyle.text,
                height: 1.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MissingCover extends StatelessWidget {
  const _MissingCover();

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF1A1C23),
    child: Center(
      child: Icon(Icons.menu_book_rounded, color: RankStyle.muted, size: 32),
    ),
  );
}
