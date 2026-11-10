import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../../../core/app_theme.dart';
import '../../../core/media/cover_image_provider.dart';
import 'stage_painters.dart';
import 'theater_item.dart';
import 'theater_poster_card.dart';

int circularOffset(int index, int active, int count) {
  if (count < 3) return index - active;
  var d = (index - active + count) % count;
  if (d > count / 2) d -= count;
  return d;
}

class TheaterStage extends StatefulWidget {
  const TheaterStage({
    super.key,
    required this.items,
    required this.onItemSelected,
    this.stageTopInset,
    this.autoplayInterval = const Duration(seconds: 5),
    this.autoplayEnabled = true,
  });
  final List<TheaterItem> items;
  final ValueChanged<TheaterItem> onItemSelected;
  final double? stageTopInset;
  final Duration autoplayInterval;
  final bool autoplayEnabled;
  @override
  State<TheaterStage> createState() => _TheaterStageState();
}

class _TheaterStageState extends State<TheaterStage>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  static final _entranceSpring = SpringSimulation(
    const SpringDescription(mass: 1, stiffness: 260, damping: 30),
    0,
    1,
    0,
  );
  late final AnimationController _opening;
  late final AnimationController _movement;
  final _focus = FocusNode(debugLabel: 'Theater carousel');
  final _preloaded = <String>{};
  Timer? _timer;
  int _active = 0;
  List<double> _from = [];
  bool _reduce = false, _hover = false, _focused = false, _dragging = false;
  bool _foreground = true, _initialized = false;
  double _drag = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _opening = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1700),
    );
    _movement = AnimationController.unbounded(vsync: this, value: 1);
    _from = List.generate(
      widget.items.length,
      (i) => circularOffset(i, 0, widget.items.length).toDouble(),
    );
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
    if (!_initialized) {
      _initialized = true;
      if (_reduce) {
        _opening.value = 1;
      } else {
        _opening.forward();
      }
    } else if (_reduce) {
      _opening.value = 1;
      _movement.value = 1;
    }
    _resetTimer();
    _precacheNearby();
  }

  @override
  void didUpdateWidget(TheaterStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldId = oldWidget.items.isEmpty
        ? null
        : oldWidget.items[_active.clamp(0, oldWidget.items.length - 1)].id;
    final retained = widget.items.indexWhere((item) => item.id == oldId);
    _active = retained < 0 ? 0 : retained;
    _from = List.generate(
      widget.items.length,
      (i) => circularOffset(i, _active, widget.items.length).toDouble(),
    );
    _movement.value = 1;
    _resetTimer();
    _precacheNearby();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _resetTimer();
  }

  void _resetTimer() {
    _timer?.cancel();
    if (!mounted ||
        _reduce ||
        !_foreground ||
        _hover ||
        _focused ||
        _dragging ||
        !widget.autoplayEnabled ||
        widget.items.length < 2 ||
        widget.autoplayInterval <= Duration.zero) {
      return;
    }
    _timer = Timer(widget.autoplayInterval, () => _select(_active + 1));
  }

  void _precacheNearby() {
    if (widget.items.isEmpty) return;
    final desktop = MediaQuery.sizeOf(context).width >= 768;
    for (var delta = 0; delta <= (desktop ? 3 : 2); delta++) {
      for (final sign in delta == 0 ? [1] : [1, -1]) {
        final item =
            widget.items[(_active + delta * sign) % widget.items.length];
        final path = item.posterAssetPath;
        if (path != null && _preloaded.add(path)) {
          precacheImage(
            coverImageProvider(path),
            context,
            onError: (_, stack) {},
          );
        }
      }
    }
  }

  double _position(int i) {
    final target = circularOffset(i, _active, widget.items.length).toDouble();
    // The far card exits behind a curtain before reappearing at the other
    // side; it must never cross the active artwork during circular wrapping.
    if (widget.items.length >= 3 && (_from[i] - target).abs() > 1.5) {
      final t = _movement.value.clamp(0.0, 1.0);
      final edge = math.max(_from[i].abs(), target.abs()) + 1;
      return t < .5
          ? _from[i] + (_from[i].sign * edge - _from[i]) * t * 2
          : target.sign * edge + (target - target.sign * edge) * (t - .5) * 2;
    }
    return _from[i] + (target - _from[i]) * _movement.value;
  }

  void _finishEntrance() {
    if (_opening.value < 1) _opening.value = 1;
  }

  void _select(int index) {
    if (widget.items.isEmpty) return;
    _finishEntrance();
    final next = index % widget.items.length;
    if (next != _active) {
      final positions = List.generate(widget.items.length, _position);
      setState(() {
        _from = positions;
        _active = next;
      });
      if (_reduce) {
        _movement.value = 1;
      } else {
        _movement.animateWith(
          SpringSimulation(
            const SpringDescription(mass: 1, stiffness: 260, damping: 30),
            0,
            1,
            0,
          ),
        );
      }
      _precacheNearby();
    }
    _resetTimer();
  }

  void _open() {
    if (widget.items.isEmpty || _dragging) return;
    _finishEntrance();
    _resetTimer();
    widget.onItemSelected(widget.items[_active]);
  }

  double _phase(double start, double duration) =>
      ((_opening.value * 1700 - start) / duration).clamp(0.0, 1.0);

  Widget _decoration(CustomPainter painter) => ExcludeSemantics(
    child: IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(painter: painter, child: const SizedBox.expand()),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final desktop = w >= 768;
        final height = w >= 1024
            ? 600.0
            : desktop
            ? 520.0
            : (MediaQuery.sizeOf(context).height * .42).clamp(360.0, 460.0);
        final inset = widget.stageTopInset ?? (desktop ? 0.0 : 80.0);
        final posterWidth = w >= 1024
            ? 200.0
            : desktop
            ? 180.0
            : math.min(w * .34, 132.0);
        final spacing = desktop
            ? math.min(w * .23, 250.0)
            : math.min(w * .4, 148.0);
        final posterY = desktop ? height * .5 : height * .56 + 3;
        final valanceHeight = desktop ? height * .19 : inset + height * .11 - 2;
        final curtainWidth = w * .62;
        final staticBackdrop = _decoration(const StageBackdropPainter());
        final spotlight = _decoration(
          SpotlightPainter(stageTopInset: desktop ? 0 : inset),
        );
        final curtains = [
          for (final right in [false, true])
            _decoration(CurtainPainter(right: right)),
        ];
        return Semantics(
          label: 'Тайзан дээрх гаргалтууд',
          value: widget.items[_active].title,
          container: true,
          child: Focus(
            focusNode: _focus,
            onFocusChange: (value) {
              setState(() => _focused = value);
              _resetTimer();
            },
            onKeyEvent: (_, event) {
              if (event is! KeyDownEvent) return KeyEventResult.ignored;
              if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
                _select(_active - 1);
                return KeyEventResult.handled;
              }
              if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
                _select(_active + 1);
                return KeyEventResult.handled;
              }
              // Focused buttons handle their own activation.
              if (_focus.hasPrimaryFocus &&
                  (event.logicalKey == LogicalKeyboardKey.enter ||
                      event.logicalKey == LogicalKeyboardKey.space)) {
                _open();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: MouseRegion(
              onEnter: (_) {
                _hover = true;
                _resetTimer();
              },
              onExit: (_) {
                _hover = false;
                _resetTimer();
              },
              child: SizedBox(
                key: const ValueKey('theater-stage'),
                height: height,
                width: w,
                child: ClipRect(
                  child: ColoredBox(
                    color: AppColors.background,
                    child: AnimatedBuilder(
                      animation: Listenable.merge([_opening, _movement]),
                      builder: (context, _) {
                        final light = _phase(800, 700);
                        final open = const Cubic(
                          .22,
                          .61,
                          .36,
                          1,
                        ).transform(_phase(250, 1000));
                        final indices =
                            List.generate(widget.items.length, (i) => i)..sort(
                              (a, b) =>
                                  _position(b)
                                      .abs()
                                      .compareTo(_position(a).abs()),
                            );
                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            Opacity(
                              opacity: _phase(0, 400),
                              child: staticBackdrop,
                            ),
                            Opacity(
                              opacity: light,
                              child: Transform.rotate(
                                angle: (1 - light) * -.05236,
                                child: spotlight,
                              ),
                            ),
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onHorizontalDragStart: (_) {
                                _finishEntrance();
                                _drag = 0;
                                _dragging = true;
                                _resetTimer();
                              },
                              onHorizontalDragUpdate: (details) =>
                                  setState(() => _drag += details.delta.dx),
                              onHorizontalDragCancel: () {
                                setState(() {
                                  _drag = 0;
                                  _dragging = false;
                                });
                                _resetTimer();
                              },
                              onHorizontalDragEnd: (details) {
                                final power =
                                    _drag.abs() *
                                    details.velocity.pixelsPerSecond.dx;
                                if (_drag < -48 || power < -10000) {
                                  _select(_active + 1);
                                } else if (_drag > 48 || power > 10000) {
                                  _select(_active - 1);
                                }
                                setState(() {
                                  _drag = 0;
                                  _dragging = false;
                                });
                                _resetTimer();
                              },
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  for (final i in indices)
                                    if (_position(i).abs() <=
                                        (desktop ? 2.8 : 1.8))
                                      _buildGroundShadow(
                                        i,
                                        w,
                                        posterY,
                                        posterWidth,
                                        spacing,
                                        desktop,
                                        height,
                                      ),
                                  for (final i in indices) ...[
                                    if (_position(i).abs() <=
                                        (desktop ? 2.8 : 1.8))
                                      _buildPoster(
                                        i,
                                        w,
                                        posterY,
                                        posterWidth,
                                        spacing,
                                        desktop,
                                      ),
                                  ],
                                ],
                              ),
                            ),
                            IgnorePointer(
                              child: ExcludeSemantics(
                                child: Opacity(
                                  opacity: light,
                                  child: const DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: RadialGradient(
                                        center: Alignment(0, -.1),
                                        radius: .75,
                                        colors: [
                                          Colors.transparent,
                                          Colors.transparent,
                                          Color(0xB8020617),
                                        ],
                                        stops: [0, .45, 1],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            for (var i = 0; i < 2; i++)
                              Positioned(
                                top: 0,
                                bottom: 0,
                                left: i == 0
                                    ? -curtainWidth *
                                          (desktop ? .84 : .80) *
                                          open
                                    : null,
                                right: i == 1
                                    ? -curtainWidth *
                                          (desktop ? .84 : .80) *
                                          open
                                    : null,
                                width: curtainWidth,
                                child: curtains[i],
                              ),
                            Positioned(
                              top: 0,
                              left: 0,
                              right: 0,
                              height: valanceHeight,
                              child: _decoration(const ValancePainter()),
                            ),
                            _decoration(const ProsceniumPainter()),
                            if (_focused)
                              IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                      color: AppColors.goldLight,
                                      width: 2,
                                    ),
                                  ),
                                ),
                              ),
                            if (desktop && widget.items.length > 1) ...[
                              Positioned(
                                left: w >= 1024 ? 32 : 20,
                                top: height / 2 - 22,
                                child: _arrow(false),
                              ),
                              Positioned(
                                right: w >= 1024 ? 32 : 20,
                                top: height / 2 - 22,
                                child: _arrow(true),
                              ),
                            ],
                            Positioned(
                              left: 16,
                              right: 16,
                              bottom: desktop ? 16 : 8,
                              child: IgnorePointer(
                                ignoring: _phase(1100, 400) == 0,
                                child: Opacity(
                                  opacity: _phase(1100, 400),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (desktop)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            bottom: 8,
                                          ),
                                          child: FilledButton(
                                            onPressed: _open,
                                            style: FilledButton.styleFrom(
                                              minimumSize: const Size(0, 44),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 28,
                                                  ),
                                            ),
                                            child: const Text(
                                              'Уншиж эхлэх',
                                              style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        ),
                                      if (widget.items.length > 1)
                                        _indicators(),
                                    ],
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
            ),
          ),
        );
      },
    );
  }

  Widget _indicators() => Wrap(
    alignment: WrapAlignment.center,
    children: [
      for (var i = 0; i < widget.items.length; i++)
        Semantics(
          button: true,
          selected: i == _active,
          label: '${i + 1}-р гаргалт руу очих',
          child: InkWell(
            key: ValueKey('indicator-$i'),
            borderRadius: BorderRadius.circular(20),
            onTap: () => _select(i),
            child: SizedBox(
              width: 24,
              height: 36,
              child: Center(
                child: AnimatedContainer(
                  duration: Duration(milliseconds: _reduce ? 0 : 500),
                  width: i == _active ? 20 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    color: i == _active
                        ? AppColors.gold
                        : Colors.white.withValues(alpha: .4),
                    boxShadow: i == _active
                        ? [
                            BoxShadow(
                              color: AppColors.gold.withValues(alpha: .6),
                              blurRadius: 12,
                            ),
                          ]
                        : null,
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );

  Widget _arrow(bool next) => IconButton.filledTonal(
    tooltip: next ? 'Дараагийн гаргалт' : 'Өмнөх гаргалт',
    onPressed: () => _select(_active + (next ? 1 : -1)),
    style: IconButton.styleFrom(
      foregroundColor: AppColors.text,
      backgroundColor: Colors.white.withValues(alpha: .1),
      side: BorderSide(color: Colors.white.withValues(alpha: .1)),
      minimumSize: const Size(44, 44),
    ),
    icon: Icon(next ? Icons.chevron_right : Icons.chevron_left, size: 20),
  );

  Widget _buildPoster(
    int i,
    double w,
    double y,
    double width,
    double spacing,
    bool desktop,
  ) {
    final d = _position(i);
    final target = circularOffset(i, _active, widget.items.length);
    final visible = target.abs() <= (desktop ? 2 : 1);
    final visibility = ((desktop ? 3.0 : 2.0) - d.abs()).clamp(0.0, 1.0);
    final elapsed = (_opening.value * 1700 - 950 - target.abs() * 80) / 1000;
    final entry = _reduce || _opening.isCompleted
        ? 1.0
        : _entranceSpring.x(math.max(0, elapsed)).clamp(0.0, 1.0);
    final scale = (1 - d.abs() * .13).clamp(.6, 1.0) * (.9 + entry * .1);
    final transform = _posterTransform(d, entry, scale, spacing, desktop);
    final posterHeight = _posterHeight(width);
    return Positioned(
      left: (w - width) / 2,
      top: y - posterHeight / 2,
      width: width,
      height: posterHeight,
      child: Transform(
        alignment: Alignment.center,
        transform: transform,
        child: IgnorePointer(
          ignoring: !visible || entry == 0,
          child: ExcludeSemantics(
            excluding: !visible || entry == 0,
            child: Opacity(
              opacity: visibility * entry,
              child: Semantics(
                button: true,
                selected: i == _active,
                label: i == _active
                    ? widget.items[i].title
                    : '${widget.items[i].title} — гол тайзанд гаргах',
                hint: i == _active ? 'Цувралыг нээх' : null,
                child: GestureDetector(
                  key: ValueKey('poster-$i'),
                  onTap: () {
                    if (_dragging) return;
                    if (i == _active) {
                      _open();
                    } else {
                      _select(i);
                    }
                  },
                  child: TheaterPosterCard(
                    item: widget.items[i],
                    active: i == _active,
                    dim: (d.abs() * .4).clamp(0.0, .8),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Matrix4 _posterTransform(
    double d,
    double entry,
    double scale,
    double spacing,
    bool desktop,
  ) => Matrix4.identity()
    ..setEntry(3, 2, -1 / 1100)
    ..translateByDouble(
      d * spacing + (_reduce ? 0 : _drag * (desktop ? .25 : .35)),
      (1 - entry) * 44,
      -d.abs() * 110,
      1,
    )
    ..rotateY(-d * 28 * math.pi / 180)
    ..scaleByDouble(scale, scale, scale, 1);

  // The website applies the 3:4 ratio to the artwork inside a 3px frame.
  double _posterHeight(double width) => (width - 6) * 4 / 3 + 6;

  Widget _buildGroundShadow(
    int i,
    double w,
    double y,
    double width,
    double spacing,
    bool desktop,
    double stageHeight,
  ) {
    final d = _position(i);
    final target = circularOffset(i, _active, widget.items.length);
    final elapsed = (_opening.value * 1700 - 950 - target.abs() * 80) / 1000;
    final entry = _reduce || _opening.isCompleted
        ? 1.0
        : _entranceSpring.x(math.max(0, elapsed)).clamp(0.0, 1.0);
    final scale = (1 - d.abs() * .13).clamp(.6, 1.0) * (.9 + entry * .1);
    final transform = _posterTransform(d, entry, scale, spacing, desktop);
    final halfHeight = _posterHeight(width) / 2;
    final bottom = MatrixUtils.transformPoint(transform, Offset(0, halfHeight));
    final left = MatrixUtils.transformPoint(
      transform,
      Offset(-width / 2, halfHeight),
    );
    final right = MatrixUtils.transformPoint(
      transform,
      Offset(width / 2, halfHeight),
    );
    final x = w / 2 + bottom.dx;
    final projectedWidth = (right.dx - left.dx).abs();
    final floorTop = stageHeight * .7;
    final anchorY = math.max(floorTop + 4, y + bottom.dy);
    final remaining = math.max(0.0, stageHeight - anchorY - 4);
    final castLength = math.min(72.0, remaining);
    final visibility = ((desktop ? 3.0 : 2.0) - d.abs()).clamp(0.0, 1.0);
    return Positioned(
      left: 0,
      top: floorTop,
      width: w,
      height: stageHeight - floorTop,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: Opacity(
            opacity: visibility * entry * (1 - d.abs() * .18).clamp(.4, 1.0),
            child: ClipRect(
              child: CustomPaint(
                painter: TheaterGroundShadowPainter(
                  anchor: Offset(x, anchorY - floorTop),
                  projectedWidth: projectedWidth,
                  castLength: castLength,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _opening.dispose();
    _movement.dispose();
    _focus.dispose();
    super.dispose();
  }
}
