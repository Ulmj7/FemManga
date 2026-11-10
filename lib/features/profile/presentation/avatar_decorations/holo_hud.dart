part of 'avatar_decorations.dart';

/// Cyan holographic HUD around the avatar (outside its edge): spinning
/// segmented rings, a tick ring, a red accent arc, circuit traces and a live
/// equaliser. Each 4s cycle runs a target scan: corner brackets fly in and
/// lock, a radar sweep circles the ring, a readout counts SCAN 0-100% then
/// flashes LOCKED, and a pulse wave expands. The scan starts after the
/// reduced-motion frame (.18), which shows only the steady HUD.
class _HudPainter extends _DecorationPainter {
  const _HudPainter(super.animation, super.avatarSize);

  static const _cyan = HoloPalette.cyan;
  static const _cyanDim = HoloPalette.cyanDim;
  static const _red = HoloPalette.red;

  Paint _line(Color color, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..color = color;

  /// Stroke with a soft holographic glow underneath.
  void _glowArc(
    Canvas canvas,
    double radius,
    double start,
    double sweep,
    Color color,
    double width,
  ) {
    final rect = Rect.fromCircle(center: Offset.zero, radius: radius);
    canvas
      ..drawArc(
        rect,
        start,
        sweep,
        false,
        _line(color.withValues(alpha: .18), width * 3.2),
      )
      ..drawArc(rect, start, sweep, false, _line(color, width));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final spin = progress * math.pi * 2;
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..scale(avatarSize / 2);

    _traces(canvas);
    _rings(canvas, spin);
    _equalizer(canvas);
    _scan(canvas);
    canvas.restore();
    // Text in real pixels so it lays out crisply at any avatar size.
    _readout(canvas, size.center(Offset.zero), avatarSize / 2);
  }

  void _rings(Canvas canvas, double spin) {
    // Thin inner ring hugging the avatar.
    _glowArc(canvas, 1.05, 0, math.pi * 2, _cyan.withValues(alpha: .7), .014);

    // Segmented ring, one turn clockwise per cycle.
    for (var k = 0; k < 3; k++) {
      _glowArc(canvas, 1.13, spin + k * math.pi * 2 / 3, 1.5, _cyan, .045);
    }
    // Red accent arc riding just outside it.
    _glowArc(canvas, 1.2, spin * 1 + 2.2, .7, _red, .035);

    // Tick ring: every sixth tick long.
    for (var i = 0; i < 72; i++) {
      final a = i * math.pi * 2 / 72;
      final d = Offset(math.cos(a), math.sin(a));
      final long = i % 6 == 0;
      canvas.drawLine(
        d * 1.25,
        d * (long ? 1.33 : 1.29),
        _line(_cyan.withValues(alpha: long ? .9 : .45), long ? .018 : .01),
      );
    }

    // Outer arcs, one turn counter-clockwise per cycle.
    for (var k = 0; k < 2; k++) {
      _glowArc(canvas, 1.39, -spin + k * math.pi, 1.7, _cyanDim, .02);
    }
    // Small dots riding the outer track.
    for (var k = 0; k < 2; k++) {
      final a = -spin + k * math.pi + 1.85;
      canvas.drawCircle(
        Offset(math.cos(a), math.sin(a)) * 1.39,
        .035,
        Paint()..color = _cyan,
      );
    }
  }

  /// Circuit traces running out to node dots, like a HUD's leader lines.
  void _traces(Canvas canvas) {
    final paint = _line(_cyanDim, .014);
    const traces = [
      [Offset(.95, -.95), Offset(1.25, -1.2), Offset(1.55, -1.2)],
      [Offset(-.98, .95), Offset(-1.25, 1.18), Offset(-1.52, 1.18)],
      [Offset(1.3, .35), Offset(1.52, .35)],
    ];
    for (final pts in traces) {
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (final pt in pts.skip(1)) {
        path.lineTo(pt.dx, pt.dy);
      }
      canvas
        ..drawPath(path, paint)
        ..drawCircle(pts.last, .04, Paint()..color = _cyan)
        ..drawCircle(pts.last, .07, _line(_cyan.withValues(alpha: .4), .01));
    }
  }

  /// Tiny equaliser beside the upper-right trace.
  void _equalizer(Canvas canvas) {
    for (var k = 0; k < 5; k++) {
      final h =
          .06 +
          .12 * (.5 + .5 * math.sin(progress * math.pi * 2 * (3 + k) + k));
      canvas.drawLine(
        Offset(1.28 + k * .06, -1.28),
        Offset(1.28 + k * .06, -1.28 - h),
        _line(_cyan.withValues(alpha: .8), .03),
      );
    }
  }

  void _scan(Canvas canvas) {
    final p = progress;
    if (p <= .2 || p >= .96) return;

    // Radar sweep around the ring band (.25-.75), a trailing glow.
    if (p > .25 && p < .75) {
      final head = -math.pi / 2 + _seg(.25, .75) * math.pi * 2;
      final band = Path.combine(
        PathOperation.difference,
        Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: 1.36)),
        Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: 1.0)),
      );
      canvas
        ..save()
        ..clipPath(band)
        ..rotate(head)
        ..drawCircle(
          Offset.zero,
          1.36,
          Paint()
            // Full turn: transparent except a 1.2 rad trail ending at the
            // head (angle 0 after the rotate).
            ..shader = SweepGradient(
              colors: [
                _cyan.withValues(alpha: 0),
                _cyan.withValues(alpha: 0),
                _cyan.withValues(alpha: .45),
              ],
              stops: const [0, 1 - 1.2 / (math.pi * 2), 1],
            ).createShader(Rect.fromCircle(center: Offset.zero, radius: 1.36)),
        )
        ..drawLine(Offset.zero, const Offset(1.36, 0), _line(_cyan, .02))
        ..restore();
    }

    // Corner brackets fly in (.2-.32) and lock, blinking on lock.
    final lockIn = Curves.easeOutCubic.transform(_seg(.2, .32));
    final blink = p > .32 && p < .44 && (p * 40).floor().isEven ? .3 : 1.0;
    final bracketAlpha = _seg(.2, .24) * (1 - _seg(.88, .96)) * blink;
    final dist = 1.75 - .45 * lockIn;
    final bracket = _line(_cyan.withValues(alpha: bracketAlpha), .045)
      ..strokeCap = StrokeCap.square;
    for (final (sx, sy) in const [
      (-1.0, -1.0),
      (1.0, -1.0),
      (1.0, 1.0),
      (-1.0, 1.0),
    ]) {
      final c = Offset(sx, sy) * (dist * .72);
      canvas.drawPath(
        Path()
          ..moveTo(c.dx, c.dy - sy * .22)
          ..lineTo(c.dx, c.dy)
          ..lineTo(c.dx - sx * .22, c.dy),
        bracket,
      );
    }

    // Pulse wave expands outward (.45-.7).
    if (p > .45 && p < .7) {
      final t = _seg(.45, .7);
      canvas.drawCircle(
        Offset.zero,
        1.0 + .55 * t,
        _line(_cyan.withValues(alpha: .7 * (1 - t)), .03 * (1 - t) + .005),
      );
    }
  }

  /// Readout under the avatar: SCAN n% counting up, then LOCKED blinking.
  void _readout(Canvas canvas, Offset center, double r) {
    final p = progress;
    if (p <= .2 || p >= .96) return;
    final scanning = p < .72;
    if (!scanning && (p * 12).floor().isOdd) return;
    final text = scanning
        ? 'SCAN ${(_seg(.22, .72) * 100).round().toString().padLeft(3, '0')}%'
        : 'LOCKED';
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: scanning ? _cyan : _red,
          fontSize: r * .2,
          fontWeight: FontWeight.w700,
          letterSpacing: r * .03,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter
      ..paint(
        canvas,
        center + Offset(-painter.width / 2, r * 1.46 - painter.height / 2),
      )
      ..dispose();
  }
}
