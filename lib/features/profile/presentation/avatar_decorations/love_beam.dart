part of 'avatar_decorations.dart';

/// Two hands glide in from the left and right at mid-height and meet in a
/// hand-heart; the heart lights up and sends a beam of layered hearts out
/// toward the viewer, each growing from small and deep red to big and pink,
/// in front of the hands. One run per 4s cycle, starting right after the
/// reduced-motion frame (.18) so that frame stays calm.
class _LoveBeamPainter extends _DecorationPainter {
  const _LoveBeamPainter(super.animation, super.avatarSize);

  static const _skin = Color(0xFFF3C4A6);
  static const _skinShade = Color(0xFFE4AA8C);
  static const _skinEdge = Color(0xFFB77C60);
  static const _skinLight = Color(0xFFFBDCC8);

  // Heart outline, left half: a cubic from the top dip to the bottom point
  // (heart units, roughly ±.7 wide, -.51..+.8 tall).
  static const _p0 = Offset(0, -.3);
  static const _p1 = Offset(-.5, -.9);
  static const _p2 = Offset(-1.3, -.2);
  static const _p3 = Offset(0, .8);

  /// Heart units per avatar radius.
  static const _unit = .36;

  static Path _heart(double s) => Path()
    ..moveTo(_p0.dx * s, _p0.dy * s)
    ..cubicTo(_p1.dx * s, _p1.dy * s, _p2.dx * s, _p2.dy * s, 0, _p3.dy * s)
    ..cubicTo(-_p2.dx * s, _p2.dy * s, -_p1.dx * s, _p1.dy * s, 0, _p0.dy * s)
    ..close();

  static Offset _edge(double t) {
    final u = 1 - t;
    return _p0 * (u * u * u) +
        _p1 * (3 * u * u * t) +
        _p2 * (3 * u * t * t) +
        _p3 * (t * t * t);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress;
    if (p <= .18) return;
    final r = avatarSize / 2;
    final c = size.center(Offset.zero);
    // Timeline: hands glide .18-.45, heart lights .43-.52, beam .5-.97,
    // everything fades .9-1.
    final fade = 1 - _seg(.9, 1);
    final join = Curves.easeOutCubic.transform(_seg(.18, .45));
    final lit = _seg(.43, .52);

    canvas
      ..save()
      // Heart units, with the heart's visual middle on the avatar centre.
      ..translate(c.dx, c.dy)
      ..scale(r * _unit)
      ..translate(0, -.15);

    // Glowing heart filling the hands' opening (hands overlap its edge).
    if (lit > 0) {
      final pulse = 1 + .05 * math.sin(_seg(.5, .97) * math.pi * 4);
      canvas.drawPath(
        _heart(.98 * pulse),
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(0, -.1),
            colors: [
              const Color(0xFFFFE0E8).withValues(alpha: lit * fade),
              const Color(0xFFE8385A).withValues(alpha: lit * fade),
            ],
          ).createShader(const Rect.fromLTRB(-.7, -.5, .7, .8)),
      );
    }

    // Hands glide in from the edges.
    final slide = (1 - join) * 3.2;
    final handAlpha = _seg(.18, .26) * fade;
    for (final side in const [-1.0, 1.0]) {
      canvas
        ..save()
        ..translate(side * slide, 0)
        ..scale(side, 1);
      _layer(canvas, handAlpha, () => _hand(canvas));
      canvas.restore();
    }

    // Beam toward the viewer, in front of the hands: staggered heart layers
    // growing and thinning as they come closer, biggest painted first so the
    // smaller, redder ones stack on top like cut paper.
    if (p >= .5) {
      final beam = _seg(.5, .97);
      final layers = <double>[];
      for (var k = 0; k < 7; k++) {
        final ph = beam * 1.6 - k * .14;
        if (ph > 0 && ph < 1) layers.add(ph);
      }
      layers.sort((a, b) => b.compareTo(a));
      for (final ph in layers) {
        final s = .8 + 5.2 * math.pow(ph, 1.5);
        final alpha = (1 - ph * ph * ph) * math.min(1.0, ph * 6) * .92 * fade;
        final color = Color.lerp(
          const Color(0xFFC62834),
          const Color(0xFFF7A1B3),
          ph,
        )!;
        final heart = _heart(s);
        canvas
          ..drawPath(
            heart.shift(Offset(.02 * s, .05 * s)),
            Paint()
              ..color = const Color(0xFF6E0C1C).withValues(alpha: .35 * alpha),
          )
          ..drawPath(heart, Paint()..color = color.withValues(alpha: alpha))
          ..drawPath(
            heart,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = .05
              ..color = const Color(0xFF8E1426).withValues(alpha: .5 * alpha),
          );
      }
    }
    canvas.restore();
  }

  void _layer(Canvas canvas, double alpha, void Function() draw) {
    if (alpha <= 0) return;
    if (alpha >= 1) return draw();
    canvas.saveLayer(
      null,
      Paint()..color = Color.fromRGBO(0, 0, 0, alpha.clamp(0.0, 1.0)),
    );
    draw();
    canvas.restore();
  }

  /// Left hand (x < 0) in a real hand-heart, seen from the back: the four
  /// fingers held together bend over as one block to form the top lobe, with
  /// the fingertips meeting the other hand's above the dip; the thumb runs
  /// down the lower edge to meet the other thumb below the point; the back of
  /// the hand narrows into a wrist and a forearm rising from below the side.
  /// Proportions follow a reference photo. Mirrored for the right hand.
  void _hand(Canvas canvas) {
    Paint stroke(Color color, double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;

    // Silhouette: inner edge is the heart opening, outer edge the hand.
    final hand = Path()..moveTo(_p0.dx, _p0.dy);
    for (var i = 1; i <= 32; i++) {
      final pt = _edge(i / 32);
      hand.lineTo(pt.dx, pt.dy);
    }
    hand
      // Thumb tip, just below the heart's point, then the thumb's underside
      // back to the wrist.
      ..quadraticBezierTo(-.02, .98, -.12, 1.0)
      ..cubicTo(-.5, 1.0, -1.0, .92, -1.3, .8)
      // Wrist, then up the back of the hand to the knuckles.
      ..lineTo(-1.42, .22)
      ..cubicTo(-1.42, -.45, -.95, -1.12, -.46, -1.14)
      // Over the bent fingers to the fingertips at the centre...
      ..cubicTo(-.18, -1.14, -.04, -.98, -.03, -.82)
      // ...and down the fingertip pads into the dip.
      ..quadraticBezierTo(-.1, -.55, _p0.dx, _p0.dy)
      ..close();
    final arm = Path()
      ..moveTo(-1.44, .18)
      ..quadraticBezierTo(-2.3, .5, -3.2, .95)
      ..lineTo(-3.2, 1.62)
      ..quadraticBezierTo(-2.3, 1.2, -1.28, .84)
      ..close();
    final whole = Path.combine(PathOperation.union, hand, arm);
    final bounds = whole.getBounds().inflate(.1);

    canvas
      ..saveLayer(bounds, Paint())
      ..drawPath(
        whole,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment(-.2, -1),
            end: Alignment(.2, 1),
            colors: [_skinLight, _skin, _skinShade],
            stops: [0, .45, 1],
          ).createShader(bounds),
      );

    // Shade along the curl of the fingers and under the knuckles.
    canvas
      ..save()
      ..clipPath(whole)
      ..drawPath(
        Path()
          ..moveTo(-.7, -.34)
          ..quadraticBezierTo(-.4, -.8, -.03, -.62),
        stroke(_skinShade.withValues(alpha: .7), .22),
      );

    // Finger divisions: three lines between the heart lobe and the outer
    // finger contour, converging toward the fingertips.
    Offset inner(double s) => _edge(.5 * (1 - s));
    Offset outer(double s) {
      final u = 1 - s;
      return const Offset(-1.25, -.2) * (u * u * u) +
          const Offset(-1.2, -1.08) * (3 * u * u * s) +
          const Offset(-.3, -1.3) * (3 * u * s * s) +
          const Offset(-.05, -.8) * (s * s * s);
    }

    for (var k = 1; k <= 3; k++) {
      final f = k / 4;
      final path = Path();
      for (var i = 0; i <= 20; i++) {
        final s = .3 + .66 * i / 20;
        final pt = Offset.lerp(inner(s), outer(s), f)!;
        i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
      }
      canvas.drawPath(path, stroke(_skinEdge.withValues(alpha: .45), .018));
    }
    // Fingertip creases where the tips press together.
    for (var k = 0; k <= 3; k++) {
      final tip = Offset.lerp(inner(.94), outer(.94), k / 4 + .1)!;
      canvas.drawArc(
        Rect.fromCenter(center: tip, width: .1, height: .06),
        -.3,
        math.pi * .6,
        false,
        stroke(_skinEdge.withValues(alpha: .35), .012),
      );
    }
    // Knuckle highlights along the back of the hand.
    for (var k = 0; k < 4; k++) {
      final pt = Offset.lerp(inner(.12 + k * .05), outer(.12 + k * .05), .78)!;
      canvas.drawOval(
        Rect.fromCenter(center: pt, width: .14, height: .07),
        Paint()..color = _skinLight.withValues(alpha: .7),
      );
    }
    // Crease between thumb and palm, and a wrist crease.
    canvas
      ..drawPath(
        Path()
          ..moveTo(-1.15, .5)
          ..quadraticBezierTo(-.6, .66, -.14, .94),
        stroke(_skinEdge.withValues(alpha: .4), .018),
      )
      ..drawLine(
        const Offset(-1.44, .3),
        const Offset(-1.32, .74),
        stroke(_skinEdge.withValues(alpha: .25), .015),
      )
      ..restore()
      // Warm backlight from the heart on the opening's edge.
      ..drawPath(
        _heartHalf(),
        stroke(const Color(0xFFFFE3E8).withValues(alpha: .8), .045),
      )
      ..drawPath(whole, stroke(_skinEdge, .025))
      // Fade the forearm out toward the edge.
      ..drawRect(
        bounds,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = const LinearGradient(
            colors: [Color(0x00000000), Color(0xFF000000)],
            stops: [0, .5],
          ).createShader(const Rect.fromLTRB(-3.2, 0, -1.3, 1)),
      )
      ..restore();
  }

  /// Left half of the heart opening, dip to point.
  Path _heartHalf() {
    final path = Path()..moveTo(_p0.dx, _p0.dy);
    for (var i = 1; i <= 32; i++) {
      final pt = _edge(i / 32);
      path.lineTo(pt.dx, pt.dy);
    }
    return path;
  }
}
