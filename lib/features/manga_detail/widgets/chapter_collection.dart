import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/catalog.dart';
import '../../../core/local_state.dart';
import '../../../core/catalog_loader.dart';
import '../../../core/episode_like.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/widgets.dart';
import '../../../core/theme/manga_detail_theme.dart';

enum ChapterViewMode { list, grid }

class ChapterCollection extends StatelessWidget {
  const ChapterCollection({
    super.key,
    required this.manga,
    required this.chapters,
    required this.palette,
    required this.checkpoint,
    required this.mode,
    required this.onOpen,
  });

  final MangaDetailData manga;
  final List<ChapterSummary> chapters;
  final MangaDetailPalette palette;
  final ReadingCheckpoint? checkpoint;
  final ChapterViewMode mode;
  final ValueChanged<ChapterSummary> onOpen;

  @override
  Widget build(BuildContext context) {
    if (chapters.isEmpty) {
      return const EmptyState(
        'Бүлэг нэмэгдээгүй',
        'Бүлгийн мэдээллийг нийлүүлсний дараа унших боломжтой.',
      );
    }
    if (mode == ChapterViewMode.grid) {
      return LayoutBuilder(
        builder: (context, constraints) {
          const spacing = 8.0;
          final tileWidth = (constraints.maxWidth - spacing * 2) / 3;
          final textScaler = MediaQuery.textScalerOf(context);
          final labelHeight =
              10 +
              textScaler.scale(12) * 1.3 * 2 +
              3 +
              textScaler.scale(10) * 1.3;
          return GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: spacing,
              mainAxisSpacing: 16,
              mainAxisExtent: tileWidth * 4 / 3 + labelHeight,
            ),
            itemCount: chapters.length,
            itemBuilder: (context, index) => _GridChapter(
              manga: manga,
              chapter: chapters[index],
              palette: palette,
              onTap: () => onOpen(chapters[index]),
            ),
          );
        },
      );
    }
    return Column(
      children: [
        for (final chapter in chapters)
          Padding(
            key: ValueKey('chapter-list-row-${chapter.id}'),
            padding: const EdgeInsets.only(bottom: 10),
            child: _ListChapter(
              key: ValueKey('chapter-list-${chapter.id}'),
              manga: manga,
              chapter: chapter,
              palette: palette,
              current: checkpoint?.chapterId == chapter.id,
              onTap: () => onOpen(chapter),
            ),
          ),
      ],
    );
  }
}

class _ListChapter extends StatelessWidget {
  const _ListChapter({
    super.key,
    required this.manga,
    required this.chapter,
    required this.palette,
    required this.current,
    required this.onTap,
  });

  final MangaDetailData manga;
  final ChapterSummary chapter;
  final MangaDetailPalette palette;
  final bool current;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    key: ValueKey('chapter-card-${chapter.id}'),
    color: palette.cardBackground,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(
        color: current
            ? palette.accent
            : palette.cardForeground.withValues(alpha: .08),
      ),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final stacked =
                constraints.maxWidth < 320 ||
                MediaQuery.textScalerOf(context).scale(13) > 18;
            final actions = Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ChapterIconAction(
                  tooltip: 'Бүлэг татах',
                  color: palette.cardForeground,
                  icon: Icon(
                    Icons.download_outlined,
                    size: 18,
                    color: palette.cardForeground,
                  ),
                  onPressed: () => ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Бүлэг татах боломж хараахан бэлэн болоогүй байна.',
                        ),
                      ),
                    ),
                ),
                _ChapterLikeAction(
                  key: ValueKey('chapter-like-${chapter.id}'),
                  seriesId: manga.id,
                  chapter: chapter,
                  palette: palette,
                ),
                const SizedBox(width: 6),
                if (chapter.readable)
                  AppSvgIcon(
                    AppIconAssets.chevronRight,
                    color: palette.cardForeground.withValues(alpha: .5),
                    size: 14,
                  )
                else
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 14,
                    color: palette.cardForeground,
                  ),
              ],
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      key: ValueKey('chapter-thumbnail-${chapter.id}'),
                      width: 44,
                      height: 60,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: palette.cardForeground.withValues(alpha: .08),
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: MediaImage(
                        chapterCoverFor(manga, chapter),
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _distinctTitle(chapter) ??
                                'Бүлэг ${chapter.numberLabel}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.cardForeground,
                              fontSize: 13,
                              height: 1.3,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Chapter ${chapter.numberLabel}',
                            style: TextStyle(
                              color: palette.textOn(
                                palette.cardBackground,
                                opacity: .65,
                              ),
                              fontSize: 11,
                              height: 1.3,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _date(chapter.publishedAt),
                            style: TextStyle(
                              color: palette.textOn(
                                palette.cardBackground,
                                opacity: .55,
                              ),
                              fontSize: 10,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!stacked) ...[const SizedBox(width: 8), actions],
                  ],
                ),
                if (stacked) ...[
                  const SizedBox(height: 8),
                  Align(alignment: Alignment.centerRight, child: actions),
                ],
              ],
            );
          },
        ),
      ),
    ),
  );
}

class _ChapterIconAction extends StatelessWidget {
  const _ChapterIconAction({
    required this.tooltip,
    required this.color,
    required this.icon,
    required this.onPressed,
  });
  final String tooltip;
  final Color color;
  final Widget icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      minimumSize: const Size(32, 36),
      maximumSize: const Size(32, 36),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 9),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: const CircleBorder(),
      side: BorderSide.none,
      backgroundColor: Colors.transparent,
      foregroundColor: color,
    ),
    icon: icon,
  );
}

class _ChapterLikeAction extends ConsumerStatefulWidget {
  const _ChapterLikeAction({
    super.key,
    required this.seriesId,
    required this.chapter,
    required this.palette,
  });
  final String seriesId;
  final ChapterSummary chapter;
  final MangaDetailPalette palette;

  @override
  ConsumerState<_ChapterLikeAction> createState() => _ChapterLikeActionState();
}

class _ChapterLikeActionState extends ConsumerState<_ChapterLikeAction> {
  EpisodeLike? _ack;
  bool _pending = false;
  int _generation = 0;

  @override
  void didUpdateWidget(covariant _ChapterLikeAction oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changed =
        oldWidget.seriesId != widget.seriesId ||
        oldWidget.chapter.id != widget.chapter.id;
    if (changed ||
        oldWidget.chapter.likes != widget.chapter.likes ||
        oldWidget.chapter.hasLiked != widget.chapter.hasLiked) {
      _ack = null;
    }
    if (changed) {
      _generation++;
      _pending = false;
    }
  }

  Future<void> _toggle() async {
    if (_pending) return;
    final loader = ref.read(catalogLoaderProvider);
    if (loader == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Таалагдлаа үйлдэлд серверийн холболт шаардлагатай.'),
        ),
      );
      return;
    }
    final generation = _generation;
    setState(() => _pending = true);
    try {
      final result = await loader.setEpisodeLiked(
        widget.seriesId,
        widget.chapter.id,
        !(_ack?.liked ?? widget.chapter.hasLiked),
      );
      if (mounted && generation == _generation) setState(() => _ack = result);
    } catch (error) {
      if (mounted && generation == _generation) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(ApiFailure.from(error).message)));
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _pending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final liked = _ack?.liked ?? widget.chapter.hasLiked;
    final count = _ack?.likeCount ?? widget.chapter.likes;
    final color = liked
        ? const Color(0xFFFB7185)
        : widget.palette.cardForeground;
    final label = liked ? 'Таалагдсаныг болих' : 'Таалагдлаа';
    return Semantics(
      toggled: liked,
      label: count == null ? '$label, тоо тодорхойгүй' : '$label, $count',
      child: Tooltip(
        message: label,
        child: TextButton(
          onPressed: _pending ? null : _toggle,
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 36),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            foregroundColor: color,
            backgroundColor: Colors.transparent,
            side: BorderSide.none,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _pending
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: color,
                      ),
                    )
                  : AppSvgIcon(
                      liked ? AppIconAssets.likeFilled : AppIconAssets.like,
                      color: color,
                      size: 18,
                    ),
              const SizedBox(width: 3),
              Text(
                count?.toString() ?? '—',
                style: TextStyle(
                  color: widget.palette.textOn(
                    widget.palette.cardBackground,
                    opacity: .65,
                  ),
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GridChapter extends StatelessWidget {
  const _GridChapter({
    required this.manga,
    required this.chapter,
    required this.palette,
    required this.onTap,
  });

  final MangaDetailData manga;
  final ChapterSummary chapter;
  final MangaDetailPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(7),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: 3 / 4,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: palette.foreground.withValues(alpha: .08),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: MediaImage(
                  chapterCoverFor(manga, chapter),
                  fit: BoxFit.cover,
                ),
              ),
              if (!chapter.readable)
                Positioned(
                  right: 7,
                  top: 7,
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: .58),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: .18),
                      ),
                    ),
                    child: const Icon(
                      Icons.lock_outline_rounded,
                      color: Colors.white,
                      size: 13,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 5),
        Text(
          _distinctTitle(chapter) ?? 'БҮЛЭГ ${chapter.numberLabel}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: palette.foreground,
            fontSize: 12,
            fontWeight: FontWeight.w800,
            height: 1.3,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          'Chapter ${chapter.numberLabel}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: palette.textOn(palette.background, opacity: .65),
            fontSize: 10,
            height: 1.3,
          ),
        ),
      ],
    ),
  );
}

String? _distinctTitle(ChapterSummary chapter) {
  final title = chapter.title?.trim();
  if (title == null || title.isEmpty) return null;
  final normalized = title.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  if (normalized == chapter.numberLabel ||
      normalized == 'chapter ${chapter.numberLabel}' ||
      normalized == 'бүлэг ${chapter.numberLabel}' ||
      normalized == '${chapter.numberLabel}-р бүлэг' ||
      normalized == '${chapter.numberLabel} бүлэг') {
    return null;
  }
  return title;
}

String _date(DateTime? date) => date == null
    ? 'Огноо нэмэгдээгүй'
    : '${date.toLocal().year} оны ${date.toLocal().month} сарын ${date.toLocal().day}';
