import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../core/app_theme.dart';
import '../../../core/media/cover_image_provider.dart';
import '../domain/ranking.dart';

class WeeklyTopMangaOverlay extends StatefulWidget {
  const WeeklyTopMangaOverlay({super.key, required this.items});

  final List<RankingEntry> items;

  @override
  State<WeeklyTopMangaOverlay> createState() => _WeeklyTopMangaOverlayState();
}

class _WeeklyTopMangaOverlayState extends State<WeeklyTopMangaOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Animation<double> _flight;
  int _index = 0;
  double _dragX = 0;
  double _exitDirection = 1;
  double _nextDirection = 1;
  double _stackDirection = 1;
  bool _transitioning = false;
  bool _advancing = false;

  bool get _disableAnimations => MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    )..addListener(() => setState(() {}));
    _flight = const AlwaysStoppedAnimation(0);
  }

  Future<void> _advance([double? direction]) async {
    if (_transitioning || widget.items.isEmpty) return;
    _transitioning = true;
    _advancing = true;
    _stackDirection = _nextDirection;
    _exitDirection = direction == null || direction == 0
        ? _nextDirection
        : direction.sign;
    _nextDirection = -_exitDirection;
    final width = MediaQuery.sizeOf(context).width;
    final begin = _dragX;
    final end =
        _exitDirection * (width / 2 + math.min(width * .58, 228.0) / 2 + 48);
    _flight = Tween<double>(begin: begin, end: end).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOutCubic),
    );
    _controller.duration = Duration(milliseconds: _disableAnimations ? 0 : 420);
    await _controller.forward(from: 0);
    if (!mounted) return;
    if (_index == widget.items.length - 1) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _index++;
      _dragX = 0;
      _flight = const AlwaysStoppedAnimation(0);
      _transitioning = false;
      _advancing = false;
      _controller.reset();
    });
  }

  void _dragUpdate(DragUpdateDetails details) {
    if (_transitioning) return;
    setState(() => _dragX += details.delta.dx);
  }

  void _dragEnd(DragEndDetails details, {bool cancelled = false}) {
    if (_transitioning) return;
    final velocity = details.primaryVelocity ?? 0;
    if (!cancelled && (_dragX.abs() >= 56 || velocity.abs() >= 550)) {
      _advance(_dragX == 0 ? velocity : _dragX);
      return;
    }
    if (_disableAnimations) {
      setState(() => _dragX = 0);
      return;
    }
    final start = _dragX;
    _transitioning = true;
    _controller.duration = const Duration(milliseconds: 220);
    _flight = Tween<double>(
      begin: start,
      end: 0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));
    _controller.forward(from: 0).whenComplete(() {
      if (!mounted) return;
      setState(() {
        _dragX = 0;
        _flight = const AlwaysStoppedAnimation(0);
        _transitioning = false;
        _controller.reset();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    final size = MediaQuery.sizeOf(context);
    final cardWidth = math.min(size.width * .58, 228.0);
    final cardHeight = cardWidth * 1.5;
    final controlsHeight = math.max(
      44.0,
      MediaQuery.textScalerOf(context).scale(14) * 1.3 + 24,
    );
    final currentOffset = _controller.isAnimating ? _flight.value : _dragX;
    final remaining = widget.items.sublist(_index);

    return Semantics(
      namesRoute: true,
      label: 'Долоо хоногийн шилдэг ${widget.items.length} манга',
      child: Material(
        color: Colors.transparent,
        child: Stack(
          fit: StackFit.expand,
          children: [
            BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
              child: ColoredBox(
                color: AppColors.background.withValues(alpha: .72),
              ),
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _transitioning ? null : () => _advance(),
              child: SafeArea(
                child: Center(
                  child: SizedBox(
                    width: size.width,
                    height: cardHeight + 40 + controlsHeight,
                    child: Stack(
                      alignment: Alignment.topCenter,
                      children: [
                        for (
                          var depth = math.min(remaining.length - 1, 4);
                          depth >= 1;
                          depth--
                        )
                          _stackedCard(
                            remaining[depth],
                            depth: depth,
                            width: cardWidth,
                            height: cardHeight,
                          ),
                        Transform.translate(
                          offset: Offset(currentOffset, 0),
                          child: Transform.rotate(
                            angle: _disableAnimations
                                ? 0
                                : (currentOffset / size.width * .04).clamp(
                                    -.04,
                                    .04,
                                  ),
                            child: GestureDetector(
                              key: const ValueKey('weekly-top-front-card'),
                              behavior: HitTestBehavior.opaque,
                              onTap: _transitioning
                                  ? null
                                  : () =>
                                        Navigator.of(context)
                                            .pop(remaining.first.id),
                              onHorizontalDragUpdate: _dragUpdate,
                              onHorizontalDragEnd: _dragEnd,
                              onHorizontalDragCancel: () =>
                                  _dragEnd(DragEndDetails(), cancelled: true),
                              child: Semantics(
                                button: true,
                                label:
                                    '${remaining.first.title}, ${_index + 1}/${widget.items.length}',
                                child: _cover(
                                  remaining.first,
                                  width: cardWidth,
                                  height: cardHeight,
                                  front: true,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: cardHeight + 24,
                          child: Semantics(
                            button: true,
                            label: 'Хаах',
                            child: FilledButton.icon(
                              key: const ValueKey('weekly-top-close'),
                              onPressed: () => Navigator.of(context).pop(),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(88, 44),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                backgroundColor: AppColors.surface.withValues(
                                  alpha: .92,
                                ),
                                foregroundColor: AppColors.text,
                                shape: const StadiumBorder(),
                              ),
                              icon: const Icon(Icons.close, size: 16),
                              label: const Text('Хаах'),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stackedCard(
    RankingEntry item, {
    required int depth,
    required double width,
    required double height,
  }) {
    final nextDirection = _advancing ? _stackDirection : _nextDirection;
    final direction = depth.isOdd ? -nextDirection : nextDirection;
    final targetDirection = (depth - 1).isOdd
        ? -_nextDirection
        : _nextDirection;
    final progress = _advancing
        ? Curves.easeInOutCubic.transform(_controller.value)
        : 0.0;
    // Match the two side covers' size, tilt, and visible edge.
    final sourceDepth = math.max(2, depth);
    final targetDepth = depth == 1 ? 0 : math.max(2, depth - 1);
    final visualDepth = sourceDepth + (targetDepth - sourceDepth) * progress;
    final offset = lerpDouble(
      direction * (30 + sourceDepth * 8),
      depth == 1 ? 0 : targetDirection * (30 + targetDepth * 8),
      progress,
    )!;
    final angle = lerpDouble(
      direction * (.045 + sourceDepth * .006),
      depth == 1 ? 0 : targetDirection * (.045 + targetDepth * .006),
      progress,
    )!;
    return Transform.translate(
      offset: Offset(_disableAnimations ? 0 : offset, visualDepth * 3),
      child: Transform.rotate(
        angle: _disableAnimations ? 0 : angle,
        child: Transform.scale(
          scale: _disableAnimations ? 1 : 1 - visualDepth * .035,
          child: _cover(
            item,
            width: width,
            height: height,
            prominence: depth == 1 ? progress : 0,
          ),
        ),
      ),
    );
  }

  Widget _cover(
    RankingEntry item, {
    required double width,
    required double height,
    bool front = false,
    double prominence = 0,
  }) => Container(
    width: width,
    height: height,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(
        color: Color.lerp(
          AppColors.text.withValues(alpha: .12),
          AppColors.gold,
          front ? 1 : prominence,
        )!,
        width: front ? 2 : 1 + prominence,
      ),
      boxShadow: const [
        BoxShadow(
          color: Color(0x99000000),
          blurRadius: 28,
          offset: Offset(0, 16),
        ),
      ],
    ),
    child: item.coverPath.isEmpty
        ? const Center(
            child: Icon(
              Icons.menu_book_rounded,
              size: 48,
              color: AppColors.muted,
            ),
          )
        : Image(
            image: coverImageProvider(item.coverPath),
            fit: BoxFit.cover,
            filterQuality: FilterQuality.high,
            errorBuilder: (_, _, _) => const Center(
              child: Icon(
                Icons.menu_book_rounded,
                size: 48,
                color: AppColors.muted,
              ),
            ),
          ),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
