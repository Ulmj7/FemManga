part of 'avatar_decorations.dart';

class _Planet {
  const _Planet(this.orbit, this.radius, this.revs, this.phase, this.surface);

  /// Orbit half-width as a fraction of avatar size.
  final double orbit;

  /// Radius in px at a 108px avatar.
  final double radius;

  /// Whole orbits per 4s cycle, so the loop stays seamless.
  final int revs;
  final double phase;
  final SolarPlanet surface;
}

class _SolarSystemPainter extends _DecorationPainter {
  const _SolarSystemPainter(
    super.animation,
    super.avatarSize, {
    required this.front,
  });

  static const _tilt = .36;
  static const _planets = [
    _Planet(.56, 2.8, 3, 0, SolarPlanet.mercury),
    _Planet(.60, 4.2, 2, 2.2, SolarPlanet.venus),
    _Planet(.64, 4.4, 2, 4.9, SolarPlanet.earth),
    _Planet(.68, 3.4, 1, 1.3, SolarPlanet.mars),
    _Planet(.71, 7.5, 1, 3.6, SolarPlanet.jupiter),
    _Planet(.74, 5.6, 1, 5.7, SolarPlanet(Color(0xFFE3CD91), ringed: true)),
  ];

  final bool front;

  @override
  void paint(Canvas canvas, Size size) {
    final sun = size.center(Offset.zero);
    if (!front) _corona(canvas, sun);
    // Planets burst out of the sun, orbit for 3s, sink back, then rest until
    // the next 4s cycle.
    final t = (progress / .75).clamp(0.0, 1.0);
    final show = Curves.easeInOut.transform(
      math.min(t / .2, (1 - t) / .2).clamp(0.0, 1.0),
    );
    if (show == 0) return;
    final orbitPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8
      ..color = const Color(0xFFFFE7B0).withValues(alpha: .18 * show);
    final bodies = <(double, _Planet, Offset)>[];
    for (final p in _planets) {
      final rx = avatarSize * (.5 + (p.orbit - .5) * show);
      canvas.drawArc(
        Rect.fromCenter(center: sun, width: rx * 2, height: rx * 2 * _tilt),
        front ? 0 : math.pi,
        math.pi,
        false,
        orbitPaint,
      );
      final angle = t * math.pi * 2 * p.revs + p.phase;
      final depth = math.sin(angle);
      if ((depth >= 0) != front) continue;
      bodies.add((
        depth,
        p,
        sun + Offset(math.cos(angle) * rx, depth * rx * _tilt),
      ));
    }
    bodies.sort((a, b) => a.$1.compareTo(b.$1));
    final scale = avatarSize / 108;
    for (final (depth, p, pos) in bodies) {
      _planet(canvas, p, pos, p.radius * scale * (1 + depth * .15) * show, sun);
    }
  }

  void _corona(Canvas canvas, Offset sun) {
    final r = avatarSize / 2;
    // Integer multiples of the cycle keep the flicker seamless.
    final glow = r + 15 + math.sin(progress * math.pi * 4) * 2;
    canvas.drawCircle(
      sun,
      glow,
      Paint()
        ..shader = RadialGradient(
          colors: const [
            Color(0xFFFFF4C2),
            Color(0xFFFFB627),
            Color(0x99FF6A00),
            Color(0x00FF3D00),
          ],
          stops: [r / glow - .05, r / glow + .02, r / glow + .1, 1],
        ).createShader(Rect.fromCircle(center: sun, radius: glow)),
    );
    const count = 24;
    const step = math.pi * 2 / count;
    final flame = Paint()
      ..color = const Color(0xD9FFA41F)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.8);
    Offset at(double angle, double dist) =>
        sun + Offset(math.cos(angle), math.sin(angle)) * dist;
    for (var k = 0; k < count; k++) {
      final a = k * step + progress * step;
      final len =
          4 + 6 * (.5 + .5 * math.sin(k * 1.7 + progress * math.pi * 6));
      final left = at(a - step * .4, r);
      final tip = at(a, r + len);
      final right = at(a + step * .4, r);
      canvas.drawPath(
        Path()
          ..moveTo(left.dx, left.dy)
          ..lineTo(tip.dx, tip.dy)
          ..lineTo(right.dx, right.dy)
          ..close(),
        flame,
      );
    }
  }

  void _planet(Canvas canvas, _Planet p, Offset pos, double r, Offset sun) =>
      paintSolarPlanet(canvas, p.surface, pos, r, sun);
}
