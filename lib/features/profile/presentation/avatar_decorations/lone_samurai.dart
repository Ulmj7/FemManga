part of 'avatar_decorations.dart';

/// Lone Samurai: the Funny Shogun's cartoon kabuto, worn all the time and
/// without its mask, so the avatar's face stays open, and its katana, which
/// slashes round the avatar once per 4s cycle: it fades in .42-.50, swings
/// .56-.66 in a flat arc from back-right round the front to front-left,
/// leaving a light trail, and is gone by .72 (the trail by .8). The rest of
/// the cycle, and the reduced-motion frame (.18), show the kabuto alone.
///
/// The kabuto keeps its original shapes, scaled and placed to sit on top of
/// the avatar like a hat, so the face is never covered. In avatar-radius units
/// around the avatar's centre: the brim's lower edge on the avatar's top edge
/// (y -.96), the dome topping out at y -1.52 and the horns at about -1.8, and
/// the side plates hanging from the brim's ends down to y .15 (x about ±.8 to
/// ±1.3).
class _LoneSamuraiPainter extends _DecorationPainter {
  const _LoneSamuraiPainter(
    super.animation,
    super.avatarSize, {
    required this.front,
  });

  /// The swing's far side runs behind the avatar, so the back layer paints
  /// it; the front layer paints the kabuto and the swing's near side.
  final bool front;

  static const _red = Color(0xFFB83A2E);
  static const _redLight = Color(0xFFD2503F);
  static const _redDark = Color(0xFF8E2A22);
  static const _edge = Color(0xFF3A1511);
  static const _gold = Color(0xFFF2C14E);
  static const _goldDark = Color(0xFFB8862B);
  static const _charcoal = Color(0xFF3E3D3B);
  static const _charcoalLight = Color(0xFF55534F);

  static const _bladeReach = 2.3;

  // Swing path: a flat ellipse around the avatar (avatar-radius units). The
  // angle runs from back to front (closest) and is mirrored in x so the
  // swing goes right to left: back-right, around the front, out front-left;
  // sin(angle) > 0 is in front of the avatar.
  static const _swingFrom = 3.68;
  static const _swingTo = .2;
  static const _rx = 1.5;
  static const _ry = .42;
  static const _cy = .35;
  static const _grip = Offset(0, 1.0);

  /// How far the kabuto's top (dome, horns, crest, brim) is raised from where
  /// it would rest on a head: the brim's lower edge lands on the avatar's top.
  static const _lift = .6;

  /// Where the side plates end, in avatar radii below the centre, and how much
  /// wider than their original drawing they are.
  static const _wingEnd = .15;
  static const _wingWide = 1.3;

  /// Scale of the horns, and the dome's height scale.
  static const _hornScale = .62;
  static const _domeScale = .75;

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress;
    final r = avatarSize / 2;
    final c = size.center(Offset.zero);

    // Katana: fades in .42-.50, swings .56-.66, gone by .72.
    final swing = Curves.easeInOutCubic.transform(_seg(.56, .66));
    final angle = _swingFrom + (_swingTo - _swingFrom) * swing;
    final bladeAlpha = _seg(.42, .5) * (1 - _seg(.66, .72));
    final trailFade = 1 - _seg(.66, .8);
    final showBlade = p >= .42 && p < .72;
    final showTrail = p >= .56 && p < .8;
    final inFront = math.sin(angle) >= 0;

    if (!front) {
      if (showTrail) _trail(canvas, c, r, angle, trailFade, front: false);
      if (showBlade && !inFront) _swordAt(canvas, c, r, angle, bladeAlpha);
      return;
    }
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..scale(r);
    _browShadow(canvas);
    for (final s in const [-1.0, 1.0]) {
      _wing(canvas, s);
    }
    _dome(canvas);
    _horns(canvas);
    _brim(canvas);
    _crest(canvas);
    canvas.restore();
    if (showTrail) _trail(canvas, c, r, angle, trailFade, front: true);
    if (showBlade && inFront) _swordAt(canvas, c, r, angle, bladeAlpha);
  }

  Offset _onPath(double angle) =>
      Offset(-math.cos(angle) * _rx, _cy + math.sin(angle) * _ry);

  /// Katana from the grip to the swing point, foreshortened by distance and
  /// thicker when it is in front (closer).
  void _swordAt(Canvas canvas, Offset c, double r, double angle, double a) {
    if (a <= 0) return;
    final tip = _onPath(angle);
    final dir = tip - _grip;
    final near = .75 + .45 * (math.sin(angle) + 1) / 2;
    canvas
      ..save()
      ..translate(c.dx + _grip.dx * r, c.dy + _grip.dy * r)
      ..rotate(math.atan2(dir.dy, dir.dx))
      ..scale(dir.distance / _bladeReach * r, near * r);
    _layer(canvas, a, () => _katana(canvas));
    canvas.restore();
  }

  void _layer(Canvas canvas, double alpha, void Function() draw) {
    if (alpha >= 1) return draw();
    canvas.saveLayer(
      null,
      Paint()..color = Color.fromRGBO(0, 0, 0, alpha.clamp(0.0, 1.0)),
    );
    draw();
    canvas.restore();
  }

  Paint _fill(Color color) => Paint()..color = color;

  Paint _stroke(Color color, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round
    ..color = color;

  void _shape(Canvas canvas, Path path, Color fill) => canvas
    ..drawPath(path, _fill(fill))
    ..drawPath(path, _stroke(_edge, .03));

  void _rivet(Canvas canvas, Offset at, [double size = .045]) => canvas
    ..drawCircle(at, size, _fill(_gold))
    ..drawCircle(at, size, _stroke(_goldDark, .015))
    ..drawCircle(
      at - Offset(size * .3, size * .3),
      size * .35,
      _fill(const Color(0xFFFFE9A8)),
    );

  /// The brim shades the top of the photo.
  void _browShadow(Canvas canvas) {
    const area = Rect.fromLTRB(-1, -.4 - _lift, 1, -.1 - _lift);
    canvas
      ..save()
      ..clipPath(
        Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: .94)),
      )
      ..drawRect(
        area,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x66000000), Color(0x00000000)],
          ).createShader(area),
      )
      ..restore();
  }

  /// Fukigaeshi: a slanted, axe-like side wing with gold trim, on the left
  /// when [s] is -1 and on the right when it is 1. It hangs from the brim's
  /// level down to [_wingEnd], longer than wide.
  void _wing(Canvas canvas, double s) {
    const top = -.61 - _lift;
    const tall = (_wingEnd - top) / 1.06;
    canvas
      ..save()
      ..translate(s * 1.05, top + .56 * tall)
      ..rotate(-s * .14)
      ..scale(_wingWide, tall);
    final wing = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-.17, -.5, .17, .5),
      const Radius.circular(.05),
    );
    // Folded-back cap at the top.
    final cap = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-.2, -.56, .2, -.34),
      const Radius.circular(.05),
    );
    canvas
      ..drawRRect(wing, _fill(_redLight))
      ..drawRRect(wing.deflate(.05), _stroke(_gold, .04))
      ..drawRRect(wing, _stroke(_edge, .025))
      ..drawRRect(cap, _fill(_red))
      ..drawRRect(cap, _stroke(_edge, .025));
    _rivet(canvas, const Offset(0, -.45), .03);
    _rivet(canvas, const Offset(0, .1), .03);
    canvas.restore();
  }

  /// Hachi: the shaded dome with ribs radiating from the crest, stretched to
  /// the brim's width. The stretch is applied to the points, not the canvas,
  /// so the lines keep an even width.
  void _dome(Canvas canvas) {
    double x(double v) => v * 1.88;
    double y(double v) => v * _domeScale - .32 - _lift;
    Offset fit(Offset p) => Offset(x(p.dx), y(p.dy));
    final bowl = Path()
      ..moveTo(x(-.42), y(-.1))
      ..cubicTo(x(-.44), y(-.62), x(-.2), y(-.8), 0, y(-.8))
      ..cubicTo(x(.2), y(-.8), x(.44), y(-.62), x(.42), y(-.1))
      ..close();
    final box =
        fit(const Offset(-.44, -.8)) & Size(.88 * 1.88, .7 * _domeScale);
    canvas
      ..drawPath(
        bowl,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-.4, -.6),
            radius: 1.1,
            colors: [_redLight, _red, _redDark],
            stops: [0, .55, 1],
          ).createShader(box),
      )
      ..save()
      ..clipPath(bowl);
    final crest = fit(const Offset(0, -.3));
    for (final deg in const [-160, -128, -90, -52, -20]) {
      final a = deg * math.pi / 180;
      final end = fit(
        const Offset(0, -.3) + Offset(math.cos(a), math.sin(a)) * .7,
      );
      canvas
        ..drawLine(crest, end, _stroke(_redDark, .05))
        ..drawLine(
          crest + const Offset(-.012, -.012),
          end + const Offset(-.012, -.012),
          _stroke(const Color(0x55FFB3A6), .015),
        );
    }
    canvas
      ..restore()
      ..drawPath(bowl, _stroke(_edge, .025));
  }

  /// Kuwagata: one U-shaped horn piece with wavy, flared tips, set on the
  /// dome's front.
  void _horns(Canvas canvas) {
    canvas
      ..save()
      ..translate(0, -.62 - _lift + .14 * _hornScale)
      ..scale(_hornScale);
    final horns = Path()
      ..moveTo(0, -.2)
      ..cubicTo(-.2, -.22, -.3, -.5, -.31, -.72)
      ..quadraticBezierTo(-.31, -.84, -.27, -.93)
      // Wavy crown of the left tip.
      ..quadraticBezierTo(-.36, -1.0, -.44, -1.05)
      ..quadraticBezierTo(-.5, -.98, -.58, -1.01)
      ..quadraticBezierTo(-.66, -1.1, -.74, -1.09)
      ..quadraticBezierTo(-.8, -1.02, -.88, -1.03)
      ..quadraticBezierTo(-.76, -.92, -.7, -.8)
      ..cubicTo(-.6, -.52, -.36, -.12, 0, -.08)
      ..cubicTo(.36, -.12, .6, -.52, .7, -.8)
      ..quadraticBezierTo(.76, -.92, .88, -1.03)
      ..quadraticBezierTo(.8, -1.02, .74, -1.09)
      ..quadraticBezierTo(.66, -1.1, .58, -1.01)
      ..quadraticBezierTo(.5, -.98, .44, -1.05)
      ..quadraticBezierTo(.36, -1.0, .27, -.93)
      ..quadraticBezierTo(.31, -.84, .31, -.72)
      ..cubicTo(.3, -.5, .2, -.22, 0, -.2)
      ..close();
    canvas
      ..drawPath(horns, _fill(_gold))
      ..drawPath(
        Path()
          ..moveTo(-.62, -.86)
          ..quadraticBezierTo(-.5, -.5, -.2, -.2)
          ..moveTo(.62, -.86)
          ..quadraticBezierTo(.5, -.5, .2, -.2),
        _stroke(const Color(0xFFFFE08A), .03),
      )
      ..drawPath(horns, _stroke(_goldDark, .025))
      ..restore();
  }

  /// Mabizashi: the wide brim with a gold lip.
  void _brim(Canvas canvas) {
    canvas
      ..save()
      ..translate(0, -.36 - _lift)
      ..scale(1.5, 1.4);
    _shape(
      canvas,
      Path()
        ..moveTo(-.52, -.13)
        ..quadraticBezierTo(0, -.22, .52, -.13)
        ..lineTo(.52, .04)
        ..quadraticBezierTo(0, -.04, -.52, .04)
        ..close(),
      _redLight,
    );
    canvas
      ..drawPath(
        Path()
          ..moveTo(-.5, .03)
          ..quadraticBezierTo(0, -.05, .5, .03),
        _stroke(_gold, .04),
      )
      ..restore();
  }

  /// Crest disc in a gold ring, at the dome's foot.
  void _crest(Canvas canvas) {
    canvas
      ..save()
      ..translate(0, -.64 - _lift)
      ..scale(1.2)
      ..drawCircle(Offset.zero, .11, _fill(_gold))
      ..drawCircle(Offset.zero, .11, _stroke(_goldDark, .02))
      ..drawCircle(Offset.zero, .07, _fill(_charcoal))
      ..drawCircle(const Offset(-.02, -.02), .025, _fill(_charcoalLight))
      ..restore();
  }

  /// Drawn in avatar-radius units, pivot at the grip, blade along +x.
  void _katana(Canvas canvas) {
    // Tsuka with diamond wrap.
    canvas.drawRRect(
      RRect.fromLTRBR(-.55, -.055, -.04, .055, const Radius.circular(.04)),
      _fill(const Color(0xFF7A1E24)),
    );
    final wrap = _fill(const Color(0xFFE8E2D0));
    for (var x = -.48; x < -.08; x += .09) {
      canvas.drawPath(
        Path()
          ..moveTo(x, 0)
          ..lineTo(x + .035, -.04)
          ..lineTo(x + .07, 0)
          ..lineTo(x + .035, .04)
          ..close(),
        wrap,
      );
    }
    // Tsuba and habaki.
    const guard = Rect.fromLTRB(-.05, -.14, .05, .14);
    canvas
      ..drawOval(guard, _fill(const Color(0xFF2A2A2E)))
      ..drawOval(guard, _stroke(_gold, .025))
      ..drawRect(const Rect.fromLTRB(.05, -.045, .14, .045), _fill(_gold));
    // Curved blade with a light temper line.
    final blade = Path()
      ..moveTo(.14, -.04)
      ..quadraticBezierTo(1.15, -.1, 2.2, -.14)
      ..lineTo(_bladeReach, -.1)
      ..quadraticBezierTo(1.15, 0, .14, .04)
      ..close();
    canvas
      ..drawPath(
        blade,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFF6F9FC), Color(0xFFA3AEBA)],
          ).createShader(const Rect.fromLTRB(.14, -.14, 2.3, .04)),
      )
      ..drawPath(blade, _stroke(const Color(0xFF5B6470), .02))
      ..drawPath(
        Path()
          ..moveTo(.2, .005)
          ..quadraticBezierTo(1.15, -.05, 2.15, -.1),
        _stroke(Colors.white.withValues(alpha: .8), .015),
      );
  }

  /// Swing arc along the ellipse from the start to [head]: the far half (behind
  /// the avatar) or the near half (in front of it). Thin at the tail, and fatter both
  /// toward the leading edge and where it is closer to the viewer.
  void _trail(
    Canvas canvas,
    Offset c,
    double r,
    double head,
    double fade, {
    required bool front,
  }) {
    if (fade <= 0 || _swingFrom - head < .05) return;
    // Back half is angles above pi, front half below it.
    final from = front ? math.pi : _swingFrom;
    final to = front ? head : math.max(head, math.pi);
    if (from - to <= 0) return;
    const n = 40;
    final outer = <Offset>[];
    final inner = <Offset>[];
    for (var i = 0; i <= n; i++) {
      final a = from + (to - from) * i / n;
      final u = (_swingFrom - a) / (_swingFrom - head);
      final near = .5 + .5 * (math.sin(a) + 1) / 2;
      final w = .22 * math.pow(u, .8) * near;
      final pt = _onPath(a);
      // Widen outward from the ellipse centre.
      final out = Offset(-math.cos(a), math.sin(a) * .6);
      outer.add(c + (pt + out * w) * r);
      inner.add(c + (pt - out * w * .3) * r);
    }
    final path = Path()..moveTo(outer.first.dx, outer.first.dy);
    for (final pt in [...outer.skip(1), ...inner.reversed]) {
      path.lineTo(pt.dx, pt.dy);
    }
    path.close();
    canvas
      ..drawPath(
        path,
        Paint()
          ..color = const Color(0xFF9FE3FF).withValues(alpha: .6 * fade)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      )
      ..drawPath(
        path,
        Paint()..color = Colors.white.withValues(alpha: .95 * fade),
      );
  }
}
