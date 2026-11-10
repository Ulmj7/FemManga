import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../../core/app_theme.dart';
import '../../../core/catalog.dart';
import '../../../core/router/floating_tab_layout.dart';
import '../../../core/widgets.dart';
import 'reel_footer_layout.dart';

/// Full-canvas video with source manga and controls in independent overlays.
class ReelScene extends StatelessWidget {
  const ReelScene({
    super.key,
    required this.reel,
    required this.manga,
    required this.position,
    required this.count,
    required this.liked,
    required this.muted,
    required this.onLike,
    required this.onToggleSound,
    required this.onOpenManga,
    this.showLikeFeedback = false,
    this.video,
  });

  static const background = AppColors.reelBackground;
  final ReelItem reel;
  final MangaDetailData manga;
  final int position, count;
  final bool liked, muted;
  final bool showLikeFeedback;
  final VoidCallback onLike, onToggleSound, onOpenManga;
  final Widget? video;

  @override
  Widget build(BuildContext context) => Theme(
    data: _neutralReelTheme(context),
    child: Builder(builder: _buildScene),
  );

  Widget _buildScene(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 600),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final largeText = MediaQuery.textScalerOf(context).scale(14) > 20;
          final caption = reel.caption?.trim() ?? '';
          final reduce = MediaQuery.disableAnimationsOf(context);
          final topInset = MediaQuery.paddingOf(context).top;
          final sourceBottom = ReelFooterLayout.sourceBottomInset(context);
          final progressBottom = ReelFooterLayout.progressBottomInset(context);
          final compact = ReelFooterLayout.compact(
            context,
            constraints.maxHeight,
          );
          final sourceAvailable =
              (constraints.maxHeight -
                      ReelFooterLayout.headerBottomInset(context) -
                      16 -
                      sourceBottom)
                  .clamp(0.0, constraints.maxHeight)
                  .toDouble();
          final actions = _ReelActions(
            reelId: reel.id,
            liked: liked,
            muted: muted,
            horizontal: compact,
            onLike: onLike,
            onToggleSound: onToggleSound,
          );
          return ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: background),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: (constraints.maxHeight * .42)
                      .clamp(0.0, 360.0)
                      .toDouble(),
                  child: _ReelCoverBackdrop(
                    key: ValueKey('reel-cover-backdrop-${reel.id}'),
                    media: manga.cover,
                  ),
                ),
                Positioned.fill(
                  child: SizedBox.expand(
                    key: ValueKey('reel-video-viewport-${reel.id}'),
                    child: RepaintBoundary(
                      key: ValueKey('reel-player-paint-${reel.id}'),
                      child: video,
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: topInset + 104,
                  child: const IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x99000000), Color(0x00000000)],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: progressBottom,
                  child: IgnorePointer(
                    child: ColoredBox(
                      key: ValueKey('reel-navigation-backdrop-${reel.id}'),
                      color: background,
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: progressBottom + ReelFooterLayout.progressHeight,
                  height:
                      ReelFooterLayout.progressGap +
                      ReelFooterLayout.sourceHeight(context),
                  child: IgnorePointer(
                    child: ColoredBox(
                      key: ValueKey('reel-source-backdrop-${reel.id}'),
                      color: background,
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: sourceBottom + ReelFooterLayout.sourceHeight(context),
                  height: 160,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            background.withValues(alpha: 0),
                            background.withValues(alpha: .8),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                IgnorePointer(
                  child: Center(
                    child: AnimatedSwitcher(
                      duration: Duration(milliseconds: reduce ? 0 : 180),
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: ScaleTransition(scale: animation, child: child),
                      ),
                      child: showLikeFeedback
                          ? const Icon(
                              Icons.favorite_rounded,
                              key: ValueKey('reel-like-feedback'),
                              size: 80,
                              color: Color(0xFFFB7185),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ),
                ),
                Positioned(
                  top: topInset + ReelFooterLayout.headerTopPadding,
                  left: 20,
                  right: 20,
                  child: SizedBox(
                    key: ValueKey('reel-header-${reel.id}'),
                    height: ReelFooterLayout.headerHeight(context),
                    child: _ReelHeader(
                      reelId: reel.id,
                      position: position,
                      count: count,
                      actions: compact ? actions : null,
                    ),
                  ),
                ),
                if (!compact)
                  Positioned(
                    left: 20,
                    right: 20,
                    bottom: ReelFooterLayout.actionsBottomInset(context),
                    child: Row(
                      key: ValueKey('reel-action-rail-${reel.id}'),
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: !largeText && caption.isNotEmpty
                              ? Text(
                                  caption.replaceAll(RegExp(r'\s+'), ' '),
                                  key: ValueKey('reel-caption-${reel.id}'),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Color(0xBFFFFFFF),
                                    fontSize: 13,
                                    height: 1.4,
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                        const SizedBox(width: 16),
                        actions,
                      ],
                    ),
                  ),
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: sourceBottom,
                  child: Center(
                    heightFactor: 1,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: 440,
                        maxHeight: sourceAvailable,
                      ),
                      child: SingleChildScrollView(
                        reverse: true,
                        child: _StoryPortal(
                          reelId: reel.id,
                          manga: manga,
                          onTap: onOpenManga,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

/// Artwork lives behind the player, so its filters never affect video pixels.
class _ReelCoverBackdrop extends StatelessWidget {
  const _ReelCoverBackdrop({super.key, required this.media});

  final MediaRef? media;
  static const _fallback = SizedBox.expand(
    key: ValueKey('reel-cover-backdrop-fallback'),
  );

  Widget _image() {
    final cover = media;
    if (cover == null || cover.location.trim().isEmpty) return _fallback;
    return Image(
      image: ResizeImage(
        cover.asset ? AssetImage(cover.location) : NetworkImage(cover.location),
        width: 256,
        height: 256,
        policy: ResizeImagePolicy.fit,
      ),
      fit: BoxFit.cover,
      alignment: Alignment.topCenter,
      excludeFromSemantics: true,
      filterQuality: FilterQuality.low,
      errorBuilder: (_, _, _) => _fallback,
    );
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: RepaintBoundary(
        key: const ValueKey('reel-backdrop-paint'),
        child: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              const ColoredBox(color: ReelScene.background),
              Opacity(
                opacity: .28,
                child: ColorFiltered(
                  colorFilter: const ColorFilter.matrix([
                    .2126,
                    .7152,
                    .0722,
                    0,
                    0,
                    .2126,
                    .7152,
                    .0722,
                    0,
                    0,
                    .2126,
                    .7152,
                    .0722,
                    0,
                    0,
                    0,
                    0,
                    0,
                    1,
                    0,
                  ]),
                  child: ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                    child: _image(),
                  ),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0, .45, 1],
                    colors: [
                      ReelScene.background.withValues(alpha: .2),
                      ReelScene.background.withValues(alpha: .45),
                      ReelScene.background,
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

ThemeData _neutralReelTheme(BuildContext context) {
  final theme = Theme.of(context);
  return theme.copyWith(
    scaffoldBackgroundColor: AppColors.reelBackground,
    colorScheme: theme.colorScheme.copyWith(
      primary: Colors.white,
      onPrimary: ReelScene.background,
      secondary: Colors.white,
      onSecondary: ReelScene.background,
      secondaryContainer: const Color(0x1FFFFFFF),
      onSecondaryContainer: Colors.white,
      tertiary: Colors.white,
      onTertiary: ReelScene.background,
    ),
    splashColor: const Color(0x14FFFFFF),
    highlightColor: const Color(0x0AFFFFFF),
    focusColor: const Color(0x1FFFFFFF),
    hoverColor: const Color(0x0FFFFFFF),
  );
}

class _ReelHeader extends StatelessWidget {
  const _ReelHeader({
    required this.reelId,
    required this.position,
    required this.count,
    this.actions,
  });

  final String reelId;
  final int position, count;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final sideWidth = actions != null ? 112.0 : (count > 1 ? 64.0 : 0.0);
    final trailing =
        actions ??
        (count > 1
            ? FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '$position / $count',
                  maxLines: 1,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              )
            : const SizedBox.shrink());
    return Row(
      children: [
        SizedBox(width: sideWidth),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              'Танд зориулсан',
              key: ValueKey('reel-header-title-$reelId'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: ReelFooterLayout.headerTitleSize,
                height: ReelFooterLayout.headerTitleHeight,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        ),
        SizedBox(
          width: sideWidth,
          child: Align(alignment: Alignment.centerRight, child: trailing),
        ),
      ],
    );
  }
}

class _StoryPortal extends StatefulWidget {
  const _StoryPortal({
    required this.reelId,
    required this.manga,
    required this.onTap,
  });

  final String reelId;
  final MangaDetailData manga;
  final VoidCallback onTap;

  @override
  State<_StoryPortal> createState() => _StoryPortalState();
}

class _StoryPortalState extends State<_StoryPortal> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final manga = widget.manga;
    final reelId = widget.reelId;
    final rawDescription = manga.description?.trim() ?? '';
    final description = rawDescription.isEmpty
        ? 'Мэдээлэл оруулаагүй.'
        : rawDescription.replaceAll(RegExp(r'\s+'), ' ');
    return AnimatedScale(
      scale: _pressed ? .98 : 1,
      duration: Duration(
        milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 120,
      ),
      child: Semantics(
        button: true,
        label: '${manga.title} — манганы дэлгэрэнгүйг нээх',
        excludeSemantics: true,
        onTap: widget.onTap,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            key: ValueKey('reel-read-$reelId'),
            onTap: widget.onTap,
            onHighlightChanged: (value) => setState(() => _pressed = value),
            borderRadius: BorderRadius.circular(8),
            splashColor: const Color(0x14FFFFFF),
            highlightColor: const Color(0x0AFFFFFF),
            focusColor: const Color(0x1FFFFFFF),
            hoverColor: const Color(0x0FFFFFFF),
            child: SizedBox(
              key: ValueKey('reel-story-portal-$reelId'),
              height: ReelFooterLayout.sourceHeight(context),
              child: Padding(
                padding: const EdgeInsets.only(
                  top: ReelFooterLayout.verticalPadding * 2,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(
                      key: ValueKey('reel-cover-$reelId'),
                      width: ReelFooterLayout.coverWidth,
                      height: ReelFooterLayout.coverHeight,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: ExcludeSemantics(
                          child: MediaImage(manga.cover, fit: BoxFit.cover),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        key: ValueKey('reel-story-copy-$reelId'),
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            manga.title,
                            key: ValueKey('reel-title-$reelId'),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFFF8FAFC),
                              fontSize: ReelFooterLayout.titleSize,
                              fontWeight: FontWeight.w700,
                              height: ReelFooterLayout.titleHeight,
                              letterSpacing: -.2,
                            ),
                          ),
                          const SizedBox(
                            height: ReelFooterLayout.descriptionGap,
                          ),
                          Text(
                            description,
                            key: ValueKey('reel-description-$reelId'),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF9CA3AF),
                              fontSize: ReelFooterLayout.descriptionSize,
                              height: ReelFooterLayout.descriptionHeight,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReelActions extends StatelessWidget {
  const _ReelActions({
    required this.reelId,
    required this.liked,
    required this.muted,
    required this.horizontal,
    required this.onLike,
    required this.onToggleSound,
  });

  final String reelId;
  final bool liked, muted, horizontal;
  final VoidCallback onLike, onToggleSound;

  @override
  Widget build(BuildContext context) {
    final style = IconButton.styleFrom(
      backgroundColor: const Color(0x33000000),
      foregroundColor: Colors.white,
      fixedSize: const Size(48, 48),
      side: BorderSide.none,
      shape: const CircleBorder(),
    );
    final buttons = <Widget>[
      IconButton(
        key: ValueKey('reel-like-$reelId'),
        tooltip: liked ? 'Таалагдсаныг буцаах' : 'Таалагдлаа',
        isSelected: liked,
        style: style,
        icon: const AppSvgIcon(
          AppIconAssets.heartOutline,
          color: Colors.white,
          size: 26,
        ),
        selectedIcon: const AppSvgIcon(
          AppIconAssets.heartFilled,
          color: Color(0xFFFB7185),
          size: 26,
        ),
        onPressed: onLike,
      ),
      SizedBox(width: horizontal ? 4 : 0, height: horizontal ? 0 : 12),
      IconButton(
        key: ValueKey('reel-sound-$reelId'),
        tooltip: muted ? 'Дууг нээх' : 'Дууг хаах',
        style: style,
        icon: _ReelSoundIcon(muted: muted),
        onPressed: onToggleSound,
      ),
    ];
    return Flex(
      direction: horizontal ? Axis.horizontal : Axis.vertical,
      mainAxisSize: MainAxisSize.min,
      children: buttons,
    );
  }
}

class _ReelSoundIcon extends StatelessWidget {
  const _ReelSoundIcon({required this.muted});
  final bool muted;

  @override
  Widget build(BuildContext context) => CustomPaint(
    key: ValueKey(muted ? 'reel-muted-icon' : 'reel-audible-icon'),
    foregroundPainter: muted ? const _MuteSlashPainter() : null,
    child: const AppSvgIcon(
      AppIconAssets.volumeHigh,
      color: Colors.white,
      size: 26,
    ),
  );
}

class _MuteSlashPainter extends CustomPainter {
  const _MuteSlashPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final start = Offset(size.width * .18, size.height * .15);
    final end = Offset(size.width * .85, size.height * .85);
    final paint = Paint()..strokeCap = StrokeCap.round;
    canvas.drawLine(
      start,
      end,
      paint
        ..color = ReelScene.background
        ..strokeWidth = 4,
    );
    canvas.drawLine(
      start,
      end,
      paint
        ..color = Colors.white
        ..strokeWidth = 1.8,
    );
  }

  @override
  bool shouldRepaint(_MuteSlashPainter oldDelegate) => false;
}

class ReelsEmptyState extends StatelessWidget {
  const ReelsEmptyState({super.key, this.message, this.onRetry});

  /// Why the feed could not load, shown above the retry button.
  final String? message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          28,
          32,
          28,
          FloatingTabLayout.contentBottomInset(context) + 24,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 88,
                height: 112,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: const Color(0x1AFFFFFF)),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0x14FFFFFF), Color(0x03FFFFFF)],
                  ),
                ),
                child: const Icon(
                  Icons.video_collection_outlined,
                  color: Colors.white70,
                  size: 36,
                ),
              ),
              const SizedBox(height: 28),
              const Text(
                'Мөчөөс түүх рүү',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Мангануудын богино видеонууд энд харагдана. '
                'Сонирхлыг тань татсан мөчөөс бүтэн түүхийг нь нээгээрэй.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 14,
                  height: 1.6,
                ),
              ),
              if (onRetry != null) ...[
                if (message != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    message!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white54, fontSize: 13),
                  ),
                ],
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: onRetry,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Color(0x33FFFFFF)),
                    minimumSize: const Size(48, 48),
                  ),
                  child: const Text('Дахин оролдох'),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
