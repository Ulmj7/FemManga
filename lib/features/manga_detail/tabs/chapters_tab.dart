import 'package:flutter/material.dart';

import '../../../core/catalog.dart';
import '../../../core/local_state.dart';
import '../../../core/theme/manga_detail_theme.dart';
import '../widgets/chapter_collection.dart';

/// "Бүлгүүд" tab: [ChapterHeader] above the [ChapterCollection].
class ChaptersTab extends StatelessWidget {
  const ChaptersTab({
    super.key,
    required this.manga,
    required this.chapters,
    required this.palette,
    required this.checkpoint,
    required this.reversed,
    required this.mode,
    required this.onReverse,
    required this.onMode,
    required this.onOpen,
  });

  final MangaDetailData manga;
  final List<ChapterSummary> chapters;
  final MangaDetailPalette palette;
  final ReadingCheckpoint? checkpoint;
  final bool reversed;
  final ChapterViewMode mode;
  final VoidCallback onReverse;
  final ValueChanged<ChapterViewMode> onMode;
  final ValueChanged<ChapterSummary> onOpen;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      12,
      10,
      12,
      MediaQuery.textScalerOf(context).scale(56) + 24,
    ),
    child: Column(
      children: [
        ChapterHeader(
          count: manga.chapters.length,
          palette: palette,
          reversed: reversed,
          mode: mode,
          onReverse: onReverse,
          onMode: onMode,
        ),
        const SizedBox(height: 16),
        ChapterCollection(
          manga: manga,
          chapters: chapters,
          palette: palette,
          checkpoint: checkpoint,
          mode: mode,
          onOpen: onOpen,
        ),
      ],
    ),
  );
}

/// Chapter count, sort order and grid/list toggle.
class ChapterHeader extends StatelessWidget {
  const ChapterHeader({
    super.key,
    required this.count,
    required this.palette,
    required this.reversed,
    required this.mode,
    required this.onReverse,
    required this.onMode,
  });

  final int count;
  final MangaDetailPalette palette;
  final bool reversed;
  final ChapterViewMode mode;
  final VoidCallback onReverse;
  final ValueChanged<ChapterViewMode> onMode;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          'БҮЛГҮҮД $count',
          style: TextStyle(
            color: palette.foreground,
            fontSize: 19,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      IconButton(
        tooltip: 'Эрэмбэлэх',
        isSelected: reversed,
        style: _controlStyle,
        onPressed: onReverse,
        icon: const Icon(Icons.swap_vert),
      ),
      const SizedBox(width: 6),
      IconButton(
        style: _controlStyle,
        tooltip: mode == ChapterViewMode.grid ? 'Жагсаалт' : '3 баганатай',
        onPressed: () => onMode(
          mode == ChapterViewMode.grid
              ? ChapterViewMode.list
              : ChapterViewMode.grid,
        ),
        icon: Icon(
          mode == ChapterViewMode.grid
              ? Icons.format_list_bulleted
              : Icons.grid_view_outlined,
        ),
      ),
    ],
  );

  ButtonStyle get _controlStyle => IconButton.styleFrom(
    minimumSize: const Size(32, 32),
    maximumSize: const Size(32, 32),
    padding: const EdgeInsets.all(6),
    iconSize: 18,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    shape: const CircleBorder(),
    side: BorderSide(color: palette.foreground.withValues(alpha: .15)),
    backgroundColor: palette.foreground.withValues(alpha: .035),
    foregroundColor: palette.foreground,
  );
}
