part of 'avatar_decorations.dart';

/// Fluffy puppy hood framing the avatar (outside its edge): a sleeping puppy
/// head on top, long floppy ears down the sides and a bone tag at the bottom.
/// Each 4s cycle it breathes in (hood swells, a snot bubble inflates), then
/// snores: the bubble pops, the mouth drops open with the tongue out, the ears
/// twitch and "Z z z" float up and fade.
class _PuppyPainter extends _DecorationPainter {
  const _PuppyPainter(super.animation, super.avatarSize);

  static const _fur = Color(0xFFD9A066);
  static const _furLight = Color(0xFFF0C890);
  static const _furDark = Color(0xFFB47A42);
  static const _ear = Color(0xFF8A5A33);
  static const _earDark = Color(0xFF6B4423);
  static const _muzzle = Color(0xFFF7E3C4);
  static const _ink = Color(0xFF2B1D14);
  static const _gold = Color(0xFFF3C54E);

  /// Snoring (.5-.85): mouth open, ears twitch.
  double get _snore => math.sin(_seg(.5, .85) * math.pi);

  Paint _stroke(Color color, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = color;

  @override
  void paint(Canvas canvas, Size size) {
    final breath = .5 - .5 * math.cos(progress * math.pi * 2);
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..scale(avatarSize / 2 * (1 + .03 * breath));
    _hood(canvas);
    _ears(canvas);
    _face(canvas);
    _tag(canvas);
    _zzz(canvas);
    canvas.restore();
  }

  /// Outline: a ring with a small head bump on top. Static, so built once.
  static final Path _outer = Path.combine(
    PathOperation.union,
    Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: 1.2)),
    Path()..addOval(
      Rect.fromCenter(center: const Offset(0, -1.1), width: 1.24, height: .86),
    ),
  );

  /// The fur itself: the outline minus the avatar.
  static final Path _ring = Path.combine(
    PathOperation.difference,
    _outer,
    Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: .97)),
  );

  void _hood(Canvas canvas) {
    final outer = _outer;
    final hood = _ring;
    canvas
      ..drawPath(
        hood,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-.3, -.5),
            radius: .9,
            colors: [_furLight, _fur, _furDark],
            stops: [0, .55, 1],
          ).createShader(const Rect.fromLTRB(-1.3, -1.55, 1.3, 1.3)),
      )
      ..drawPath(outer, _stroke(_earDark, .035))
      // Soft inner shadow on the avatar edge.
      ..drawCircle(Offset.zero, .985, _stroke(const Color(0x552B1D14), .04));
    // Fur texture: short strokes around the ring.
    for (var i = 0; i < 36; i++) {
      final a = i * math.pi * 2 / 36 + .05;
      final d = Offset(math.cos(a), math.sin(a));
      final n = Offset(-d.dy, d.dx);
      canvas.drawLine(
        d * 1.06 - n * .02,
        d * 1.12 + n * .02,
        _stroke(_furDark.withValues(alpha: .6), .018),
      );
    }
  }

  /// Floppy teardrop ears hanging from the sides of the head: a little thin
  /// at the root, widening evenly to a round bottom; they twitch on the
  /// snore.
  void _ears(Canvas canvas) {
    for (final s in const [-1.0, 1.0]) {
      // Centre line from inside the head down to the ear's bottom.
      final root = Offset(s * .44, -1.32);
      final ctrl = Offset(s * .8, -1.3);
      final tip = Offset(s * .88, -.92);
      Offset along(double u) =>
          root * ((1 - u) * (1 - u)) + ctrl * (2 * (1 - u) * u) + tip * (u * u);
      Offset normal(double u) {
        final d = (ctrl - root) * (2 * (1 - u)) + (tip - ctrl) * (2 * u);
        return Offset(-d.dy, d.dx) / d.distance;
      }

      // Half-width grows evenly from .07 at the root to .17 at the bottom.
      double half(double u) => .07 + .1 * u;
      const n = 20;
      final left = <Offset>[];
      final right = <Offset>[];
      for (var i = 0; i <= n; i++) {
        final u = i / n;
        left.add(along(u) + normal(u) * half(u));
        right.add(along(u) - normal(u) * half(u));
      }
      // Round bottom: a half circle around the tip.
      final tipDir = along(1) - along(.95);
      final a0 = math.atan2(tipDir.dy, tipDir.dx);
      final side = Path()..moveTo(left.first.dx, left.first.dy);
      for (final pt in left.skip(1)) {
        side.lineTo(pt.dx, pt.dy);
      }
      side.arcTo(
        Rect.fromCircle(center: tip, radius: half(1)),
        math.atan2(left.last.dy - tip.dy, left.last.dx - tip.dx),
        _sweepSign(left.last, tip, a0) * math.pi,
        false,
      );
      for (final pt in right.reversed.skip(1)) {
        side.lineTo(pt.dx, pt.dy);
      }
      final ear = Path.from(side)..close();

      canvas
        ..save()
        ..translate(root.dx, root.dy)
        ..rotate(s * _snore * .08)
        ..translate(-root.dx, -root.dy)
        ..drawPath(
          ear,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [_ear, _earDark],
            ).createShader(const Rect.fromLTRB(-1.1, -1.45, 1.1, -.5)),
        )
        // Outline the sides and bottom only, so the root blends into the head.
        ..drawPath(side, _stroke(_ink, .03))
        // Soft sheen down the ear.
        ..drawPath(
          Path()
            ..moveTo(along(.15).dx, along(.15).dy)
            ..quadraticBezierTo(
              along(.55).dx + s * .03,
              along(.55).dy,
              along(.85).dx,
              along(.85).dy,
            ),
          _stroke(const Color(0x55F0C890), .035),
        )
        ..restore();
    }
  }

  /// +1 or -1: which way to sweep a half circle round [tip] from [from] so
  /// it passes through the tip direction [a0].
  double _sweepSign(Offset from, Offset tip, double a0) {
    final start = math.atan2(from.dy - tip.dy, from.dx - tip.dx);
    var mid = a0 - start;
    while (mid > math.pi) {
      mid -= math.pi * 2;
    }
    while (mid < -math.pi) {
      mid += math.pi * 2;
    }
    return mid >= 0 ? 1 : -1;
  }

  /// Sleeping puppy face on the head bump.
  void _face(Canvas canvas) {
    final p = progress;
    // Brown patch around the right eye.
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(.22, -1.2), width: .3, height: .24),
      Paint()..color = _furDark,
    );
    for (final s in const [-1.0, 1.0]) {
      final eye = Offset(s * .22, -1.2);
      canvas
        // Closed, relaxed eyes.
        ..drawArc(
          Rect.fromCenter(center: eye, width: .17, height: .1),
          .15,
          math.pi - .3,
          false,
          _stroke(_ink, .035),
        )
        // Little eyebrow spots.
        ..drawOval(
          Rect.fromCenter(
            center: eye + const Offset(0, -.13),
            width: .08,
            height: .05,
          ),
          Paint()..color = _earDark,
        )
        // Blush.
        ..drawCircle(
          Offset(s * .38, -1.06),
          .06,
          Paint()..color = const Color(0x55F2798B),
        );
    }

    // Muzzle, then the mouth (opens on the snore with the tongue out).
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, -1.02), width: .44, height: .26),
      Paint()..color = _muzzle,
    );
    final open = _snore;
    if (open > .05) {
      final mouth = Rect.fromCenter(
        center: Offset(0, -.97 + .03 * open),
        width: .12 + .04 * open,
        height: .04 + .09 * open,
      );
      canvas
        ..drawOval(mouth, Paint()..color = const Color(0xFF6B1E2E))
        ..drawOval(
          Rect.fromCenter(
            center: Offset(0, mouth.bottom - .01),
            width: .09,
            height: .05 + .05 * open,
          ),
          Paint()..color = const Color(0xFFF07A8A),
        );
    }
    canvas.drawPath(
      Path()
        ..moveTo(-.1, -.99)
        ..quadraticBezierTo(-.05, -.94, 0, -1.0)
        ..quadraticBezierTo(.05, -.94, .1, -.99),
      _stroke(_ink, .025),
    );
    // Shiny black nose.
    final nose = Path()
      ..moveTo(-.08, -1.1)
      ..quadraticBezierTo(0, -1.14, .08, -1.1)
      ..quadraticBezierTo(.06, -1.03, 0, -1.02)
      ..quadraticBezierTo(-.06, -1.03, -.08, -1.1)
      ..close();
    canvas
      ..drawPath(nose, Paint()..color = _ink)
      ..drawOval(
        Rect.fromCenter(
          center: const Offset(-.025, -1.09),
          width: .04,
          height: .02,
        ),
        Paint()..color = const Color(0xAAFFFFFF),
      );

    // Snot bubble inflates (.15-.5) then pops with a little burst.
    const bubbleAt = Offset(-.07, -1.06);
    if (p > .15 && p < .5) {
      final size = .02 + .12 * Curves.easeIn.transform(_seg(.15, .5));
      final c = bubbleAt + Offset(-size * .85, size * .15);
      canvas
        ..drawCircle(c, size, Paint()..color = const Color(0x66BFE6FF))
        ..drawCircle(c, size, _stroke(const Color(0xAAFFFFFF), .015))
        ..drawCircle(
          c + Offset(-size * .35, -size * .35),
          size * .22,
          Paint()..color = const Color(0xCCFFFFFF),
        );
    } else if (p >= .5 && p < .56) {
      final t = _seg(.5, .56);
      final c = bubbleAt + const Offset(-.1, .02);
      for (var k = 0; k < 6; k++) {
        final a = k * math.pi / 3;
        final d = Offset(math.cos(a), math.sin(a));
        canvas.drawLine(
          c + d * (.1 + .06 * t),
          c + d * (.14 + .08 * t),
          _stroke(Colors.white.withValues(alpha: 1 - t), .02),
        );
      }
    }
  }

  /// Gold bone-shaped tag at the bottom.
  void _tag(Canvas canvas) {
    const y = 1.18;
    final bone = Path.combine(
      PathOperation.union,
      Path()..addRRect(
        RRect.fromLTRBR(
          -.16,
          y - .045,
          .16,
          y + .045,
          const Radius.circular(.03),
        ),
      ),
      Path()
        ..addOval(
          Rect.fromCircle(center: const Offset(-.17, y - .045), radius: .06),
        )
        ..addOval(
          Rect.fromCircle(center: const Offset(-.17, y + .045), radius: .06),
        )
        ..addOval(
          Rect.fromCircle(center: const Offset(.17, y - .045), radius: .06),
        )
        ..addOval(
          Rect.fromCircle(center: const Offset(.17, y + .045), radius: .06),
        ),
    );
    canvas
      ..drawPath(bone, Paint()..color = _gold)
      ..drawPath(bone, _stroke(const Color(0xFF9A6A12), .025))
      ..drawCircle(
        const Offset(-.05, y - .01),
        .02,
        Paint()..color = const Color(0xCCFFFFFF),
      );
  }

  /// Three Z's drifting up and to the right while snoring (.45-1).
  void _zzz(Canvas canvas) {
    for (var k = 0; k < 3; k++) {
      final t = ((progress - .45 - k * .12) / .45).clamp(0.0, 1.0);
      if (t <= 0 || t >= 1) continue;
      final pos = Offset.lerp(
        const Offset(.35, -1.22),
        Offset(1.0 + k * .14, -1.8 - k * .1),
        Curves.easeOut.transform(t),
      )!;
      final size = .07 + .08 * t + k * .025;
      final alpha = math.min(1.0, t * 5) * (1 - t);
      final z = Path()
        ..moveTo(-size, -size)
        ..lineTo(size, -size)
        ..lineTo(-size, size)
        ..lineTo(size, size);
      canvas
        ..save()
        ..translate(pos.dx, pos.dy)
        ..rotate(.25 * math.sin(t * math.pi * 2 + k))
        ..drawPath(z, _stroke(_earDark.withValues(alpha: alpha), size * .55))
        ..drawPath(z, _stroke(Colors.white.withValues(alpha: alpha), size * .3))
        ..restore();
    }
  }
}
