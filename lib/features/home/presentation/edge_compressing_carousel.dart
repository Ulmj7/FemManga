import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Keeps each horizontal row on a card boundary without compressing artwork.
class HomeCarouselPhysics extends ScrollPhysics {
  const HomeCarouselPhysics({required this.extent, super.parent});

  final double extent;

  @override
  HomeCarouselPhysics applyTo(ScrollPhysics? ancestor) =>
      HomeCarouselPhysics(extent: extent, parent: buildParent(ancestor));

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if (extent <= 0 ||
        position.outOfRange ||
        (position.pixels >= position.maxScrollExtent && velocity >= 0) ||
        (position.pixels <= position.minScrollExtent && velocity <= 0)) {
      return super.createBallisticSimulation(position, velocity);
    }
    final tolerance = toleranceFor(position);
    var page = position.pixels / extent;
    if (velocity.abs() > tolerance.velocity) page += velocity.sign * .5;
    final target = (page.round() * extent)
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    if ((target - position.pixels).abs() < tolerance.distance) return null;
    return ScrollSpringSimulation(
      const SpringDescription(mass: 1, stiffness: 160, damping: 29),
      position.pixels,
      target,
      velocity,
      tolerance: tolerance,
    );
  }
}

@visibleForTesting
Rect edgeCropRect({
  required double itemLeft,
  required double viewportWidth,
  required double itemWidth,
  required double itemHeight,
}) {
  final itemRight = itemLeft + itemWidth;
  if (itemRight <= 0) {
    return Rect.fromLTWH(itemWidth, 0, 0, itemHeight);
  }
  if (itemLeft >= viewportWidth) {
    return Rect.fromLTWH(0, 0, 0, itemHeight);
  }
  final visibleLeft = math.max(0.0, itemLeft);
  final visibleRight = math.min(viewportWidth, itemRight);
  return Rect.fromLTWH(
    visibleLeft - itemLeft,
    0,
    math.max(0.0, visibleRight - visibleLeft),
    itemHeight,
  );
}

@visibleForTesting
double edgeCoverScale({
  required double itemCenter,
  required double viewportWidth,
  required double itemWidth,
  double maxScale = 1.025,
}) {
  final center = viewportWidth / 2;
  final zoomRange = math.max(1.0, center - itemWidth / 2);
  final progress = (1 - (itemCenter - center).abs() / zoomRange)
      .clamp(0.0, 1.0)
      .toDouble();
  final eased = Curves.easeOutCubic.transform(progress);
  return 1 + (math.max(1.0, maxScale) - 1) * eased;
}

double edgeTitleOpacity({
  required double visibleFraction,
  bool reduceMotion = false,
  double fadeStart = .78,
}) {
  final visible = visibleFraction.clamp(0.0, 1.0).toDouble();
  if (reduceMotion) return visible >= .98 ? 1 : 0;
  final progress = ((visible - fadeStart) / (1 - fadeStart))
      .clamp(0.0, 1.0)
      .toDouble();
  return Curves.easeOutCubic.transform(progress);
}

class EdgeCarouselMotion extends InheritedWidget {
  const EdgeCarouselMotion({
    super.key,
    required this.coverScale,
    required this.visibleFraction,
    this.parallax = 0,
    required super.child,
  });

  final double coverScale;
  final double visibleFraction;
  final double parallax;

  static double parallaxOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<EdgeCarouselMotion>()
          ?.parallax ??
      0;

  static double coverScaleOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<EdgeCarouselMotion>()
          ?.coverScale ??
      1;

  static double visibleFractionOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<EdgeCarouselMotion>()
          ?.visibleFraction ??
      1;

  @override
  bool updateShouldNotify(EdgeCarouselMotion oldWidget) =>
      oldWidget.coverScale != coverScale ||
      oldWidget.visibleFraction != visibleFraction ||
      oldWidget.parallax != parallax;
}

class EdgeCarouselZoomedCover extends StatelessWidget {
  const EdgeCarouselZoomedCover({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final reduce = MediaQuery.disableAnimationsOf(context);
      final width = constraints.maxWidth;
      final overscan = !reduce && width.isFinite && width > 0
          ? (width + 8) / width
          : 1.0;
      return ClipRect(
        child: Transform.translate(
          offset: Offset(
            reduce ? 0 : EdgeCarouselMotion.parallaxOf(context),
            0,
          ),
          child: Transform.scale(
            scale: reduce
                ? 1
                : overscan * EdgeCarouselMotion.coverScaleOf(context),
            child: child,
          ),
        ),
      );
    },
  );
}

class EdgeCarouselGeometry extends InheritedWidget {
  const EdgeCarouselGeometry({
    super.key,
    required this.itemLeft,
    required this.viewportWidth,
    required this.visibleFraction,
    required super.child,
  });

  final double itemLeft;
  final double viewportWidth;
  final double visibleFraction;

  static EdgeCarouselGeometry? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<EdgeCarouselGeometry>();

  @override
  bool updateShouldNotify(EdgeCarouselGeometry oldWidget) =>
      oldWidget.itemLeft != itemLeft ||
      oldWidget.viewportWidth != viewportWidth ||
      oldWidget.visibleFraction != visibleFraction;
}

class EdgeCompressingCarousel extends StatefulWidget {
  const EdgeCompressingCarousel({
    super.key,
    required this.storageKey,
    required this.height,
    required this.itemWidth,
    required this.itemSpacing,
    required this.horizontalPadding,
    required this.borderRadius,
    required this.maxCoverScale,
    required this.itemCount,
    required this.itemBuilder,
    this.foregroundBuilder,
  });

  final PageStorageKey<String> storageKey;
  final double height, itemWidth, itemSpacing, horizontalPadding;
  final BorderRadius borderRadius;
  final double maxCoverScale;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final IndexedWidgetBuilder? foregroundBuilder;

  @override
  State<EdgeCompressingCarousel> createState() =>
      _EdgeCompressingCarouselState();
}

class _EdgeCompressingCarouselState extends State<EdgeCompressingCarousel> {
  late final ScrollController _controller;

  double _itemLeft(int index, double offset) =>
      widget.horizontalPadding +
      index * (widget.itemWidth + widget.itemSpacing) -
      offset;

  @override
  void initState() {
    super.initState();
    _controller = ScrollController();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final foregroundBuilder = widget.foregroundBuilder;
      final foregrounds = foregroundBuilder == null
          ? null
          : List<Widget>.generate(
              widget.itemCount,
              (index) => foregroundBuilder(context, index),
              growable: false,
            );
      return SizedBox(
        height: widget.height,
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned.fill(
              child: ListView.separated(
                key: widget.storageKey,
                controller: _controller,
                scrollDirection: Axis.horizontal,
                physics: HomeCarouselPhysics(
                  extent: widget.itemWidth + widget.itemSpacing,
                  parent: const ClampingScrollPhysics(),
                ),
                padding: EdgeInsets.symmetric(
                  horizontal: widget.horizontalPadding,
                ),
                itemCount: widget.itemCount,
                separatorBuilder: (_, _) => SizedBox(width: widget.itemSpacing),
                itemBuilder: (context, index) => AnimatedBuilder(
                  animation: _controller,
                  child: SizedBox(
                    width: widget.itemWidth,
                    height: widget.height,
                    child: widget.itemBuilder(context, index),
                  ),
                  builder: (context, child) {
                    final offset = _controller.hasClients
                        ? _controller.offset
                        : 0.0;
                    final itemLeft = _itemLeft(index, offset);
                    final cropRect = edgeCropRect(
                      itemLeft: itemLeft,
                      viewportWidth: constraints.maxWidth,
                      itemWidth: widget.itemWidth,
                      itemHeight: widget.height,
                    );
                    final visibleFraction = cropRect.width / widget.itemWidth;
                    final coverScale = MediaQuery.disableAnimationsOf(context)
                        ? 1.0
                        : edgeCoverScale(
                            itemCenter: itemLeft + widget.itemWidth / 2,
                            viewportWidth: constraints.maxWidth,
                            itemWidth: widget.itemWidth,
                            maxScale: math.min(widget.maxCoverScale, 1.025),
                          );
                    final reduce = MediaQuery.disableAnimationsOf(context);
                    final focus =
                        (1 -
                                ((itemLeft +
                                            widget.itemWidth / 2 -
                                            constraints.maxWidth / 2)
                                        .abs() /
                                    math.max(1.0, constraints.maxWidth / 2)))
                            .clamp(0.0, 1.0)
                            .toDouble();
                    final emphasis = Curves.easeInOutCubic.transform(focus);
                    return IgnorePointer(
                      ignoring: visibleFraction < .15,
                      child: SizedBox(
                        key: ValueKey('edge-compress-item-$index'),
                        width: widget.itemWidth,
                        height: widget.height,
                        child: Transform.translate(
                          offset: Offset(0, reduce ? 0 : 3 * (1 - emphasis)),
                          child: Transform.scale(
                            scale: reduce ? 1 : .98 + .02 * emphasis,
                            child: ClipRRect(
                              borderRadius: widget.borderRadius,
                              clipBehavior: Clip.antiAlias,
                              child: EdgeCarouselMotion(
                                coverScale: coverScale,
                                visibleFraction: visibleFraction,
                                parallax:
                                    MediaQuery.disableAnimationsOf(context)
                                    ? 0
                                    : ((constraints.maxWidth / 2 -
                                                      itemLeft -
                                                      widget.itemWidth / 2) /
                                                  math.max(
                                                    1.0,
                                                    constraints.maxWidth / 2,
                                                  ))
                                              .clamp(-1.0, 1.0)
                                              .toDouble() *
                                          4,
                                child: child ?? const SizedBox.shrink(),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            if (foregrounds != null)
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (context, _) {
                      final offset = _controller.hasClients
                          ? _controller.offset
                          : 0.0;
                      return Stack(
                        clipBehavior: Clip.none,
                        children: List<Widget>.generate(widget.itemCount, (
                          index,
                        ) {
                          final itemLeft = _itemLeft(index, offset);
                          final cropRect = edgeCropRect(
                            itemLeft: itemLeft,
                            viewportWidth: constraints.maxWidth,
                            itemWidth: widget.itemWidth,
                            itemHeight: widget.height,
                          );
                          if (cropRect.width <= 0) {
                            return const SizedBox.shrink();
                          }
                          return Positioned(
                            left: itemLeft,
                            top: 0,
                            width: widget.itemWidth,
                            height: widget.height,
                            child: EdgeCarouselGeometry(
                              itemLeft: itemLeft,
                              viewportWidth: constraints.maxWidth,
                              visibleFraction:
                                  cropRect.width / widget.itemWidth,
                              child: foregrounds[index],
                            ),
                          );
                        }),
                      );
                    },
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
