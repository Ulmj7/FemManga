part of 'avatar_decorations.dart';

/// A wisp ghost circles the avatar, passing behind and in front, then rushes
/// at the viewer as a ghost nun's face that covers the avatar: eyes snap open
/// and glow, the grin stretches, the head twitches, then it fades. One run per
/// 4s cycle; rests at the start so the reduced-motion frame (.18) is calm.
class _HauntPainter extends _DecorationPainter {
  const _HauntPainter(super.animation, super.avatarSize, {required this.front});

  // Orbit: flat ellipse through the avatar's middle, 1.25 laps ending front
  // centre. sin(angle) > 0 is in front of the avatar.
  static const _rx = 1.18;
  static const _ry = .34;
  static const _laps = 2.5 * math.pi;

  final bool front;

  Offset _orbit(double angle) =>
      Offset(math.cos(angle) * _rx, math.sin(angle) * _ry);

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress;
    final r = avatarSize / 2;
    final c = size.center(Offset.zero);

    // Faint mist that always hangs around the avatar.
    if (!front) {
      canvas.drawCircle(
        c,
        r * 1.08,
        Paint()
          ..color = const Color(0xFFB9C3CC)
              .withValues(alpha: .18 + .08 * math.sin(p * math.pi * 4))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
    }

    // Orbiting wisp .20-.55.
    if (p >= .2 && p < .56) {
      final t = Curves.easeInOutSine.transform(_seg(.2, .55));
      final head = t * _laps;
      final fadeIn = _seg(.2, .26);
      // Tail: fading puffs along the path just behind the head.
      for (var k = 10; k >= 1; k--) {
        final a = head - k * .09;
        if (a < 0) continue;
        if ((math.sin(a) >= 0) != front) continue;
        final depth = .8 + .25 * math.sin(a);
        canvas.drawCircle(
          c + _orbit(a) * r,
          r * .12 * (1 - k / 12) * depth,
          Paint()
            ..color = const Color(0xFFE8EEF3)
                .withValues(alpha: .5 * (1 - k / 11) * fadeIn)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
        );
      }
      if ((math.sin(head) >= 0) == front) {
        _wisp(
          canvas,
          c + _orbit(head) * r,
          r * (.8 + .25 * math.sin(head)),
          fadeIn,
        );
      }
    }

    // Face rushes forward .55-.64, holds and twitches, fades .82-.92.
    if (front && p >= .55 && p < .92) {
      final rush = Curves.easeOutExpo.transform(_seg(.55, .64));
      final exit = Curves.easeInCubic.transform(_seg(.82, .92));
      // Horror flicker while it lunges.
      final flicker = rush < 1 && math.sin(p * 900) < -.4 ? .35 : 1.0;
      final alpha = math.min(1.0, rush * 2.5) * (1 - exit) * flicker;
      final from = _orbit(_laps);
      final at = c + from * r * (1 - rush);
      final scale = (.25 + .9 * rush) * (1 - .25 * exit);
      final twitch = p > .64 && p < .82
          ? math.sin(p * 260) * .05 + math.sin(p * 97) * .03
          : 0.0;
      // Darken the avatar behind the face.
      canvas.drawCircle(
        c,
        r,
        Paint()..color = const Color(0xFF050506).withValues(alpha: alpha * .9),
      );
      canvas
        ..save()
        ..translate(at.dx + twitch * r * .3, at.dy)
        ..rotate(-.06 + twitch)
        ..scale(r * scale);
      _layer(canvas, alpha, () {
        _face(
          canvas,
          eyes: Curves.easeOutBack.transform(_seg(.63, .67)),
          grin: Curves.easeOutCubic.transform(_seg(.62, .74)),
          glow: .7 + .3 * math.sin(p * 180),
        );
      });
      canvas.restore();
    }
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

  /// Small glowing ghost head with a hollow face.
  void _wisp(Canvas canvas, Offset at, double r, double alpha) {
    canvas
      ..drawCircle(
        at,
        r * .22,
        Paint()
          ..color = const Color(0xFFDDE7EE).withValues(alpha: .6 * alpha)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      )
      ..drawCircle(
        at,
        r * .15,
        Paint()..color = const Color(0xFFF2F5F7).withValues(alpha: .95 * alpha),
      );
    final hollow = Paint()
      ..color = const Color(0xFF15161A).withValues(alpha: .9 * alpha);
    canvas
      ..drawOval(
        Rect.fromCenter(
          center: at + Offset(-r * .05, -r * .02),
          width: r * .05,
          height: r * .07,
        ),
        hollow,
      )
      ..drawOval(
        Rect.fromCenter(
          center: at + Offset(r * .05, -r * .02),
          width: r * .05,
          height: r * .07,
        ),
        hollow,
      )
      ..drawOval(
        Rect.fromCenter(
          center: at + Offset(0, r * .07),
          width: r * .05,
          height: r * .06,
        ),
        hollow,
      );
  }

  /// Ghost nun face in avatar-radius units around its centre.
  void _face(
    Canvas canvas, {
    required double eyes,
    required double grin,
    required double glow,
  }) {
    // Black veil.
    final veil = Path()
      ..moveTo(-.98, 1.02)
      ..cubicTo(-1.08, .2, -.88, -1.08, 0, -1.08)
      ..cubicTo(.88, -1.08, 1.08, .2, .98, 1.02)
      ..close();
    canvas.drawPath(
      veil,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0, -.2),
          radius: .9,
          colors: [Color(0xFF2A2B30), Color(0xFF0E0F12)],
        ).createShader(const Rect.fromLTRB(-1.05, -1.08, 1.05, 1.02)),
    );

    // White coif framing the face.
    const coif = Rect.fromLTRB(-.66, -.82, .66, .92);
    canvas.drawOval(
      coif,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0, -.3),
          radius: .8,
          colors: [Color(0xFFF1EFEA), Color(0xFFBDB9B1)],
        ).createShader(coif),
    );

    // Pale, cold, sunken face.
    const face = Rect.fromLTRB(-.5, -.52, .5, .82);
    canvas
      ..save()
      ..clipPath(Path()..addOval(face))
      ..drawRect(
        face,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(0, -.3),
            radius: .9,
            colors: [Color(0xFFE9E7E1), Color(0xFFB4B1A9), Color(0xFF5E5A54)],
            stops: [0, .55, 1],
          ).createShader(face),
      );

    // Hollow cheeks, temples and a shadowed brow.
    for (final s in const [-1.0, 1.0]) {
      _soft(canvas, Offset(s * .34, .34), .3, .42, const Color(0x99302A25));
      _soft(canvas, Offset(s * .44, -.2), .22, .36, const Color(0x88302A25));
    }
    _soft(canvas, const Offset(0, -.16), .7, .22, const Color(0x55302A25));

    // Deep black eye sockets slanting toward the nose.
    for (final s in const [-1.0, 1.0]) {
      canvas
        ..save()
        ..translate(s * .21, -.04)
        ..rotate(s * .2);
      _soft(canvas, Offset.zero, .64, .48, const Color(0xF0080606), core: .4);
      _soft(canvas, Offset.zero, .38, .26, const Color(0xFF050404), core: .6);
      // Pale eye behind a lid that snaps open.
      if (eyes > 0) {
        final eye = Rect.fromCenter(
          center: Offset.zero,
          width: .17,
          height: .07 * eyes,
        );
        canvas
          ..save()
          ..clipPath(Path()..addOval(eye))
          ..drawRect(eye, Paint()..color = const Color(0xFFD9D3BC))
          ..drawCircle(
            Offset(s * -.012, 0),
            .034,
            Paint()..color = const Color(0xFFBFB27A),
          )
          ..drawCircle(
            Offset(s * -.012, 0),
            .012,
            Paint()..color = const Color(0xFF050505),
          )
          ..restore();
        _soft(
          canvas,
          Offset(s * -.012, 0),
          .16,
          .12,
          const Color(0xFFF3E27A).withValues(alpha: .35 * glow * eyes),
        );
      }
      canvas.restore();
      // Furrowed brow and a crease between the eyes.
      canvas
        ..drawPath(
          Path()
            ..moveTo(s * .44, -.22)
            ..quadraticBezierTo(s * .22, -.24, s * .05, -.12),
          _line(const Color(0xAA1E1814), .03),
        )
        ..drawLine(
          Offset(s * .04, -.2),
          Offset(s * .05, -.08),
          _line(const Color(0x881E1814), .018),
        )
        // Dark bag under the eye.
        ..drawPath(
          Path()
            ..moveTo(s * .34, .1)
            ..quadraticBezierTo(s * .22, .16, s * .1, .1),
          _line(const Color(0x77201A16), .02),
        );
    }

    // Nose: shadowed bridge and slit nostrils.
    canvas
      ..drawPath(
        Path()
          ..moveTo(-.05, .02)
          ..quadraticBezierTo(-.09, .18, -.08, .26),
        _line(const Color(0x66302822), .025),
      )
      ..drawOval(
        Rect.fromCenter(
          center: const Offset(-.05, .28),
          width: .06,
          height: .03,
        ),
        Paint()..color = const Color(0xFF1A1411),
      )
      ..drawOval(
        Rect.fromCenter(
          center: const Offset(.05, .28),
          width: .06,
          height: .03,
        ),
        Paint()..color = const Color(0xFF1A1411),
      );

    _grin(canvas, grin);

    // Cracks at the temples and chin.
    final crack = _line(const Color(0x77201A16), .012);
    for (final s in const [-1.0, 1.0]) {
      canvas
        ..drawPath(
          Path()
            ..moveTo(s * .46, -.34)
            ..lineTo(s * .38, -.27)
            ..lineTo(s * .41, -.2)
            ..lineTo(s * .34, -.12),
          crack,
        )
        ..drawPath(
          Path()
            ..moveTo(s * .08, .74)
            ..lineTo(s * .12, .66)
            ..lineTo(s * .09, .6),
          crack,
        );
    }
    canvas.restore();
  }

  /// Soft oval shadow: solid [color] out to [core] of the radius, then
  /// fading to nothing at the edge.
  void _soft(
    Canvas canvas,
    Offset at,
    double w,
    double h,
    Color color, {
    double core = 0,
  }) {
    final rect = Rect.fromCenter(center: at, width: w, height: h);
    canvas.drawOval(
      rect,
      Paint()
        ..shader = RadialGradient(
          colors: [color, color, color.withValues(alpha: 0)],
          stops: [0, core, 1],
        ).createShader(rect),
    );
  }

  /// Wide grin full of uneven pointed teeth; [open] 0..1 stretches it.
  void _grin(Canvas canvas, double open) {
    final w = .28 + .18 * open;
    final corner = .42 - .07 * open;
    const lip = .56;
    final bottom = .66 + .12 * open;
    final mouth = Path()
      ..moveTo(-w, corner)
      ..quadraticBezierTo(0, lip, w, corner)
      ..quadraticBezierTo(0, bottom, -w, corner)
      ..close();
    // Deep smile lines carved up the cheeks.
    for (final s in const [-1.0, 1.0]) {
      canvas.drawPath(
        Path()
          ..moveTo(s * (w - .02), corner)
          ..quadraticBezierTo(s * (w + .08), corner - .14, s * (w - .02), .14),
        _line(const Color(0xAA2A221D), .025),
      );
    }
    _soft(
      canvas,
      Offset(0, (corner + bottom) / 2),
      w * 2.6,
      .5,
      const Color(0x88201814),
    );
    canvas
      ..drawPath(mouth, _line(const Color(0xFF2B1A1A), .06))
      ..drawPath(mouth, Paint()..color = const Color(0xFF3A0E0E))
      ..save()
      ..clipPath(mouth);
    _soft(
      canvas,
      Offset(0, (lip + bottom) / 2),
      w * 1.6,
      .3,
      const Color(0xFF050202),
    );

    // Lip curves as parabolas through the corners and the quad midpoint.
    double arc(double x, double ctrl) =>
        corner + (ctrl - corner) * .5 * (1 - (x / w) * (x / w));
    final tooth = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFE2D8B0), Color(0xFF9C8A5A)],
      ).createShader(Rect.fromLTRB(-w, corner, w, bottom));
    final gap = _line(const Color(0xFF2A1E12), .006);
    const n = 14;
    for (var i = 0; i < n; i++) {
      final x0 = -w + 2 * w * i / n;
      final x1 = -w + 2 * w * (i + 1) / n;
      final xm = (x0 + x1) / 2 + math.sin(i * 7.3) * .006;
      // Uneven lengths so the teeth look filed and crooked.
      final long = 1 + .45 * math.sin(i * 2.9).abs();
      final upper = Path()
        ..moveTo(x0, arc(x0, lip) - .03)
        ..lineTo(x1, arc(x1, lip) - .03)
        ..lineTo(xm, arc(xm, lip) + (.06 + .03 * open) * long)
        ..close();
      final lower = Path()
        ..moveTo(x0, arc(x0, bottom) + .03)
        ..lineTo(x1, arc(x1, bottom) + .03)
        ..lineTo(xm, arc(xm, bottom) - (.05 + .02 * open) * long)
        ..close();
      canvas
        ..drawPath(upper, tooth)
        ..drawPath(upper, gap)
        ..drawPath(lower, tooth)
        ..drawPath(lower, gap);
    }
    canvas.restore();
  }

  Paint _line(Color color, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..color = color;
}
