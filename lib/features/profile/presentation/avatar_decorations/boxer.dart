part of 'avatar_decorations.dart';

/// Boxing gear: a padded head guard around the top of the avatar and two
/// gloves held in a high guard at its lower corners, bobbing in stance. Each
/// 4s cycle the right glove winds back, fires straight at the viewer with
/// speed lines and a comic impact burst (everything shakes), then snaps back
/// to guard. The punch starts after the reduced-motion frame (.18).
class _BoxerPainter extends _DecorationPainter {
  const _BoxerPainter(super.animation, super.avatarSize);

  static const _red = Color(0xFFE53935);
  static const _redDark = Color(0xFF8E1B1B);
  static const _redLight = Color(0xFFFF8A80);
  static const _edge = Color(0xFF3B0A0A);
  static const _white = Color(0xFFF7F4EF);

  // Guard positions (avatar-radius units) and resting tilt.
  static const _leftGuard = Offset(-.64, .5);
  static const _rightGuard = Offset(.64, .5);
  static const _guardTilt = .28;

  Paint _stroke(Color color, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress;
    // Punch phases: wind-up .3-.36, strike .36-.41, impact .41-.5,
    // back .5-.64.
    final windUp = Curves.easeOut.transform(_seg(.3, .36));
    final strike = Curves.easeInCubic.transform(_seg(.36, .41));
    final back = Curves.easeInOutCubic.transform(_seg(.5, .64));
    final out = strike * (1 - back);
    // Impact shake while the punch lands.
    final shake = p > .42 && p < .52
        ? Offset(math.sin(p * 400), math.cos(p * 330)) * .025
        : Offset.zero;
    // Boxer's bounce.
    final bob = math.sin(p * math.pi * 4) * .03;

    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..scale(avatarSize / 2)
      ..translate(shake.dx, shake.dy);
    _headGuard(canvas);

    // Left glove stays in guard, tucking in a little during the punch.
    final tuck = out * .1;
    _glove(
      canvas,
      _leftGuard + Offset(tuck, bob - tuck),
      -_guardTilt,
      1,
      mirror: true,
    );

    // Impact burst and speed lines behind the punching glove.
    if (p > .4 && p < .56) _impact(canvas, _seg(.4, .56));

    // Right glove: pulls back on wind-up, then drives straight at the viewer.
    // Past the first stretch it turns knuckles-first (front view), with a
    // slight corkscrew, ghost trail, zoom lines and a small bounce on impact.
    final pull = windUp * (1 - strike) * .12;
    Offset posAt(double o) =>
        Offset.lerp(_rightGuard, const Offset(.08, .04), o)! +
        Offset(pull, bob + pull * .5);
    double growAt(double o) => 1 + 1.15 * o - pull;
    final bounce = 1 + .06 * math.sin(_seg(.41, .5) * math.pi);
    final punchPos = posAt(out);
    if (out < .3) {
      _glove(
        canvas,
        punchPos,
        _guardTilt * (1 - out),
        growAt(out),
        mirror: false,
      );
    } else {
      if (p < .45) {
        // Fading afterimages trailing back toward the guard.
        for (final (lag, alpha) in const [(.28, .18), (.14, .32)]) {
          final o = (out - lag).clamp(.3, 1.0);
          _frontGlove(canvas, posAt(o), growAt(o), -.5 * o, alpha);
        }
      }
      _zoomLines(canvas, punchPos, growAt(out), _seg(.38, .52));
      _frontGlove(canvas, punchPos, growAt(out) * bounce, -.5 * out, 1);
    }
    canvas.restore();
  }

  /// One padded piece hugging the avatar from forehead down the cheeks;
  /// static, built once.
  static final Path _guardShape = Path.combine(
    PathOperation.intersect,
    Path.combine(
      PathOperation.difference,
      Path()..addOval(
        Rect.fromCenter(
          center: const Offset(0, -.18),
          width: 2.36,
          height: 2.28,
        ),
      ),
      Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: .95)),
    ),
    // Wraps down past the ears onto the cheeks.
    Path()..addRect(const Rect.fromLTRB(-1.4, -1.5, 1.4, .5)),
  );

  /// Red padded head guard around the top of the avatar: forehead pad, ear
  /// pads down the sides, white piping and a star patch.
  void _headGuard(Canvas canvas) {
    final guard = _guardShape;
    final shader = const RadialGradient(
      center: Alignment(-.3, -.6),
      radius: .9,
      colors: [_redLight, _red, _redDark],
      stops: [0, .45, 1],
    ).createShader(const Rect.fromLTRB(-1.25, -1.35, 1.25, .1));
    canvas
      ..drawPath(guard, Paint()..shader = shader)
      ..drawPath(guard, _stroke(_edge, .03));
    // Stitched seams where the cheek sections start, and ear openings.
    for (final side in const [-1.0, 1.0]) {
      final a = side < 0 ? math.pi + .45 : -.45;
      final d = Offset(math.cos(a), math.sin(a));
      for (var k = 0; k < 3; k++) {
        final r0 = .98 + k * .07;
        canvas.drawLine(
          d * r0,
          d * (r0 + .04),
          _stroke(_white.withValues(alpha: .8), .02),
        );
      }
      canvas
        ..drawCircle(Offset(side * 1.05, .02), .05, Paint()..color = _edge)
        ..drawCircle(Offset(side * 1.05, .02), .075, _stroke(_redDark, .02));
    }
    // White piping along the band and a star patch on the forehead.
    canvas.drawArc(
      Rect.fromCenter(center: const Offset(0, -.1), width: 2.14, height: 2.14),
      math.pi + .35,
      math.pi - .7,
      false,
      _stroke(_white.withValues(alpha: .85), .025),
    );
    const patch = Offset(0, -1.17);
    canvas
      ..drawOval(
        Rect.fromCenter(center: patch, width: .3, height: .18),
        Paint()..color = _white,
      )
      ..drawPath(_star(patch, .07, .03), Paint()..color = _red);
  }

  Path _star(Offset c, double outer, double inner) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final a = -math.pi / 2 + i * math.pi / 5;
      final r = i.isEven ? outer : inner;
      final pt = c + Offset(math.cos(a), math.sin(a)) * r;
      i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
    }
    return path..close();
  }

  /// A leather boxing glove, knuckles up, thumb on the inner side (toward the
  /// centre; [mirror] flips it for the left hand): padded fist with a
  /// finger-roll crease, separate thumb tied at the tip, stitched piping,
  /// brand patch, glossy leather and a laced cuff.
  void _glove(
    Canvas canvas,
    Offset at,
    double tilt,
    double scale, {
    required bool mirror,
  }) {
    final k = scale * .62;
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(tilt)
      ..scale(mirror ? -k : k, k);

    const leather = RadialGradient(
      center: Alignment(-.35, -.55),
      radius: 1.0,
      colors: [Color(0xFFFF6B61), Color(0xFFD32F2F), Color(0xFF7F1414)],
      stops: [0, .5, 1],
    );

    // Cuff: shaded cylinder with a red trim band, eyelets and laces.
    const cuffRect = Rect.fromLTRB(-.3, .18, .34, .76);
    final cuff = RRect.fromRectAndRadius(cuffRect, const Radius.circular(.1));
    canvas
      ..drawRRect(
        cuff,
        Paint()
          ..shader = const LinearGradient(
            colors: [Color(0xFFCFC8BE), Color(0xFFFBF9F5), Color(0xFFBDB5AA)],
            stops: [0, .45, 1],
          ).createShader(cuffRect),
      )
      ..drawRect(const Rect.fromLTRB(-.3, .22, .34, .3), Paint()..color = _red)
      ..drawRRect(cuff, _stroke(_edge, .035));
    final eyelet = Paint()..color = const Color(0xFF9EA3A8);
    for (var i = 0; i < 4; i++) {
      final y = .37 + i * .1;
      canvas
        ..drawCircle(Offset(-.1, y), .022, eyelet)
        ..drawCircle(Offset(.14, y), .022, eyelet);
      if (i < 3) {
        canvas
          ..drawLine(
            Offset(-.1, y),
            Offset(.14, y + .1),
            _stroke(_redDark, .028),
          )
          ..drawLine(
            Offset(.14, y),
            Offset(-.1, y + .1),
            _stroke(_redDark, .028),
          );
      }
    }

    // Main padded fist: wide at the knuckles, tapering to the wrist.
    final body = Path()
      ..moveTo(-.28, .26)
      ..cubicTo(-.52, .1, -.56, -.42, -.24, -.62)
      ..cubicTo(.02, -.78, .44, -.66, .48, -.3)
      ..cubicTo(.52, -.02, .44, .2, .34, .28)
      ..close();
    final bodyBounds = body.getBounds();
    canvas.drawPath(body, Paint()..shader = leather.createShader(bodyBounds));
    canvas
      ..save()
      ..clipPath(body)
      // Shadow and crease where the finger roll folds over.
      ..drawPath(
        Path()
          ..moveTo(-.44, -.28)
          ..quadraticBezierTo(.04, -.06, .5, -.32),
        _stroke(const Color(0x33000000), .1),
      )
      ..drawPath(
        Path()
          ..moveTo(-.44, -.3)
          ..quadraticBezierTo(.04, -.08, .5, -.34),
        _stroke(_redDark, .028),
      )
      // Stitched piping just inside the edge (the outline scaled in 10%).
      ..translate(.02, -.19)
      ..scale(.9)
      ..translate(-.02, .19)
      ..drawPath(body, _stroke(const Color(0x66FFC4BD), .02))
      ..restore();

    // Brand patch on the back of the hand.
    const patch = Offset(.12, .06);
    canvas
      ..drawOval(
        Rect.fromCenter(center: patch, width: .32, height: .15),
        Paint()..color = _white.withValues(alpha: .92),
      )
      ..drawPath(_star(patch, .05, .022), Paint()..color = _red);

    // Thumb along the inner side, tied to the fist at its tip.
    final thumb = Path()
      ..moveTo(-.3, .22)
      ..cubicTo(-.62, .14, -.66, -.18, -.46, -.34)
      ..cubicTo(-.38, -.4, -.3, -.34, -.32, -.24)
      ..cubicTo(-.36, -.06, -.28, .08, -.2, .14)
      ..close();
    canvas
      ..drawPath(
        thumb.shift(const Offset(.02, .02)),
        Paint()..color = const Color(0x55000000),
      )
      ..drawPath(thumb, Paint()..shader = leather.createShader(bodyBounds))
      ..drawPath(thumb, _stroke(_edge, .03))
      // Creases at the thumb's base and the tie strap at its tip.
      ..drawArc(
        const Rect.fromLTRB(-.5, -.02, -.3, .1),
        math.pi * .1,
        math.pi * .8,
        false,
        _stroke(_redDark, .02),
      )
      ..drawArc(
        const Rect.fromLTRB(-.52, .06, -.32, .18),
        math.pi * .1,
        math.pi * .8,
        false,
        _stroke(_redDark, .02),
      )
      ..drawLine(
        const Offset(-.46, -.3),
        const Offset(-.33, -.27),
        _stroke(_edge, .05),
      );

    // Leather sheen: a soft broad highlight and a sharp glint.
    const sheen = Rect.fromLTRB(-.36, -.62, .08, -.34);
    canvas
      ..drawOval(
        sheen,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.white.withValues(alpha: .5),
              Colors.white.withValues(alpha: 0),
            ],
          ).createShader(sheen),
      )
      ..drawOval(
        Rect.fromCenter(
          center: const Offset(-.18, -.52),
          width: .12,
          height: .05,
        ),
        Paint()..color = Colors.white.withValues(alpha: .85),
      )
      ..drawPath(body, _stroke(_edge, .035))
      ..restore();
  }

  /// Radial zoom lines around the fist as it comes at the viewer.
  void _zoomLines(Canvas canvas, Offset at, double grow, double t) {
    if (t <= 0 || t >= 1) return;
    final paint = _stroke(Colors.white.withValues(alpha: .75 * (1 - t)), .025);
    for (var k = 0; k < 14; k++) {
      final a = k * math.pi * 2 / 14 + .2;
      final d = Offset(math.cos(a), math.sin(a));
      final from = .42 * grow + .15 * t;
      final len = (.18 + .1 * (k % 3)) * (1 - t * .5);
      canvas.drawLine(at + d * from, at + d * (from + len), paint);
    }
  }

  /// The glove seen knuckles-first, as it lands: padded striking face with
  /// four rolled fingers, the thumb wrapped across the bottom and the cuff
  /// tucked behind. [turn] adds the punch's corkscrew.
  void _frontGlove(
    Canvas canvas,
    Offset at,
    double scale,
    double turn,
    double alpha,
  ) {
    final k = scale * .62;
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(turn)
      ..scale(k);
    if (alpha < 1) {
      canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, alpha));
    }
    // Cuff peeking out behind, toward the arm.
    final cuff = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-.02, .18, .58, .62),
      const Radius.circular(.18),
    );
    canvas
      ..drawRRect(cuff, Paint()..color = const Color(0xFFD8D1C7))
      ..drawRRect(cuff, _stroke(_edge, .035));

    // Striking face.
    const faceRect = Rect.fromLTRB(-.52, -.48, .52, .46);
    final face = Path()
      ..addRRect(RRect.fromRectAndRadius(faceRect, const Radius.circular(.44)));
    canvas
      ..drawPath(
        face,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-.3, -.4),
            radius: .95,
            colors: [Color(0xFFFF7A70), Color(0xFFD32F2F), Color(0xFF7F1414)],
            stops: [0, .5, 1],
          ).createShader(faceRect),
      )
      ..save()
      ..clipPath(face);
    // Four rolled fingers across the top, each with a knuckle highlight.
    for (var i = 0; i < 4; i++) {
      final x = -.39 + i * .26;
      canvas
        ..drawPath(
          Path()
            ..moveTo(x + .13, -.46)
            ..quadraticBezierTo(x + .17, -.16, x + .13, .08),
          _stroke(_redDark.withValues(alpha: .7), .025),
        )
        ..drawOval(
          Rect.fromCenter(center: Offset(x, -.3), width: .14, height: .1),
          Paint()..color = Colors.white.withValues(alpha: .28),
        );
    }
    // Fold where the fingers curl under, and the darker palm below it.
    canvas
      ..drawPath(
        Path()
          ..moveTo(-.52, .06)
          ..quadraticBezierTo(0, .16, .52, .04),
        _stroke(const Color(0x40000000), .08),
      )
      ..drawPath(
        Path()
          ..moveTo(-.52, .06)
          ..quadraticBezierTo(0, .14, .52, .04),
        _stroke(_redDark, .028),
      )
      ..restore();

    // Thumb wrapped across the bottom of the fist.
    final thumb = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-.46, .12, .18, .34),
      const Radius.circular(.11),
    );
    canvas
      ..drawRRect(
        thumb.shift(const Offset(.015, .025)),
        Paint()..color = const Color(0x55000000),
      )
      ..drawRRect(
        thumb,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFE85248), Color(0xFF9A1C1C)],
          ).createShader(thumb.outerRect),
      )
      ..drawRRect(thumb, _stroke(_edge, .03))
      ..drawLine(
        const Offset(.02, .15),
        const Offset(.02, .31),
        _stroke(_redDark, .02),
      );

    // Glossy glint and outline.
    canvas
      ..drawOval(
        Rect.fromCenter(
          center: const Offset(-.22, -.34),
          width: .2,
          height: .09,
        ),
        Paint()..color = Colors.white.withValues(alpha: .8),
      )
      ..drawPath(face, _stroke(_edge, .04));
    if (alpha < 1) canvas.restore();
    canvas.restore();
  }

  /// Comic impact burst: a jagged star flashing out behind the glove.
  void _impact(Canvas canvas, double t) {
    final grow = Curves.easeOutBack.transform(math.min(1.0, t * 2.5));
    final alpha = 1 - Curves.easeIn.transform(t);
    const c = Offset(.05, -.05);
    final burst = Path();
    const points = 12;
    for (var i = 0; i < points * 2; i++) {
      final a = i * math.pi / points + .2;
      final r = (i.isEven ? .95 : .6) * grow * (1 + .08 * math.sin(i * 1.7));
      final pt = c + Offset(math.cos(a), math.sin(a)) * r;
      i == 0 ? burst.moveTo(pt.dx, pt.dy) : burst.lineTo(pt.dx, pt.dy);
    }
    burst.close();
    canvas
      ..drawPath(
        burst,
        Paint()..color = const Color(0xFFFFD54F).withValues(alpha: alpha),
      )
      ..drawPath(
        burst,
        _stroke(const Color(0xFFE65100).withValues(alpha: alpha), .04),
      )
      ..drawCircle(
        c,
        .35 * grow,
        Paint()..color = Colors.white.withValues(alpha: alpha * .9),
      );
  }
}
