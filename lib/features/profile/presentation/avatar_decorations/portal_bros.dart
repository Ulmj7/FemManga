part of 'avatar_decorations.dart';

/// Green swirl portal. At rest only its ragged rim shows around the avatar;
/// once per 4s it closes in from the edge until the avatar is swallowed, then
/// opens back up.
class _PortalPainter extends _DecorationPainter {
  const _PortalPainter(super.animation, super.avatarSize);

  // Base discs, outer first: (radius fraction, colour, wobble, turns/cycle).
  static const _discs = [
    (1.0, Color(0xFFA6E65E), .05, 1),
    (.87, Color(0xFF3CC52E), .07, 1),
    (.7, Color(0xFF1E9E22), .09, 2),
  ];

  // Whirlpool tongues, painted in order: (outer r, inner r, sweep, width,
  // count, colour, turns/cycle, phase). Radii and width are fractions of the
  // portal radius; whole turns keep the 4s loop seamless.
  static const _flames = [
    (.92, .6, 1.2, .13, 9, Color(0xFF8EDC52), 1, 0.0),
    (.82, .4, 1.6, .22, 7, Color(0xFF0A6E12), 2, .4),
    (.72, .34, 1.4, .09, 7, Color(0xFF55CF3E), 2, .85),
    (.52, .18, 1.9, .19, 5, Color(0xFF075A0D), 3, .2),
  ];
  static const _coreFlames = (.3, .03, 2.4, .13, 3, Color(0xFF0A6E12), 4, 1.0);

  /// 0 = only the rim shows, 1 = avatar fully covered. Rests at the start so
  /// the reduced-motion frame (.18) shows the avatar.
  double get _cover {
    final p = progress;
    if (p < .3 || p >= .85) return 0;
    if (p < .6) return Curves.easeInCubic.transform((p - .3) / .3);
    if (p < .72) return 1;
    return 1 - Curves.easeOutCubic.transform((p - .72) / .13);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = avatarSize / 2;
    final rp = r * 1.16;
    final spin = progress * math.pi * 2;
    final hole = r * (1 - _cover);

    canvas.save();
    // Everything outside a ragged hole that shrinks from the avatar edge in.
    final visible = Path()
      ..addOval(Rect.fromCircle(center: c, radius: rp * 1.3));
    canvas.clipPath(
      hole < 1
          ? visible
          : Path.combine(
              PathOperation.difference,
              visible,
              _blob(c, hole, .06, -spin, 7),
            ),
    );

    for (var k = 0; k < _discs.length; k++) {
      final (f, color, wobble, turns) = _discs[k];
      canvas.drawPath(
        _blob(c, rp * f, wobble, spin * turns + k * .7, k.toDouble()),
        Paint()..color = color,
      );
    }
    for (final band in _flames) {
      _drawFlames(canvas, c, rp, spin, band);
    }
    canvas.drawPath(
      _blob(c, rp * .32, .16, spin * 3, 4),
      Paint()..color = const Color(0xFF9BE366),
    );
    _drawFlames(canvas, c, rp, spin, _coreFlames);
    canvas.drawPath(
      _blob(c, rp * .07, .2, spin * 4, 9),
      Paint()..color = const Color(0xFFC4F58A),
    );

    // White shards scattered through the rim.
    final speck = Paint()..color = const Color(0xF2FFFFFF);
    for (var i = 0; i < 40; i++) {
      final a = i * 2.39996 + spin;
      final rr = rp * (.76 + .21 * (.5 + .5 * math.sin(i * 12.9898)));
      final at = c + Offset(math.cos(a), math.sin(a)) * rr;
      final d = avatarSize * (.008 + .012 * (.5 + .5 * math.sin(i * 4.1)));
      final tilt = i * 1.7;
      Offset v(double x, double y) =>
          at +
          Offset(
                x * math.cos(tilt) - y * math.sin(tilt),
                x * math.sin(tilt) + y * math.cos(tilt),
              ) *
              d;
      final p0 = v(-1.3, -.2),
          p1 = v(.1, -.8),
          p2 = v(1.2, .3),
          p3 = v(-.2, .7);
      canvas.drawPath(
        Path()
          ..moveTo(p0.dx, p0.dy)
          ..lineTo(p1.dx, p1.dy)
          ..lineTo(p2.dx, p2.dy)
          ..lineTo(p3.dx, p3.dy)
          ..close(),
        speck,
      );
    }

    // Dark lip on the closing edge so the hole reads as a portal mouth.
    if (hole >= 1 && _cover > 0) {
      canvas.drawPath(
        _blob(c, hole, .06, -spin, 7),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = const Color(0xFF0B5E14),
      );
    }
    canvas.restore();
  }

  void _drawFlames(
    Canvas canvas,
    Offset c,
    double rp,
    double spin,
    (double, double, double, double, int, Color, int, double) band,
  ) {
    final (r0, r1, sweep, width, count, color, turns, phase) = band;
    final paint = Paint()..color = color;
    for (var j = 0; j < count; j++) {
      // Per-tongue jitter so the ring doesn't look stamped.
      final jit = math.sin(j * 5.3 + phase * 7);
      canvas.drawPath(
        _flame(
          c,
          rp * (r0 + .04 * jit),
          rp * (r1 - .03 * jit),
          phase + j * math.pi * 2 / count + spin * turns + .3 * jit,
          sweep * (1 + .2 * jit),
          rp * width * (1 + .25 * jit),
          j + phase * 10,
        ),
        paint,
      );
    }
  }

  /// Tapered, ragged tongue curling inward along a spiral from [r0] to [r1].
  Path _flame(
    Offset c,
    double r0,
    double r1,
    double a0,
    double sweep,
    double width,
    double seed,
  ) {
    const n = 40;
    final outer = <Offset>[];
    final inner = <Offset>[];
    for (var i = 0; i <= n; i++) {
      final u = i / n;
      final rr = r0 + (r1 - r0) * u;
      final a = a0 + sweep * u;
      final half =
          width /
          2 *
          math.pow(math.sin(u * math.pi), .7) *
          (1 + .4 * math.sin(u * 23 + seed));
      final dir = Offset(math.cos(a), math.sin(a));
      outer.add(c + dir * (rr + half));
      inner.add(c + dir * (rr - half));
    }
    final path = Path()..moveTo(outer.first.dx, outer.first.dy);
    for (final pt in [...outer.skip(1), ...inner.reversed]) {
      path.lineTo(pt.dx, pt.dy);
    }
    return path..close();
  }

  /// Ragged circle: radius wobbles with two sine harmonics, rotated by [rot].
  Path _blob(Offset c, double radius, double wobble, double rot, double seed) {
    final path = Path();
    const n = 128;
    for (var i = 0; i <= n; i++) {
      final a = i / n * math.pi * 2;
      final rr =
          radius *
          (1 +
              wobble *
                  (math.sin(a * 5 + seed) * .5 +
                      math.sin(a * 11 + seed * 2.3) * .3 +
                      math.sin(a * 29 + seed * 5.1) * .35));
      final pt = c + Offset(math.cos(a + rot), math.sin(a + rot)) * rr;
      i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
    }
    return path..close();
  }
}
