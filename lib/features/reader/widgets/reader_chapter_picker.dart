import 'package:flutter/material.dart';

import '../../../core/catalog.dart';
import '../../../core/reader/reader_canvas.dart';
import '../../../core/theme/manga_detail_theme.dart';

/// Bottom sheet listing all chapters; opened from [ReaderChapterButton].
class ReaderChapterPicker extends StatelessWidget {
  const ReaderChapterPicker({
    super.key,
    required this.palette,
    required this.chapters,
    required this.current,
    required this.onSelected,
  });

  final MangaDetailPalette palette;
  final List<ChapterSummary> chapters;
  final ChapterSummary current;
  final ValueChanged<ChapterSummary> onSelected;

  @override
  Widget build(BuildContext context) => ReaderSheetFrame(
    palette: palette,
    maxHeightFactor: .78,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Бүлэг сонгох',
          style: TextStyle(
            color: palette.foreground,
            fontSize: 20,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 14),
        Flexible(
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: chapters.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final item = chapters[index];
              final selected = item.id == current.id;
              return Material(
                color: selected
                    ? palette.accent.withValues(alpha: .13)
                    : palette.foreground.withValues(alpha: .045),
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => onSelected(item),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: selected
                            ? palette.accent.withValues(alpha: .72)
                            : palette.foreground.withValues(alpha: .07),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            readerChapterLabel(item),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.foreground,
                              fontSize: 14,
                              fontWeight: selected
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                            ),
                          ),
                        ),
                        if (!item.readable)
                          Icon(
                            Icons.lock_outline_rounded,
                            size: 19,
                            color: palette.foreground.withValues(alpha: .52),
                          )
                        else if (selected)
                          Icon(
                            Icons.check_circle_rounded,
                            size: 20,
                            color: palette.accent,
                          )
                        else
                          Icon(
                            Icons.chevron_right_rounded,
                            color: palette.foreground.withValues(alpha: .35),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    ),
  );
}

class ReaderSheetFrame extends StatelessWidget {
  const ReaderSheetFrame({
    super.key,
    required this.palette,
    required this.child,
    this.maxHeightFactor = .68,
  });

  final MangaDetailPalette palette;
  final Widget child;
  final double maxHeightFactor;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.bottomCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 480),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * maxHeightFactor,
        ),
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(
            top: BorderSide(color: palette.foreground.withValues(alpha: .08)),
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x66000000),
              blurRadius: 28,
              offset: Offset(0, -8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 34,
              height: 4,
              decoration: BoxDecoration(
                color: palette.foreground.withValues(alpha: .72),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            const SizedBox(height: 20),
            Flexible(child: child),
          ],
        ),
      ),
    ),
  );
}
