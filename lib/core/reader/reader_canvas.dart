import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../catalog.dart';
import '../widgets.dart';
import '../theme/manga_detail_theme.dart';
import 'reader_page.dart';
import 'reader_cover_comments.dart';

export 'reader_cover_comments.dart'
    show
        ReaderCoverComment,
        ReaderCoverComments,
        readerCoverCommentsFor,
        readerLiveCoverComments;

const readerChapterTransitionHeight = 40.0;
const readerChapterCoverAspectRatio = 3 / 4;

double readerChapterCoverHeight(double width) =>
    width / readerChapterCoverAspectRatio;

String readerChapterLabel(ChapterSummary chapter) {
  final title = chapter.title?.trim();
  return title == null || title.isEmpty
      ? 'Бүлэг ${chapter.numberLabel}'
      : 'Бүлэг ${chapter.numberLabel} · $title';
}

class ReaderChapterCoverPanel extends StatelessWidget {
  const ReaderChapterCoverPanel({
    super.key,
    required this.chapter,
    required this.palette,
    required this.mangaTitle,
    this.cover,
    this.comments = const [],
    this.scrollController,
  });

  final ChapterSummary chapter;
  final MangaDetailPalette palette;
  final String mangaTitle;
  final MediaRef? cover;
  final List<ReaderCoverComment> comments;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '${readerChapterLabel(chapter)}, нүүр зураг',
    image: true,
    child: AspectRatio(
      aspectRatio: readerChapterCoverAspectRatio,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (cover != null)
            MediaImage(cover!, fit: BoxFit.cover)
          else
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [palette.surface, palette.background, palette.accent],
                ),
              ),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(36),
                  child: Text(
                    mangaTitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: palette.foreground,
                      fontSize: 28,
                      height: 1.2,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ),
          Positioned.fill(
            child: ReaderCoverComments(
              comments: comments,
              palette: palette,
              scrollController: scrollController,
            ),
          ),
        ],
      ),
    ),
  );
}

class ReaderPanel extends StatefulWidget {
  const ReaderPanel({
    super.key,
    required this.page,
    required this.chapterNumber,
    this.reveal = false,
    this.palette,
    this.blendFromTheme = false,
    this.onDoubleTapFavourite,
    this.onPageReady,
  });

  final ChapterPage page;
  final num chapterNumber;
  final bool reveal;
  final MangaDetailPalette? palette;
  final bool blendFromTheme;
  final bool Function()? onDoubleTapFavourite;
  final VoidCallback? onPageReady;

  @override
  State<ReaderPanel> createState() => _ReaderPanelState();
}

class _ReaderPanelState extends State<ReaderPanel>
    with SingleTickerProviderStateMixin {
  Offset _tap = Offset.zero;
  late final _heart = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );
  final _key = GlobalKey();
  ScrollPosition? _position;
  double _amount = 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context)?.position;
    if (_position != position) {
      _position?.removeListener(_update);
      _position = position;
      _position?.addListener(_update);
      WidgetsBinding.instance.addPostFrameCallback((_) => _update());
    }
  }

  void _update() {
    if (!mounted || !widget.reveal || MediaQuery.disableAnimationsOf(context)) {
      if (_amount != 1 && mounted) setState(() => _amount = 1);
      return;
    }
    final box = _key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final viewport = MediaQuery.sizeOf(context).height;
    final top = box.localToGlobal(Offset.zero).dy;
    final next = ((viewport - top) / (viewport * .28)).clamp(0.0, 1.0);
    if ((next - _amount).abs() > .01) setState(() => _amount = next);
  }

  @override
  void dispose() {
    _heart.dispose();
    _position?.removeListener(_update);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onDoubleTapDown: widget.onDoubleTapFavourite == null
        ? null
        : (details) => _tap = details.localPosition,
    onDoubleTap: widget.onDoubleTapFavourite == null
        ? null
        : () {
            final liked = widget.onDoubleTapFavourite!();
            _heart.reset();
            if (liked && !MediaQuery.disableAnimationsOf(context)) {
              _heart.forward();
            }
          },
    child: Stack(
      children: [
        Semantics(
          label: 'Бүлэг ${widget.chapterNumber}, манга хуудас',
          image: true,
          child: Opacity(
            key: _key,
            opacity: widget.reveal ? .55 + .45 * _amount : 1,
            child: Transform.translate(
              offset: Offset(0, widget.reveal ? 12 * (1 - _amount) : 0),
              child: Stack(
                children: [
                  AspectRatio(
                    aspectRatio: widget.page.aspectRatio,
                    child: ReaderPage(
                      page: widget.page,
                      onReady: widget.onPageReady,
                    ),
                  ),
                  if (widget.blendFromTheme && widget.palette != null)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                widget.palette!.background,
                                widget.palette!.background.withValues(
                                  alpha: .72,
                                ),
                                Colors.transparent,
                              ],
                              stops: const [0, .08, .24],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (!MediaQuery.disableAnimationsOf(context))
          Positioned.fill(
            child: IgnorePointer(
              child: LayoutBuilder(
                builder: (context, bounds) => AnimatedBuilder(
                  animation: _heart,
                  builder: (context, _) {
                    final t = _heart.value;
                    if (t == 0 || t == 1) return const SizedBox.shrink();
                    final size = math.min(
                      104.0,
                      math.min(
                        bounds.maxWidth / 1.1,
                        ((bounds.maxHeight - 18) / 1.1).clamp(
                          0.0,
                          double.infinity,
                        ),
                      ),
                    );
                    final grow = Curves.easeOutBack.transform(
                      (t / .35).clamp(0.0, 1.0),
                    );
                    final fade =
                        1 -
                        Curves.easeIn.transform(
                          ((t - .65) / .35).clamp(0.0, 1.0),
                        );
                    final left = (_tap.dx - size / 2).clamp(
                      size * .05,
                      math.max(size * .05, bounds.maxWidth - size * 1.05),
                    );
                    final top = (_tap.dy - size / 2).clamp(
                      18 + size * .05,
                      math.max(18 + size * .05, bounds.maxHeight - size * 1.05),
                    );
                    return Stack(
                      children: [
                        Positioned(
                          left: left.toDouble(),
                          top: top.toDouble() - 18 * t,
                          child: Opacity(
                            opacity: fade,
                            child: Transform.scale(
                              scale: .3 + .7 * grow,
                              child: AppSvgIcon(
                                key: const ValueKey('reader-heart-feedback'),
                                AppIconAssets.heartFilled,
                                color: const Color(0xFFFB7185),
                                size: size.toDouble(),
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class ReaderChapterTransition extends StatelessWidget {
  const ReaderChapterTransition({super.key, required this.palette, this.next});

  final ChapterSummary? next;
  final MangaDetailPalette palette;

  @override
  Widget build(BuildContext context) => Container(
    height: readerChapterTransitionHeight,
    color: palette.background,
    child: Center(
      child: Text(
        next == null ? 'Төгсөв' : '${next!.numberLabel}-р бүлэг',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: palette.foreground.withValues(alpha: .72),
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}
