import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../../core/catalog.dart';
import '../../../core/widgets.dart';
import '../../../core/reader/reader_options_menu.dart';
import '../../../core/theme/manga_detail_theme.dart';

class MangaDetailHero extends StatelessWidget {
  const MangaDetailHero({
    super.key,
    required this.manga,
    required this.palette,
    required this.scrollController,
    required this.onBack,
    required this.onFavourite,
    required this.favourite,
    required this.continuousReader,
    required this.onReaderOptionSelected,
    this.headerVisibility,
  });

  final MangaDetailData manga;
  final MangaDetailPalette palette;
  final ScrollController scrollController;
  final VoidCallback onBack, onFavourite;
  final bool favourite;
  final bool continuousReader;
  final ValueChanged<ReaderMenuAction> onReaderOptionSelected;
  final ValueListenable<double>? headerVisibility;

  @override
  Widget build(BuildContext context) {
    const collapsedToolbarHeight = 48.0;
    final height = MediaQuery.sizeOf(context).height * .50;
    final foregroundHeight = height * .90;
    final toolbarOverlayHeight =
        MediaQuery.paddingOf(context).top + collapsedToolbarHeight;
    final collapseRange = (height - collapsedToolbarHeight).clamp(1.0, height);
    final background = manga.heroBackground ?? manga.cover;

    return AnimatedBuilder(
      animation: Listenable.merge([scrollController, ?headerVisibility]),
      builder: (context, _) {
        final offset = scrollController.hasClients
            ? scrollController.offset
            : 0;
        final progress = (offset / collapseRange).clamp(0.0, 1.0);
        final toolbarProgress = Curves.easeInOut.transform(progress);
        final iconColor = Color.lerp(
          Colors.white,
          palette.foreground,
          toolbarProgress,
        )!;
        final visibility = headerVisibility?.value ?? 1.0;
        final actionBackground = Color.lerp(
          const Color(0x38000000),
          palette.foreground.withValues(alpha: .035),
          toolbarProgress,
        )!;
        final actionBorder = iconColor.withValues(alpha: .15);
        return SliverIgnorePointer(
          ignoring: visibility <= .01,
          sliver: SliverOpacity(
            key: const ValueKey('detail-reader-hero-opacity'),
            opacity: visibility,
            sliver: SliverAppBar(
              expandedHeight: height,
              toolbarHeight: collapsedToolbarHeight,
              pinned: true,
              stretch: false,
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              scrolledUnderElevation: 0,
              leading: _ToolbarAction(
                asset: AppIconAssets.arrowLeft,
                color: iconColor,
                background: actionBackground,
                border: actionBorder,
                onTap: onBack,
              ),
              centerTitle: true,
              title: Opacity(
                opacity: ((progress - .7) / .3).clamp(0.0, 1.0),
                child: Text(
                  manga.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.foreground,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              actions: [
                _ToolbarAction(
                  asset: favourite
                      ? AppIconAssets.likeFilled
                      : AppIconAssets.like,
                  color: iconColor,
                  background: actionBackground,
                  border: actionBorder,
                  onTap: onFavourite,
                ),
                const SizedBox(width: 4),
                Center(
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: actionBackground,
                      border: Border.all(color: actionBorder),
                    ),
                    child: ReaderOptionsMenu(
                      palette: palette,
                      usePageBackground: true,
                      continuous: continuousReader,
                      showBackgroundAudio: false,
                      iconColor: iconColor,
                      onSelected: onReaderOptionSelected,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              flexibleSpace: ClipRect(
                child: Stack(
                  children: [
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: height,
                      child: _HeroArtwork(
                        media: background,
                        fallback: manga.cover,
                        background: palette.background,
                        foreground: palette.foreground,
                        fit: BoxFit.cover,
                        alignment: Alignment.topCenter,
                      ),
                    ),
                    if (manga.heroForeground != null)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: foregroundHeight,
                        child: IgnorePointer(
                          child: _HeroArtwork(
                            media: manga.heroForeground,
                            background: palette.background,
                            foreground: palette.foreground,
                            fit: BoxFit.contain,
                            alignment: Alignment.bottomCenter,
                            transparentOnError: true,
                          ),
                        ),
                      ),
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              stops: const [
                                0.0,
                                0.16,
                                0.58,
                                0.72,
                                0.86,
                                0.94,
                                1.0,
                              ],
                              colors: [
                                const Color(0x21000000),
                                Colors.transparent,
                                Colors.transparent,
                                palette.background.withValues(alpha: .08),
                                palette.background.withValues(alpha: .55),
                                palette.background.withValues(alpha: .90),
                                palette.background,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 20,
                      right: 20,
                      bottom: 18,
                      child: Opacity(
                        opacity: (1 - progress / .7).clamp(0.0, 1.0),
                        child: MangaDetailIdentity(
                          manga: manga,
                          palette: palette,
                        ),
                      ),
                    ),
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: toolbarOverlayHeight,
                      child: ColoredBox(
                        color: palette.background.withValues(
                          alpha: toolbarProgress,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Keep a stale artwork URL from replacing the entire hero with an error tile.
class _HeroArtwork extends StatefulWidget {
  const _HeroArtwork({
    required this.media,
    required this.background,
    required this.foreground,
    required this.fit,
    required this.alignment,
    this.fallback,
    this.transparentOnError = false,
  });

  final MediaRef? media, fallback;
  final Color background, foreground;
  final BoxFit fit;
  final AlignmentGeometry alignment;
  final bool transparentOnError;

  @override
  State<_HeroArtwork> createState() => _HeroArtworkState();
}

class _HeroArtworkState extends State<_HeroArtwork> {
  int _revision = 0, _generation = 0;
  bool _retrying = false;

  static Object _identity(_HeroArtwork value) => (
    value.media?.location,
    value.media?.asset,
    value.fallback?.location,
    value.fallback?.asset,
  );

  @override
  void didUpdateWidget(covariant _HeroArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_identity(oldWidget) != _identity(widget)) {
      _generation++;
      _revision = 0;
      _retrying = false;
    }
  }

  ImageProvider<Object> _provider(MediaRef media) =>
      media.asset ? AssetImage(media.location) : NetworkImage(media.location);

  Future<void> _retryArtwork() async {
    if (_retrying) return;
    final identity = _identity(widget);
    final generation = _generation;
    final media = <MediaRef>[?widget.media, ?widget.fallback];
    setState(() => _retrying = true);
    try {
      await Future.wait([for (final image in media) _provider(image).evict()]);
    } catch (_) {
      // Resolving the providers again still permits a normal image retry.
    }
    if (!mounted ||
        generation != _generation ||
        _identity(widget) != identity) {
      return;
    }
    setState(() {
      _retrying = false;
      _revision++;
    });
  }

  Widget _unavailable({bool canRetry = true}) {
    if (widget.transparentOnError) return const SizedBox.shrink();
    return ColoredBox(
      color: widget.background,
      child: canRetry
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Зургийг ачаалж чадсангүй.',
                    style: TextStyle(
                      color: widget.foreground.withValues(alpha: .65),
                      fontSize: 12,
                    ),
                  ),
                  TextButton(
                    onPressed: _retrying ? null : _retryArtwork,
                    style: TextButton.styleFrom(
                      foregroundColor: widget.foreground,
                    ),
                    child: Text(
                      _retrying
                          ? 'Дахин ачаалж байна...'
                          : 'Зургийг дахин ачаалах',
                    ),
                  ),
                ],
              ),
            )
          : const SizedBox.expand(),
    );
  }

  Widget _image(MediaRef media, {MediaRef? fallback}) => Image(
    key: ValueKey((media.location, media.asset, _revision)),
    image: _provider(media),
    fit: widget.fit,
    alignment: widget.alignment,
    excludeFromSemantics: true,
    errorBuilder: (_, _, _) =>
        fallback != null &&
            (fallback.location != media.location ||
                fallback.asset != media.asset)
        ? _image(fallback)
        : _unavailable(),
  );

  @override
  Widget build(BuildContext context) {
    final media = widget.media ?? widget.fallback;
    return media == null
        ? _unavailable(canRetry: false)
        : _image(media, fallback: widget.fallback);
  }
}

class _ToolbarAction extends StatelessWidget {
  const _ToolbarAction({
    this.icon,
    this.asset,
    required this.color,
    required this.background,
    required this.border,
    required this.onTap,
  }) : assert(icon != null || asset != null);

  final IconData? icon;
  final String? asset;
  final Color color;
  final Color background, border;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    onPressed: onTap,
    style: IconButton.styleFrom(
      minimumSize: const Size(44, 44),
      maximumSize: const Size(44, 44),
      padding: const EdgeInsets.all(10),
      shape: const CircleBorder(),
      side: BorderSide(color: border),
      backgroundColor: background,
    ),
    icon: asset == null
        ? Icon(
            icon,
            color: color,
            shadows: const [Shadow(color: Color(0x66000000), blurRadius: 8)],
          )
        : AppSvgIcon(asset!, color: color, size: 22),
  );
}

class MangaDetailIdentity extends StatelessWidget {
  const MangaDetailIdentity({
    super.key,
    required this.manga,
    required this.palette,
  });

  final MangaDetailData manga;
  final MangaDetailPalette palette;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        manga.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: Colors.white,
          fontSize: 24,
          height: 1.08,
          fontWeight: FontWeight.w800,
          shadows: const [
            Shadow(
              color: Color(0x99000000),
              blurRadius: 12,
              offset: Offset(0, 2),
            ),
          ],
        ),
      ),
      if (manga.genres.isNotEmpty) ...[
        const SizedBox(height: 6),
        Text(
          manga.genres.join(' · '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: const Color(0xBFFFFFFF),
            fontSize: 12,
            height: 1.5,
            fontWeight: FontWeight.w600,
            shadows: const [
              Shadow(
                color: Color(0x99000000),
                blurRadius: 8,
                offset: Offset(0, 1),
              ),
            ],
          ),
        ),
      ],
    ],
  );
}
