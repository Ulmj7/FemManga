part of 'effect_animations.dart';

/// A full-height robot assembles in the frame's projection, then emits energy.
/// One effect clock repaints geometry; no assets or additional controllers.
class _HologramSyncPainter extends CustomPainter {
  const _HologramSyncPainter(this.timeline) : super(repaint: timeline);

  static const cycle = Duration(seconds: 8);
  final Animation<double> timeline;

  static Future<EffectRun?> start(
    BuildContext context,
    Animation<double> timeline,
  ) async => EffectRun(_HologramSyncPainter(timeline));

  static double _slice(double time, double from, double to) =>
      ((time - from) / (to - from)).clamp(0.0, 1.0);

  Paint _line(Color color, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeJoin = StrokeJoin.bevel
    ..color = color;

  void _light(Canvas canvas, Path path, double alpha, double width) {
    if (alpha <= 0) return;
    canvas
      ..drawPath(
        path,
        _line(HoloPalette.cyan.withValues(alpha: alpha * .12), width * 5),
      )
      ..drawPath(path, _line(HoloPalette.cyan.withValues(alpha: alpha), width));
  }

  Path _path(List<Offset> points) {
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final seconds = timeline.value * cycle.inSeconds;
    if (seconds <= .25 || seconds >= 7.1) return;
    final scale = (size.width / 480).clamp(.55, 1.35);
    // Matches the frame emitter's capped width, including tablet centering.
    final emitter = Offset(
      size.width / 2,
      math.min(size.width, 480) * 145 / 480,
    );
    final finish = 1 - _slice(seconds, 6, 7.1);
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    _scan(canvas, size, emitter, seconds, scale, finish);
    _robot(canvas, size, emitter, seconds, finish);
    _fragments(canvas, size, emitter, seconds, scale, finish);
    _lock(canvas, size, emitter, seconds, scale, finish);
    canvas.restore();
  }

  void _scan(
    Canvas canvas,
    Size size,
    Offset emitter,
    double seconds,
    double scale,
    double finish,
  ) {
    final appear = _slice(seconds, .25, .8);
    final travel = Curves.easeInOutCubic.transform(_slice(seconds, .9, 3.6));
    final bottom = math.max(emitter.dy + 16, size.height * .91);
    final y = emitter.dy + (bottom - emitter.dy) * travel;
    final alpha = appear * (1 - _slice(seconds, 3.6, 4.15)) * finish;
    if (alpha <= 0) return;
    final half = math.max(1.0, math.min(size.width * .5 - 12, 440.0));
    final left = Offset(emitter.dx - half, y);
    final right = Offset(emitter.dx + half, y);
    final cone = _path([
      emitter + Offset(-12 * scale, 0),
      left,
      right,
      emitter + Offset(12 * scale, 0),
    ])..close();
    final coneRect = Rect.fromLTRB(
      left.dx,
      emitter.dy,
      right.dx,
      math.max(y, emitter.dy + 1),
    );
    canvas.drawPath(
      cone,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            HoloPalette.cyan.withValues(alpha: 0),
            HoloPalette.cyan.withValues(alpha: alpha * .075),
          ],
        ).createShader(coneRect),
    );
    _light(
      canvas,
      _path([emitter + Offset(-12 * scale, 0), left]),
      alpha * .6,
      1.6 * scale,
    );
    _light(
      canvas,
      _path([emitter + Offset(12 * scale, 0), right]),
      alpha * .6,
      1.6 * scale,
    );
    final band = Rect.fromLTRB(
      left.dx,
      y - 72 * scale,
      right.dx,
      y + 9 * scale,
    );
    canvas.drawRect(
      band,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            HoloPalette.cyan.withValues(alpha: 0),
            HoloPalette.cyan.withValues(alpha: alpha * .26),
            HoloPalette.cyan.withValues(alpha: 0),
          ],
          stops: const [0, .75, 1],
        ).createShader(band),
    );
    _light(canvas, _path([left, right]), alpha * .9, 3.5 * scale);
    canvas.drawLine(
      left,
      right,
      _line(Colors.white.withValues(alpha: alpha * .7), .65 * scale),
    );
    // Lattice only inside the optical band, never across the whole page.
    for (var x = left.dx + 13; x < right.dx; x += 24 * scale) {
      canvas.drawLine(
        Offset(x, y - 20 * scale),
        Offset(x, y + 6 * scale),
        _line(HoloPalette.cyan.withValues(alpha: alpha * .24), .75 * scale),
      );
    }
    for (final point in [left, right]) {
      canvas
        ..drawCircle(
          point,
          8 * scale,
          Paint()..color = HoloPalette.cyan.withValues(alpha: alpha * .1),
        )
        ..drawCircle(
          point,
          2.8 * scale,
          Paint()..color = HoloPalette.cyan.withValues(alpha: alpha),
        );
    }
    canvas.drawLine(
      right + Offset(-13 * scale, 7 * scale),
      right + Offset(-4 * scale, 7 * scale),
      _line(HoloPalette.red.withValues(alpha: alpha), 2 * scale),
    );
  }

  void _fragments(
    Canvas canvas,
    Size size,
    Offset emitter,
    double seconds,
    double scale,
    double finish,
  ) {
    for (var i = 0; i < 16; i++) {
      final t = (seconds - .75 - i * .17) / 2.65;
      if (t <= 0 || t >= 1) continue;
      final travel = Curves.easeInOutCubic.transform(t);
      final alpha = math.sin(t * math.pi) * finish * .75;
      final start = Offset(
        size.width * (i.isEven ? .08 + (i % 4) * .085 : .92 - (i % 5) * .065),
        emitter.dy + (size.height - emitter.dy) * (.38 + (i % 5) * .12),
      );
      final end = emitter + Offset(math.sin(i * 2.4) * 28 * scale, 0);
      final position =
          Offset.lerp(start, end, travel)! +
          Offset(math.sin(t * math.pi) * (i.isEven ? 20 : -20) * scale, 0);
      final radius = (22 + (i % 4) * 6.0) * scale * (1 - travel * .6);
      canvas
        ..save()
        ..translate(position.dx, position.dy)
        ..rotate((i * .4 + t * .9) * (i.isEven ? 1 : -1));
      final diamond = _path([
        Offset(0, -radius),
        Offset(radius * .7, 0),
        Offset(0, radius),
        Offset(-radius * .7, 0),
      ])..close();
      canvas.drawPath(
        diamond,
        Paint()..color = HoloPalette.cyan.withValues(alpha: alpha * .09),
      );
      _light(canvas, diamond, alpha, 1.1 * scale);
      canvas
        ..drawLine(
          Offset(0, -radius),
          Offset(0, radius),
          _line(HoloPalette.cyan.withValues(alpha: alpha * .55), .7 * scale),
        )
        ..drawLine(
          Offset(-radius * .7, 0),
          Offset(radius * .7, 0),
          _line(HoloPalette.cyan.withValues(alpha: alpha * .55), .7 * scale),
        )
        ..drawCircle(
          Offset.zero,
          1.7 * scale,
          Paint()
            ..color = (i % 5 == 0 ? HoloPalette.red : Colors.white).withValues(
              alpha: alpha,
            ),
        );
      canvas.restore();
    }
  }

  void _lock(
    Canvas canvas,
    Size size,
    Offset emitter,
    double seconds,
    double scale,
    double finish,
  ) {
    final enter = Curves.easeOutCubic.transform(_slice(seconds, 3.2, 3.9));
    final alpha = _slice(seconds, 3.2, 3.6) * finish;
    if (alpha <= 0) return;
    final inset = 18 * scale;
    final rect = Rect.fromLTRB(
      inset,
      emitter.dy + 30 * scale,
      size.width - inset,
      math.max(emitter.dy + 64 * scale, size.height * .91),
    );
    final drift = (1 - enter) * 22 * scale;
    final length = 66 * scale;
    for (final (corner, sx, sy) in [
      (rect.topLeft, -1.0, -1.0),
      (rect.topRight, 1.0, -1.0),
      (rect.bottomLeft, -1.0, 1.0),
      (rect.bottomRight, 1.0, 1.0),
    ]) {
      final c = corner + Offset(sx * drift, sy * drift);
      _light(
        canvas,
        _path([c + Offset(0, -sy * length), c, c + Offset(-sx * length, 0)]),
        alpha * .9,
        2 * scale,
      );
      canvas.drawCircle(
        c,
        2.5 * scale,
        Paint()..color = HoloPalette.cyan.withValues(alpha: alpha),
      );
    }
    // Two soft, local lock pulses run along the cage rather than flashing the page.
    for (final delay in [3.9, 4.85]) {
      final t = (seconds - delay) / 1.1;
      if (t <= 0 || t >= 1) continue;
      final pulse = rect.inflate(t * 14 * scale);
      final opacity = math.sin(t * math.pi) * (1 - t) * .3 * finish;
      for (final (c, sx, sy) in [
        (pulse.topLeft, -1.0, -1.0),
        (pulse.topRight, 1.0, -1.0),
        (pulse.bottomLeft, -1.0, 1.0),
        (pulse.bottomRight, 1.0, 1.0),
      ]) {
        _light(
          canvas,
          _path([
            c + Offset(0, -sy * length * .7),
            c,
            c + Offset(-sx * length * .7, 0),
          ]),
          opacity,
          1 * scale,
        );
      }
    }
    final redAlpha = alpha * _slice(seconds, 3.9, 4.2);
    canvas.drawLine(
      Offset(rect.right - length, rect.bottom + 5 * scale),
      Offset(rect.right - length + 10 * scale, rect.bottom + 5 * scale),
      _line(HoloPalette.red.withValues(alpha: redAlpha), 2 * scale),
    );
  }

  void _robot(
    Canvas canvas,
    Size size,
    Offset emitter,
    double seconds,
    double finish,
  ) {
    final appear = _slice(seconds, .5, 1.2) * finish;
    if (appear <= 0) return;
    // A 300 x 560 authored silhouette fills the available projection height.
    final top = emitter.dy + math.min(24.0, size.height * .035);
    final available = math.max(1.0, size.height * .96 - top);
    final unit = math.min(
      math.min(size.width * .76 / 300, available / 560),
      1.25,
    );
    final center = Offset(size.width * .64, top + 560 * unit);
    final assemble = Curves.easeOutCubic.transform(_slice(seconds, .5, 2.3));
    final bob = math.sin((seconds - 2.3) * 1.6) * 4 * unit;
    // Wide floor rings make the projection read as a volume, not a small icon.
    for (var i = 0; i < 3; i++) {
      final ring = Rect.fromCenter(
        center: center + Offset(0, i * 5 * unit),
        width: math.min(size.width * .68, 620) - i * 28 * unit,
        height: (28 + i * 10) * unit,
      );
      canvas.drawOval(
        ring,
        _line(
          HoloPalette.cyan.withValues(alpha: appear * (.6 - i * .15)),
          1.7 * unit,
        ),
      );
    }
    canvas.save();
    canvas.translate(center.dx, top + bob);
    canvas.scale(unit);
    // Bottom-up materialization, with a bright plane passing through the body.
    canvas.clipRect(Rect.fromLTRB(-350, 560 * (1 - assemble), 350, 580));
    final a = appear * .92;
    _robotBody(canvas, seconds, a);
    canvas.restore();
    if (assemble > 0 && assemble < 1) {
      final y = top + bob + (1 - assemble) * 560 * unit;
      _light(
        canvas,
        _path([
          Offset(center.dx - 146 * unit, y),
          Offset(center.dx + 146 * unit, y),
        ]),
        appear,
        3 * unit,
      );
    }
    // Energy projected by the raised palm spreads across the profile.
    final lift = Curves.easeInOutCubic.transform(_slice(seconds, 2.5, 3.7));
    final angle = 2.3 * lift;
    final palmLocal = Offset(
      104 - math.sin(angle) * 231,
      161 + math.cos(angle) * 231,
    );
    final palm = Offset(
      center.dx + palmLocal.dx * unit,
      top + bob + palmLocal.dy * unit,
    );
    for (final delay in [3.6, 4.5, 5.4]) {
      final t = (seconds - delay) / 1.25;
      if (t <= 0 || t >= 1) continue;
      final radius =
          Curves.easeOutCubic.transform(t) * math.min(size.width * .78, 520);
      final alpha = math.sin(t * math.pi) * (1 - t) * appear;
      final pulse = Rect.fromCenter(
        center: Offset.lerp(
          palm,
          Offset(size.width * .5, size.height * .55),
          t,
        )!,
        width: radius * 2,
        height: radius * 1.15,
      );
      canvas.drawOval(
        pulse,
        _line(HoloPalette.cyan.withValues(alpha: alpha * .12), 10 * unit),
      );
      canvas.drawOval(
        pulse,
        _line(HoloPalette.cyan.withValues(alpha: alpha * .85), 2.5 * unit),
      );
      canvas.drawArc(
        pulse.deflate(9 * unit),
        -.4,
        1.4,
        false,
        _line(Colors.white.withValues(alpha: alpha * .8), 1.2 * unit),
      );
    }
  }

  void _robotBody(Canvas canvas, double seconds, double alpha) {
    void panel(List<Offset> vertices, {double fill = .18}) {
      final shape = _path(vertices)..close();
      canvas.drawPath(
        shape,
        Paint()..color = HoloPalette.cyan.withValues(alpha: alpha * fill),
      );
      _light(canvas, shape, alpha, 1.8);
    }

    void trace(
      List<Offset> vertices, {
      double strength = .55,
      double width = 1,
    }) => _light(canvas, _path(vertices), alpha * strength, width);
    void joint(Offset point, double radius) {
      canvas.drawCircle(
        point,
        radius,
        Paint()..color = HoloPalette.cyan.withValues(alpha: alpha * .12),
      );
      canvas.drawCircle(
        point,
        radius,
        _line(HoloPalette.cyan.withValues(alpha: alpha * .8), 1.8),
      );
      canvas.drawCircle(
        point,
        radius * .45,
        _line(HoloPalette.cyan.withValues(alpha: alpha * .5), 1),
      );
    }

    // Segmented legs, mechanical knees and broad boots.
    for (final side in [-1.0, 1.0]) {
      canvas.save();
      canvas.scale(side, 1);
      panel(const [
        Offset(12, 330),
        Offset(64, 325),
        Offset(78, 354),
        Offset(70, 413),
        Offset(30, 414),
        Offset(17, 371),
      ]);
      trace(const [
        Offset(29, 343),
        Offset(51, 344),
        Offset(57, 398),
        Offset(38, 401),
      ]);
      joint(const Offset(49, 428), 17);
      panel(const [
        Offset(28, 448),
        Offset(72, 446),
        Offset(80, 502),
        Offset(68, 529),
        Offset(24, 529),
        Offset(20, 497),
      ]);
      trace(const [Offset(33, 459), Offset(34, 500), Offset(60, 508)]);
      panel(const [
        Offset(23, 528),
        Offset(68, 528),
        Offset(91, 547),
        Offset(88, 560),
        Offset(14, 560),
        Offset(12, 548),
      ], fill: .26);
      trace(const [Offset(20, 550), Offset(78, 550)], strength: .85, width: 2);
      canvas.restore();
    }
    // Waist suspension and pelvis armor.
    panel(const [
      Offset(-58, 299),
      Offset(58, 299),
      Offset(67, 326),
      Offset(32, 353),
      Offset(0, 344),
      Offset(-32, 353),
      Offset(-67, 326),
    ]);
    for (var i = 0; i < 3; i++) {
      trace(
        [Offset(-35, 267 + i * 9.0), Offset(35, 267 + i * 9.0)],
        strength: .8,
        width: 2,
      );
    }
    // Chest plates step inward around a luminous circular reactor.
    panel(const [
      Offset(-77, 135),
      Offset(-35, 119),
      Offset(35, 119),
      Offset(77, 135),
      Offset(70, 225),
      Offset(43, 263),
      Offset(-43, 263),
      Offset(-70, 225),
    ], fill: .21);
    for (final side in [-1.0, 1.0]) {
      canvas.save();
      canvas.scale(side, 1);
      panel(const [
        Offset(10, 133),
        Offset(36, 132),
        Offset(67, 147),
        Offset(60, 176),
        Offset(30, 181),
        Offset(13, 165),
      ], fill: .27);
      trace(const [
        Offset(20, 228),
        Offset(47, 219),
        Offset(57, 197),
      ], width: 1.4);
      for (var i = 0; i < 3; i++) {
        trace([Offset(23, 241 + i * 5.0), Offset(42 - i * 4.0, 235 + i * 5.0)]);
      }
      canvas.restore();
    }
    final reactor = const Offset(0, 197);
    final breath = .8 + math.sin(seconds * 2) * .2;
    canvas.drawCircle(
      reactor,
      47,
      Paint()
        ..shader = RadialGradient(
          colors: [
            HoloPalette.cyan.withValues(alpha: alpha * .45 * breath),
            HoloPalette.cyan.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: reactor, radius: 47)),
    );
    joint(reactor, 29);
    canvas.drawCircle(
      reactor,
      13,
      Paint()..color = HoloPalette.cyan.withValues(alpha: alpha * .7 * breath),
    );
    canvas.drawCircle(
      reactor,
      6,
      Paint()..color = Colors.white.withValues(alpha: alpha * .85),
    );
    canvas.drawArc(
      Rect.fromCircle(center: reactor, radius: 36),
      seconds * .9,
      math.pi * 1.3,
      false,
      _line(HoloPalette.cyan.withValues(alpha: alpha), 2),
    );
    // Neck collar and an angular helmet with a continuous bright eye visor.
    panel(const [
      Offset(-19, 105),
      Offset(19, 105),
      Offset(24, 125),
      Offset(-24, 125),
    ]);
    canvas.save();
    canvas.translate(math.sin(seconds * .85) * 4, 0);
    panel(const [
      Offset(-40, 19),
      Offset(-21, 2),
      Offset(24, 2),
      Offset(43, 24),
      Offset(42, 78),
      Offset(22, 105),
      Offset(-22, 105),
      Offset(-42, 78),
    ], fill: .26);
    panel(const [
      Offset(-39, 39),
      Offset(39, 39),
      Offset(33, 64),
      Offset(-33, 64),
    ], fill: .35);
    trace(
      const [Offset(-29, 51), Offset(-8, 55), Offset(8, 55), Offset(29, 51)],
      strength: 1,
      width: 4,
    );
    canvas.drawLine(
      const Offset(-25, 51),
      const Offset(25, 51),
      _line(Colors.white.withValues(alpha: alpha * .85), 1),
    );
    trace(const [Offset(-21, 78), Offset(0, 88), Offset(21, 78)], strength: .8);
    trace(const [Offset(0, 9), Offset(0, 29)], strength: .8, width: 2);
    panel(const [
      Offset(-49, 35),
      Offset(-41, 32),
      Offset(-42, 76),
      Offset(-50, 66),
    ]);
    panel(const [
      Offset(41, 32),
      Offset(49, 35),
      Offset(50, 66),
      Offset(42, 76),
    ]);
    canvas.drawLine(
      const Offset(29, 18),
      const Offset(34, -9),
      _line(HoloPalette.cyan.withValues(alpha: alpha), 2),
    );
    canvas.drawCircle(
      const Offset(34, -9),
      3.5,
      Paint()..color = HoloPalette.red.withValues(alpha: alpha),
    );
    canvas.restore();
    // Articulated arms: the right shoulder lifts into a projection gesture.
    final lift = Curves.easeInOutCubic.transform(_slice(seconds, 2.5, 3.7));
    for (final side in [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(side * 104, 161);
      canvas.scale(side, 1);
      canvas.rotate(side > 0 ? 2.3 * lift : .12 + math.sin(seconds) * .035);
      joint(Offset.zero, 24);
      panel(const [
        Offset(-30, -18),
        Offset(-19, -36),
        Offset(17, -34),
        Offset(36, -8),
        Offset(27, 18),
        Offset(-25, 17),
      ], fill: .24);
      panel(const [
        Offset(-18, 27),
        Offset(19, 27),
        Offset(23, 80),
        Offset(12, 97),
        Offset(-18, 91),
        Offset(-24, 63),
      ]);
      trace(const [
        Offset(-7, 40),
        Offset(7, 43),
        Offset(10, 77),
      ], strength: .7);
      joint(const Offset(0, 111), 14);
      panel(const [
        Offset(-20, 127),
        Offset(21, 125),
        Offset(30, 167),
        Offset(17, 190),
        Offset(-14, 189),
        Offset(-26, 156),
      ], fill: .25);
      trace(const [Offset(13, 139), Offset(18, 168)], strength: 1, width: 2);
      joint(const Offset(0, 200), 10);
      panel(const [
        Offset(-17, 212),
        Offset(14, 210),
        Offset(23, 234),
        Offset(17, 252),
        Offset(-13, 250),
        Offset(-22, 230),
      ], fill: .3);
      for (var i = 0; i < 3; i++) {
        trace([
          Offset(-8 + i * 8.0, 226),
          Offset(-8 + i * 8.0, 243),
        ], strength: .8);
      }
      if (side > 0) {
        canvas.drawCircle(
          const Offset(0, 231),
          18 + lift * 14,
          _line(HoloPalette.cyan.withValues(alpha: alpha * lift), 2),
        );
        canvas.drawCircle(
          const Offset(0, 231),
          7,
          Paint()..color = Colors.white.withValues(alpha: alpha * lift * .8),
        );
      }
      canvas.restore();
    }
    // Horizontal scan ribs are clipped to the authored armor, not the page.
    for (var i = 0; i < 6; i++) {
      final y = 147 + i * 15.0 + math.sin(seconds * 1.5) * 4;
      trace([Offset(-55, y), Offset(55, y)], strength: .15);
    }
  }

  @override
  bool shouldRepaint(_HologramSyncPainter oldDelegate) =>
      oldDelegate.timeline != timeline;
}
