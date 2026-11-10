import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../../core/widgets.dart';
import '../solar_system/solar_planet.dart';
import 'frame_decorations.dart';

/// Only the canopy's planet layer animates. Its recorded surfaces and sun are
/// reused; the nebula, footer and narrow rims remain separate static layers.
class SolarSystemFrameDecoration extends ProfileFrameDecoration {
  const SolarSystemFrameDecoration();

  static const rimWidth = 12.0;

  @override
  Widget topSliver(BuildContext context) =>
      SliverToBoxAdapter(child: _art(context, bottom: false));

  @override
  Widget bottomSliver(BuildContext context) => SliverFillRemaining(
    hasScrollBody: false,
    child: Padding(
      padding: EdgeInsets.only(bottom: shellBarClearance(context)),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: _art(context, bottom: true),
      ),
    ),
  );

  Widget _art(BuildContext context, {required bool bottom}) {
    final width = math.min(
      MediaQuery.sizeOf(context).width,
      FrameDecorationSpec.maxWidth,
    );
    return Align(
      alignment: bottom ? Alignment.bottomCenter : Alignment.topCenter,
      child: bottom
          ? RepaintBoundary(
              child: CustomPaint(
                key: ValueKey(
                  bottom ? 'frame-decoration-bottom' : 'frame-decoration-top',
                ),
                size: Size(width, width * .16),
                painter: _SolarArtworkPainter(bottom: bottom),
                isComplex: true,
              ),
            )
          : _SolarCanopy(width: width),
    );
  }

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
                    painter: _CosmicRimPainter(left: left),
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

const _violet = Color(0xFF9E76EC);
const _ice = Color(0xFFA9D9FF);
const _rose = Color(0xFFD894ED);

const _solarCenter = Offset(240, 96);
const _solarRadius = 44.0;
const _canopyHeight = 192.0;
const _orbitCycle = Duration(seconds: 48);

class _Orbit {
  const _Orbit(
    this.planet,
    this.radius,
    this.orbit,
    this.revolutions,
    this.phase,
  );

  final SolarPlanet planet;
  final double radius;
  final double orbit;
  final int revolutions;
  final double phase;
}

// Compressed distances keep the frame readable; integer turns join seamlessly.
const _orbits = [
  _Orbit(SolarPlanet.mercury, 4, 70, 8, .4),
  _Orbit(SolarPlanet.venus, 7, 89, 6, 2.4),
  _Orbit(SolarPlanet.earth, 10, 108, 4, 5.6),
  _Orbit(SolarPlanet.mars, 6, 127, 3, 3.7),
  _Orbit(SolarPlanet.jupiter, 19, 148, 2, .95),
  _Orbit(SolarPlanet.saturn, 16, 168, 1, 2.8),
  _Orbit(SolarPlanet.uranus, 10, 188, 1, 4),
  _Orbit(SolarPlanet.neptune, 11, 204, 1, 5.7),
];

class _SolarCanopy extends StatefulWidget {
  const _SolarCanopy({required this.width});

  final double width;

  @override
  State<_SolarCanopy> createState() => _SolarCanopyState();
}

class _SolarCanopyState extends State<_SolarCanopy>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _clock;
  late final List<ui.Picture> _surfaces;
  late final ui.Picture _sun;
  late final _OrbitPainter _painter;
  ScrollPosition? _scroll;
  bool _motionAllowed = false;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    _clock = AnimationController(vsync: this, duration: _orbitCycle);
    _surfaces = [
      for (final body in _orbits)
        _record(
          (canvas) => paintSolarPlanet(
            canvas,
            body.planet,
            Offset.zero,
            body.radius,
            _solarCenter,
            detailed: true,
            shaded: false,
          ),
        ),
    ];
    _sun = _record(
      (canvas) =>
          const _SolarArtworkPainter(bottom: false)
              ._sun(canvas, _solarCenter, _solarRadius),
    );
    _painter = _OrbitPainter(_clock, _surfaces, _sun);
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  ui.Picture _record(void Function(Canvas) draw) {
    final recorder = ui.PictureRecorder();
    draw(Canvas(recorder));
    return recorder.endRecording();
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
        scroll.pixels < widget.width * _canopyHeight / 480;
    if (_motionAllowed && _foreground && visible) {
      if (!_clock.isAnimating) _clock.repeat();
    } else {
      _clock.stop();
    }
  }

  @override
  void didUpdateWidget(_SolarCanopy oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncMotion();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll?.removeListener(_syncMotion);
    _clock.dispose();
    for (final surface in _surfaces) {
      surface.dispose();
    }
    _sun.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    key: const ValueKey('frame-decoration-top'),
    width: widget.width,
    height: widget.width * _canopyHeight / 480,
    child: IgnorePointer(
      child: ExcludeSemantics(
        child: Stack(
          fit: StackFit.expand,
          children: [
            const RepaintBoundary(
              child: CustomPaint(
                painter: _SolarArtworkPainter(bottom: false),
                isComplex: true,
              ),
            ),
            RepaintBoundary(
              child: CustomPaint(
                key: const ValueKey('solar-orbit-layer'),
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

class _OrbitPainter extends CustomPainter {
  _OrbitPainter(this.clock, this.surfaces, this.sun) : super(repaint: clock);

  final Animation<double> clock;
  final List<ui.Picture> surfaces;
  final ui.Picture sun;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / 480);
    final bodies = <(double, int, Offset)>[];
    for (var i = 0; i < _orbits.length; i++) {
      final body = _orbits[i];
      final angle = body.phase + clock.value * math.pi * 2 * body.revolutions;
      final depth = math.sin(angle);
      bodies.add((
        depth,
        i,
        _solarCenter +
            Offset(math.cos(angle) * body.orbit, depth * body.orbit * .32),
      ));
    }
    bodies.sort((a, b) => a.$1.compareTo(b.$1));
    for (final body in bodies.where((body) => body.$1 < 0)) {
      _planet(canvas, body);
    }
    canvas.drawPicture(sun);
    for (final body in bodies.where((body) => body.$1 >= 0)) {
      _planet(canvas, body);
    }
    canvas.restore();
  }

  void _planet(Canvas canvas, (double, int, Offset) body) {
    final (depth, index, position) = body;
    final scale = 1 + depth * .08;
    canvas.save();
    canvas.translate(position.dx, position.dy);
    canvas.scale(scale);
    canvas.drawPicture(surfaces[index]);
    paintSolarPlanetShadow(
      canvas,
      Offset.zero,
      _orbits[index].radius,
      (_solarCenter - position) / scale,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OrbitPainter oldDelegate) =>
      oldDelegate.clock != clock ||
      oldDelegate.surfaces != surfaces ||
      oldDelegate.sun != sun;
}

void _glow(
  Canvas canvas,
  Offset center,
  double radius,
  Color color,
  double alpha,
) {
  final rect = Rect.fromCircle(center: center, radius: radius);
  canvas.drawCircle(
    center,
    radius,
    Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: alpha),
          color.withValues(alpha: alpha * .4),
          color.withValues(alpha: 0),
        ],
        stops: const [0, .35, 1],
      ).createShader(rect),
  );
}

void _star(
  Canvas canvas,
  Offset position,
  double radius,
  Color color, {
  bool flare = false,
}) {
  canvas.drawCircle(position, radius, Paint()..color = color);
  if (!flare) return;
  _glow(canvas, position, radius * 7, color, .24);
  final paint = Paint()
    ..color = color.withValues(alpha: .75)
    ..strokeWidth = .65;
  canvas
    ..drawLine(
      position - Offset(radius * 4, 0),
      position + Offset(radius * 4, 0),
      paint,
    )
    ..drawLine(
      position - Offset(0, radius * 5),
      position + Offset(0, radius * 5),
      paint,
    );
}

class _SolarArtworkPainter extends CustomPainter {
  const _SolarArtworkPainter({required this.bottom});

  final bool bottom;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.scale(size.width / 480);
    if (bottom) {
      _footer(canvas);
    } else {
      _crown(canvas);
    }
    canvas.restore();
  }

  void _crown(Canvas canvas) {
    const sun = _solarCenter;
    final random = math.Random(731);
    // An airy nebula connects the planets and tapers into the edge rims.
    for (var i = 0; i < 76; i++) {
      final x = random.nextDouble() * 480;
      final y =
          164 + math.sin(x / 480 * math.pi) * 7 + random.nextDouble() * 16;
      _glow(
        canvas,
        Offset(x, y),
        12 + random.nextDouble() * 25,
        i % 3 == 0
            ? _rose
            : i % 3 == 1
            ? _violet
            : _ice,
        .08 + random.nextDouble() * .19,
      );
    }
    // The planet canopy is clear underneath, so the user's cover stays theirs.
    final orbit = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8
      ..color = _ice.withValues(alpha: .21);
    for (final body in _orbits) {
      canvas.drawOval(
        Rect.fromCenter(
          center: sun,
          width: body.orbit * 2,
          height: body.orbit * .64,
        ),
        orbit,
      );
    }
    for (var i = 0; i < 105; i++) {
      _star(
        canvas,
        Offset(6 + random.nextDouble() * 468, 12 + random.nextDouble() * 168),
        .35 + random.nextDouble() * .85,
        (i.isEven ? _ice : const Color(0xFFF0D8FF)).withValues(
          alpha: .28 + random.nextDouble() * .65,
        ),
        flare: i % 19 == 0,
      );
    }
    for (final (position, radius) in const [
      (Offset(28, 58), 1.4),
      (Offset(236, 27), 1.1),
      (Offset(451, 108), 1.3),
      (Offset(214, 127), 1.2),
    ]) {
      _star(canvas, position, radius, const Color(0xFFECE0FF), flare: true);
    }
  }

  void _sun(Canvas canvas, Offset center, double radius) {
    _glow(canvas, center, radius * 2.1, const Color(0xFFFF922D), .38);
    _glow(canvas, center, radius * 1.35, const Color(0xFFFFD46B), .6);
    final random = math.Random(91);
    final flame = Paint()..color = const Color(0x88FFBA46);
    for (var i = 0; i < 38; i++) {
      final angle = i * math.pi * 2 / 38;
      Offset at(double a, double r) =>
          center + Offset(math.cos(a), math.sin(a)) * r;
      final edge = at(angle - .055, radius * .94);
      final tip = at(angle + .035, radius + 2 + random.nextDouble() * 7);
      final end = at(angle + .075, radius * .95);
      canvas.drawPath(
        Path()
          ..moveTo(edge.dx, edge.dy)
          ..quadraticBezierTo(tip.dx, tip.dy, end.dx, end.dy)
          ..close(),
        flame,
      );
    }
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-.3, -.4),
          colors: [Color(0xFFFFF3B2), Color(0xFFFFC343), Color(0xFFE77519)],
          stops: [0, .58, 1],
        ).createShader(rect),
    );
    canvas.save();
    canvas.clipPath(Path()..addOval(rect));
    for (var i = 0; i < 85; i++) {
      canvas.drawCircle(
        center +
            Offset(
              (random.nextDouble() * 2 - 1) * radius,
              (random.nextDouble() * 2 - 1) * radius,
            ),
        .3 + random.nextDouble() * 1.5,
        Paint()..color = const Color(0x35FFF9C7),
      );
    }
    canvas.restore();
  }

  void _footer(Canvas canvas) {
    final random = math.Random(825);
    for (var i = 0; i < 65; i++) {
      final x = random.nextDouble() * 480;
      final y = 51 + math.sin(x / 480 * math.pi) * 14;
      _glow(
        canvas,
        Offset(x, y),
        10 + random.nextDouble() * 20,
        i.isEven ? _violet : _ice,
        .1 + random.nextDouble() * .17,
      );
    }
    canvas.drawPath(
      Path()
        ..moveTo(4, 40)
        ..cubicTo(110, 83, 367, 83, 476, 40),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .7
        ..color = const Color(0x999C8DD8),
    );
    // A quiet asteroid belt closes the frame without another large planet.
    for (var i = 0; i < 95; i++) {
      final x = 10 + random.nextDouble() * 460;
      final y = 36 + math.sin(x / 480 * math.pi) * 30 + random.nextDouble() * 9;
      _star(
        canvas,
        Offset(x, y),
        .4 + random.nextDouble() * 1.2,
        _ice.withValues(alpha: .35 + random.nextDouble() * .5),
        flare: i % 29 == 0,
      );
    }
    _star(
      canvas,
      const Offset(240, 62),
      1.6,
      const Color(0xFFF2E3FF),
      flare: true,
    );
  }

  @override
  bool shouldRepaint(_SolarArtworkPainter oldDelegate) =>
      oldDelegate.bottom != bottom;
}

class _CosmicRimPainter extends CustomPainter {
  const _CosmicRimPainter({required this.left});

  final bool left;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    if (!left) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          colors: [
            Color(0x006144BD),
            Color(0x777659C3),
            Color(0x389E91E3),
            Color(0x009E91E3),
          ],
          stops: [0, .35, .6, 1],
        ).createShader(Offset.zero & size),
    );
    final random = math.Random(left ? 415 : 916);
    final count = (size.height / 10).ceil();
    for (var i = 0; i < count; i++) {
      final y = i * 10.0 + random.nextDouble() * 8;
      _glow(
        canvas,
        Offset(3 + random.nextDouble() * 4, y),
        5 + random.nextDouble() * 7,
        i % 3 == 0 ? _rose : _violet,
        .12 + random.nextDouble() * .25,
      );
      _star(
        canvas,
        Offset(2 + random.nextDouble() * 8, y),
        .3 + random.nextDouble() * .65,
        _ice.withValues(alpha: .3 + random.nextDouble() * .6),
        flare: i % 13 == 0,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CosmicRimPainter oldDelegate) => oldDelegate.left != left;
}
