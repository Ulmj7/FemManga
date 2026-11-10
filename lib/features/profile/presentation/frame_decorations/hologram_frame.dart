import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/widgets.dart';
import '../hologram/holo_palette.dart';
import 'frame_decorations.dart';

/// Holo HUD's rings, traces and alert accents expanded into a profile frame.
/// The rotating projection is isolated from the static panels, rails and footer.
class HologramFrameDecoration extends ProfileFrameDecoration {
  const HologramFrameDecoration();

  static const rimWidth = 12.0;
  static const canopyHeight = 174.0;
  static const cycle = Duration(seconds: 8);

  double _width(BuildContext context) =>
      math.min(MediaQuery.sizeOf(context).width, FrameDecorationSpec.maxWidth);

  @override
  Widget topSliver(BuildContext context) => SliverToBoxAdapter(
    child: Align(
      alignment: Alignment.topCenter,
      child: _HologramCanopy(width: _width(context)),
    ),
  );

  @override
  Widget bottomSliver(BuildContext context) => SliverFillRemaining(
    hasScrollBody: false,
    child: Padding(
      padding: EdgeInsets.only(bottom: shellBarClearance(context)),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: IgnorePointer(
          child: ExcludeSemantics(
            child: RepaintBoundary(
              child: CustomPaint(
                key: const ValueKey('frame-decoration-bottom'),
                size: Size(_width(context), _width(context) * .14),
                painter: const _HologramFooterPainter(),
                isComplex: true,
              ),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget postsOverlay() => Positioned.fill(
    child: IgnorePointer(
      child: ExcludeSemantics(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final left in [true, false])
              RepaintBoundary(
                child: SizedBox(
                  key: ValueKey(
                    left
                        ? 'frame-decoration-post-left'
                        : 'frame-decoration-post-right',
                  ),
                  width: rimWidth,
                  child: CustomPaint(
                    painter: _HologramRailPainter(left: left),
                    isComplex: true,
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _HologramCanopy extends StatefulWidget {
  const _HologramCanopy({required this.width});

  final double width;

  @override
  State<_HologramCanopy> createState() => _HologramCanopyState();
}

class _HologramCanopyState extends State<_HologramCanopy>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: HologramFrameDecoration.cycle,
  );
  late final _HologramProjectionPainter _painter = _HologramProjectionPainter(
    _clock,
  );
  ScrollPosition? _scroll;
  bool _motionAllowed = false;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motionAllowed =
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    final scroll = Scrollable.maybeOf(context)?.position;
    if (scroll != _scroll) {
      _scroll?.removeListener(_syncMotion);
      _scroll = scroll;
      _scroll?.addListener(_syncMotion);
    }
    _syncMotion();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncMotion();
  }

  void _syncMotion() {
    final scroll = _scroll;
    final visible =
        scroll == null ||
        !scroll.hasPixels ||
        scroll.pixels <
            widget.width * HologramFrameDecoration.canopyHeight / 480;
    if (_motionAllowed && _foreground && visible) {
      if (!_clock.isAnimating) _clock.repeat();
    } else {
      _clock.stop();
    }
  }

  @override
  void didUpdateWidget(_HologramCanopy oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncMotion();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll?.removeListener(_syncMotion);
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    key: const ValueKey('frame-decoration-top'),
    width: widget.width,
    height: widget.width * HologramFrameDecoration.canopyHeight / 480,
    child: IgnorePointer(
      child: ExcludeSemantics(
        child: Stack(
          fit: StackFit.expand,
          children: [
            const RepaintBoundary(
              child: CustomPaint(
                painter: _HologramCanopyPainter(),
                isComplex: true,
              ),
            ),
            RepaintBoundary(
              child: CustomPaint(
                key: const ValueKey('hologram-projection-layer'),
                painter: _painter,
                willChange: true,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

const _cyan = HoloPalette.cyan;
const _dim = HoloPalette.cyanDim;
const _red = HoloPalette.red;

Paint _stroke(Color color, double width) => Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeJoin = StrokeJoin.bevel
  ..color = color;

void _lightPath(Canvas canvas, Path path, Color color, double width) {
  canvas
    ..drawPath(path, _stroke(color.withValues(alpha: .12), width * 5))
    ..drawPath(path, _stroke(color, width));
}

Path _trace(List<Offset> points) {
  final path = Path()..moveTo(points.first.dx, points.first.dy);
  for (final point in points.skip(1)) {
    path.lineTo(point.dx, point.dy);
  }
  return path;
}

Path _panel(Rect rect, double cut) => Path()
  ..moveTo(rect.left + cut, rect.top)
  ..lineTo(rect.right, rect.top)
  ..lineTo(rect.right, rect.bottom - cut)
  ..lineTo(rect.right - cut, rect.bottom)
  ..lineTo(rect.left, rect.bottom)
  ..lineTo(rect.left, rect.top + cut)
  ..close();

void _drawPanel(Canvas canvas, Rect rect, double cut) {
  final path = _panel(rect, cut);
  canvas
    ..drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_cyan.withValues(alpha: .1), _dim.withValues(alpha: .025)],
        ).createShader(rect),
    )
    ..drawPath(path, _stroke(_cyan.withValues(alpha: .38), .9));
}

class _HologramCanopyPainter extends CustomPainter {
  const _HologramCanopyPainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..scale(size.width / 480);
    // Floating side panels leave the projection silhouetted against the app.
    _drawPanel(canvas, const Rect.fromLTRB(16, 34, 166, 125), 16);
    _drawPanel(canvas, const Rect.fromLTRB(314, 34, 464, 125), 16);
    for (final left in [true, false]) {
      canvas.save();
      if (!left) {
        canvas
          ..translate(480, 0)
          ..scale(-1, 1);
      }
      _lightPath(
        canvas,
        _trace(const [
          Offset(12, 137),
          Offset(12, 24),
          Offset(28, 8),
          Offset(153, 8),
          Offset(169, 24),
        ]),
        _cyan.withValues(alpha: .85),
        1.8,
      );
      _lightPath(
        canvas,
        _trace(const [
          Offset(28, 115),
          Offset(44, 99),
          Offset(125, 99),
          Offset(145, 79),
        ]),
        _cyan.withValues(alpha: .55),
        1,
      );
      for (var i = 0; i < 9; i++) {
        canvas.drawLine(
          Offset(39 + i * 11, 17),
          Offset(43 + i * 11, 17),
          _stroke(i == 7 ? _red : _cyan.withValues(alpha: .65), 2.4),
        );
      }
      for (final point in const [Offset(44, 99), Offset(145, 79)]) {
        canvas
          ..drawCircle(point, 3, Paint()..color = _cyan)
          ..drawCircle(point, 6, _stroke(_dim, .8));
      }
      canvas.restore();
    }
    // A cut-out circuit lattice, rather than a screen-wide grid or tint.
    for (var i = 0; i < 5; i++) {
      final y = 49.0 + i * 8;
      canvas.drawPath(
        _trace([
          Offset(35, y),
          Offset(63 + i * 12, y),
          Offset(69 + i * 12, y - 6),
        ]),
        _stroke(_cyan.withValues(alpha: .13 + i * .025), .8),
      );
    }
    const radar = Offset(385, 69);
    for (var i = 0; i < 24; i++) {
      final angle = i * math.pi / 12;
      final d = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(
        radar + d * 24,
        radar + d * (i % 3 == 0 ? 29 : 26),
        _stroke(_cyan.withValues(alpha: .55), .9),
      );
    }
    canvas
      ..drawCircle(radar, 19, _stroke(_dim, .9))
      ..drawArc(
        Rect.fromCircle(center: radar, radius: 19),
        -.7,
        .7,
        false,
        _stroke(_red, 1.5),
      )
      ..drawPath(
        _trace([radar + const Offset(-8, 0), radar + const Offset(8, 0)]),
        _stroke(_cyan, .9),
      )
      ..drawPath(
        _trace([radar + const Offset(0, -8), radar + const Offset(0, 8)]),
        _stroke(_cyan, .9),
      );
    // Four lock brackets echo the avatar's scan silhouette.
    for (final (sx, sy) in const [
      (-1.0, -1.0),
      (1.0, -1.0),
      (-1.0, 1.0),
      (1.0, 1.0),
    ]) {
      final c = Offset(240 + sx * 60, 76 + sy * 53);
      _lightPath(
        canvas,
        _trace([c + Offset(0, -sy * 13), c, c + Offset(-sx * 13, 0)]),
        _cyan.withValues(alpha: .75),
        1.5,
      );
    }
    final beam = Path()
      ..moveTo(240, 69)
      ..lineTo(320, 145)
      ..lineTo(160, 145)
      ..close();
    canvas.drawPath(
      beam,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_cyan.withValues(alpha: 0), _cyan.withValues(alpha: .07)],
        ).createShader(const Rect.fromLTRB(160, 69, 320, 145)),
    );
    for (var i = 0; i < 3; i++) {
      canvas.drawOval(
        Rect.fromCenter(
          center: const Offset(240, 145),
          width: 160.0 - i * 27,
          height: 28.0 - i * 6,
        ),
        _stroke(_cyan.withValues(alpha: .26 + i * .12), 1),
      );
    }
    _lightPath(
      canvas,
      _trace(const [
        Offset(30, 150),
        Offset(122, 150),
        Offset(137, 164),
        Offset(201, 164),
      ]),
      _cyan.withValues(alpha: .6),
      1.2,
    );
    _lightPath(
      canvas,
      _trace(const [
        Offset(450, 150),
        Offset(358, 150),
        Offset(343, 164),
        Offset(279, 164),
      ]),
      _cyan.withValues(alpha: .6),
      1.2,
    );
    canvas.drawRect(
      const Rect.fromLTWH(226, 164, 28, 2),
      Paint()..color = _red,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HologramCanopyPainter oldDelegate) => false;
}

class _HologramProjectionPainter extends CustomPainter {
  _HologramProjectionPainter(this.clock) : super(repaint: clock);

  final Animation<double> clock;

  static const _vertices = [
    (0.0, -44.0, 0.0),
    (0.0, 44.0, 0.0),
    (34.0, 0.0, 0.0),
    (0.0, 0.0, 34.0),
    (-34.0, 0.0, 0.0),
    (0.0, 0.0, -34.0),
  ];
  static const _faces = [
    (0, 2, 3),
    (0, 3, 4),
    (0, 4, 5),
    (0, 5, 2),
    (1, 3, 2),
    (1, 4, 3),
    (1, 5, 4),
    (1, 2, 5),
  ];
  static const _edges = [
    (0, 2),
    (0, 3),
    (0, 4),
    (0, 5),
    (1, 2),
    (1, 3),
    (1, 4),
    (1, 5),
    (2, 3),
    (3, 4),
    (4, 5),
    (5, 2),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final phase = clock.value * math.pi * 2;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..scale(size.width / 480);
    final center = Offset(240, 77 + math.sin(phase) * 3);
    final points = <(Offset, double)>[];
    for (final (vx, vy, vz) in _vertices) {
      final x = vx * math.cos(phase) + vz * math.sin(phase);
      final z = -vx * math.sin(phase) + vz * math.cos(phase);
      final y = vy * math.cos(.32) - z * math.sin(.32);
      final depth = vy * math.sin(.32) + z * math.cos(.32);
      points.add((center + Offset(x, y) * (1 + depth / 180), depth));
    }
    final faces = [..._faces]
      ..sort(
        (a, b) => (points[a.$1].$2 + points[a.$2].$2 + points[a.$3].$2)
            .compareTo(points[b.$1].$2 + points[b.$2].$2 + points[b.$3].$2),
      );
    for (final (a, b, c) in faces) {
      final depth = (points[a].$2 + points[b].$2 + points[c].$2) / 3;
      final path = _trace([points[a].$1, points[b].$1, points[c].$1])..close();
      canvas.drawPath(
        path,
        Paint()
          ..color = _cyan.withValues(alpha: .055 + (depth + 44) / 88 * .13),
      );
    }
    for (final (a, b) in _edges) {
      final alpha =
          .25 +
          ((points[a].$2 + points[b].$2 + 88) / 176).clamp(0.0, 1.0) * .65;
      _lightPath(
        canvas,
        _trace([points[a].$1, points[b].$1]),
        _cyan.withValues(alpha: alpha),
        1.25,
      );
    }
    for (final (point, depth) in points) {
      canvas
        ..drawCircle(point, 5, Paint()..color = _cyan.withValues(alpha: .08))
        ..drawCircle(
          point,
          depth > 0 ? 2 : 1.4,
          Paint()..color = Colors.white.withValues(alpha: .8),
        );
    }
    // The band eases out at both ends, keeping the scan's wrap invisible.
    final scan = clock.value * 2 - 1;
    final alpha = math.pow(math.sin(clock.value * math.pi), 2).toDouble();
    final y = center.dy + scan * 43;
    final width = 50 * (1 - scan.abs()) + 5;
    final scanRect = Rect.fromLTRB(240 - width, y - 10, 240 + width, y + 4);
    canvas
      ..drawRect(
        scanRect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              _cyan.withValues(alpha: 0),
              _cyan.withValues(alpha: alpha * .22),
              _cyan.withValues(alpha: 0),
            ],
          ).createShader(scanRect),
      )
      ..drawLine(
        Offset(240 - width, y),
        Offset(240 + width, y),
        _stroke(Colors.white.withValues(alpha: alpha * .75), .9),
      );
    final base = Rect.fromCenter(
      center: const Offset(240, 145),
      width: 146,
      height: 24,
    );
    canvas
      ..drawArc(base, phase, .8, false, _stroke(_cyan, 2))
      ..drawArc(base, phase + math.pi, .8, false, _stroke(_cyan, 2))
      ..drawArc(base.inflate(4), -phase + .4, .45, false, _stroke(_red, 1.5));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HologramProjectionPainter oldDelegate) =>
      oldDelegate.clock != clock;
}

class _HologramFooterPainter extends CustomPainter {
  const _HologramFooterPainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..scale(size.width / 480);
    _drawPanel(canvas, const Rect.fromLTRB(72, 20, 408, 55), 12);
    for (final left in [true, false]) {
      canvas.save();
      if (!left) {
        canvas
          ..translate(480, 0)
          ..scale(-1, 1);
      }
      _lightPath(
        canvas,
        _trace(const [
          Offset(16, 16),
          Offset(84, 16),
          Offset(105, 38),
          Offset(184, 38),
          Offset(202, 54),
        ]),
        _cyan.withValues(alpha: .8),
        1.7,
      );
      for (var i = 0; i < 9; i++) {
        canvas.drawLine(
          Offset(115 + i * 8, 47),
          Offset(119 + i * 8, 47),
          _stroke(_cyan.withValues(alpha: .5), 2),
        );
      }
      canvas.drawCircle(const Offset(84, 16), 2.4, Paint()..color = _cyan);
      canvas.restore();
    }
    final diamond = _trace(const [
      Offset(240, 22),
      Offset(256, 38),
      Offset(240, 54),
      Offset(224, 38),
    ])..close();
    canvas.drawPath(diamond, Paint()..color = _cyan.withValues(alpha: .12));
    _lightPath(canvas, diamond, _cyan, 1.2);
    canvas
      ..drawLine(
        const Offset(237, 35),
        const Offset(243, 41),
        _stroke(_red, 1.5),
      )
      ..drawLine(
        const Offset(237, 41),
        const Offset(243, 35),
        _stroke(_red, 1.5),
      );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HologramFooterPainter oldDelegate) => false;
}

class _HologramRailPainter extends CustomPainter {
  const _HologramRailPainter({required this.left});

  final bool left;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    if (!left) {
      canvas
        ..translate(size.width, 0)
        ..scale(-1, 1);
    }
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          colors: [_cyan.withValues(alpha: .09), _cyan.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawLine(
      const Offset(2, 0),
      Offset(2, size.height),
      _stroke(_dim.withValues(alpha: .65), .8),
    );
    for (var y = 14.0; y < size.height; y += 72) {
      _lightPath(
        canvas,
        _trace([
          Offset(3, y),
          Offset(3, y + 25),
          Offset(9, y + 31),
          Offset(9, y + 49),
        ]),
        _cyan.withValues(alpha: .75),
        1.2,
      );
      canvas
        ..drawLine(
          Offset(3, y + 58),
          Offset(7, y + 58),
          _stroke(_cyan.withValues(alpha: .5), 1.6),
        )
        ..drawCircle(Offset(9, y + 49), 1.5, Paint()..color = _cyan);
    }
    for (final y in [42.0, size.height - 130]) {
      if (y >= 0 && y < size.height) {
        canvas.drawRect(
          Rect.fromLTWH(1, y, 3, 9),
          Paint()..color = _red.withValues(alpha: .85),
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HologramRailPainter oldDelegate) =>
      oldDelegate.left != left;
}
