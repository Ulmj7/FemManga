part of 'avatar_decorations.dart';

/// Maneki-neko framing the avatar in a flat sticker style, using the space
/// around it so the avatar itself stays visible: big cat ears behind its
/// top corners, a collar and bell along its bottom, a beckoning paw on the
/// right and a paw holding a gold koban on the left. Each 4s cycle the right
/// paw beckons twice (briefly crossing the edge), orange light rays sweep in
/// from an upper-left angle and fade, and the coin glints. Rests at the
/// start so the reduced-motion frame (.18) is calm.
class _NekoPainter extends _DecorationPainter {
  const _NekoPainter(super.animation, super.avatarSize, {required this.front});

  static const _ink = Color(0xFF2B2522);
  static const _fur = Color(0xFFFFFFFF);
  static const _cream = Color(0xFFF1E3CF);
  static const _orange = Color(0xFFF39A2B);
  static const _orangeDark = Color(0xFFE0701C);
  static const _red = Color(0xFFE63329);
  static const _gold = Color(0xFFFFCB3D);
  static const _goldDark = Color(0xFFD08A12);
  static const _ray = Color(0xFFF7A21B);

  // Beckoning arm pivots at the elbow beside the avatar.
  static const _elbow = Offset(-1.02, .08);

  final bool front;

  Paint get _outline => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = .055
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round
    ..color = _ink;

  Paint _line(Color color, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..color = color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = avatarSize / 2;
    final c = size.center(Offset.zero);
    if (!front) _rays(canvas, c, r);
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..scale(r);
    if (front) {
      _collar(canvas);
      // The paws are drawn for the opposite sides, so mirror them: beckoning
      // paw on the right, coin on the left. Each is a size down and nudged
      // outward so it sits beside the avatar rather than over it.
      canvas
        ..save()
        ..scale(-1, 1);
      _compact(
        canvas,
        const Offset(1.0, .5),
        () => _coinPaw(canvas),
        shift: const Offset(.14, .05),
      );
      _compact(
        canvas,
        const Offset(-1.06, .4),
        () => _beckoningArm(canvas),
        shift: const Offset(-.12, 0),
      );
      canvas.restore();
    } else {
      _ears(canvas);
    }
    canvas.restore();
  }

  void _compact(
    Canvas canvas,
    Offset anchor,
    void Function() draw, {
    Offset shift = Offset.zero,
  }) {
    canvas
      ..save()
      ..translate(anchor.dx + shift.dx, anchor.dy + shift.dy)
      ..scale(.82)
      ..translate(-anchor.dx, -anchor.dy);
    draw();
    canvas.restore();
  }

  /// Dashed orange rays that sweep in around the cat from an upper-left
  /// angle, turn slowly, then fade (.22-.9).
  void _rays(Canvas canvas, Offset c, double r) {
    if (progress < .22 || progress >= .9) return;
    final sweep = Curves.easeOutCubic.transform(_seg(.22, .5));
    final alpha = _seg(.22, .28) * (1 - _seg(.74, .9));
    final turn = _seg(.22, .9) * .35;
    const start = -math.pi / 2 - .7;
    const count = 40;
    final paint = _line(_ray.withValues(alpha: alpha), r * .045);
    for (var i = 0; i < count; i++) {
      final along = i / count;
      if (along > sweep) continue;
      final a = start + along * math.pi * 2 + turn;
      final dir = Offset(math.cos(a), math.sin(a));
      // Mixed lengths and a gap, like hand-drawn burst lines.
      final inner = 1.14 + .08 * (i % 3);
      final len = .2 + .16 * (.5 + .5 * math.sin(i * 2.7));
      canvas.drawLine(
        c + dir * (inner * r),
        c + dir * ((inner + len) * r),
        paint,
      );
      if (i.isEven) {
        canvas.drawLine(
          c + dir * ((inner + len + .07) * r),
          c + dir * ((inner + len + .13) * r),
          paint,
        );
      }
    }
  }

  /// Big cat ears popping out from behind the avatar's top-left and
  /// top-right; their bases hide under the avatar.
  void _ears(Canvas canvas) {
    for (final (angle, calico) in const [
      (-math.pi * .75, true),
      (-math.pi * .25, false),
    ]) {
      canvas
        ..save()
        ..translate(math.cos(angle) * .82, math.sin(angle) * .82)
        ..rotate(angle + math.pi / 2);
      final ear = Path()
        ..moveTo(-.42, .1)
        ..quadraticBezierTo(-.44, -.5, -.08, -.86)
        ..quadraticBezierTo(0, -.92, .08, -.86)
        ..quadraticBezierTo(.44, -.5, .42, .1)
        ..close();
      canvas
        ..drawPath(ear, Paint()..color = _fur)
        ..save()
        ..clipPath(ear);
      if (calico) {
        canvas
          ..drawCircle(const Offset(-.3, -.5), .32, Paint()..color = _orange)
          ..drawCircle(
            const Offset(-.36, -.44),
            .18,
            Paint()..color = _orangeDark,
          );
      }
      canvas
        ..restore()
        ..drawPath(ear, _outline)
        // Red inner ear with a few white fur tufts.
        ..drawPath(
          Path()
            ..moveTo(-.25, .02)
            ..quadraticBezierTo(-.27, -.42, -.03, -.68)
            ..quadraticBezierTo(0, -.72, .03, -.68)
            ..quadraticBezierTo(.27, -.42, .25, .02)
            ..close(),
          Paint()..color = _red,
        );
      for (final x in const [-.12, 0.0, .12]) {
        canvas.drawLine(
          Offset(x, -.02),
          Offset(x * 1.3, -.26 - (x == 0 ? .06 : 0)),
          _line(_fur, .04),
        );
      }
      canvas.restore();
    }
  }

  /// Red collar hugging the bottom of the avatar with gold studs, and the
  /// gold bell hanging from it.
  void _collar(Canvas canvas) {
    final band = Rect.fromCircle(center: Offset.zero, radius: 1.07);
    const from = .62;
    const sweep = math.pi - from * 2;
    canvas
      ..drawArc(band, from, sweep, false, _line(_ink, .17))
      ..drawArc(band, from, sweep, false, _line(_red, .11));
    for (final a in const [.95, 1.25, 1.89, 2.19]) {
      canvas.drawCircle(
        Offset(math.cos(a), math.sin(a)) * 1.07,
        .028,
        Paint()..color = _gold,
      );
    }
    const bell = Offset(0, 1.22);
    canvas
      ..drawCircle(bell, .15, Paint()..color = _gold)
      ..drawCircle(bell, .15, _outline)
      ..drawLine(
        bell + const Offset(-.14, -.02),
        bell + const Offset(.14, -.02),
        _line(_ink, .03),
      )
      ..drawCircle(bell + const Offset(0, .07), .028, Paint()..color = _ink)
      ..drawCircle(
        bell + const Offset(-.05, -.07),
        .035,
        Paint()..color = const Color(0xFFFFF3C4),
      );
  }

  /// Arm raised beside the avatar (drawn left, mirrored); beckons twice (.2-.52) by folding the
  /// paw down around the elbow and back up.
  void _beckoningArm(Canvas canvas) {
    final t = _seg(.2, .52);
    final fold = math.pow(math.sin(t * math.pi * 2).abs(), .8) * .75;
    canvas
      ..save()
      ..translate(_elbow.dx, _elbow.dy)
      ..rotate(fold.toDouble())
      ..translate(-_elbow.dx, -_elbow.dy);
    // Chunky arm rising out of the body's side.
    final arm = RRect.fromLTRBR(
      -1.32,
      -.6,
      -.8,
      .42,
      const Radius.circular(.26),
    );
    canvas
      ..drawRRect(arm, Paint()..color = _fur)
      // Soft cream shade on the inner side.
      ..drawRRect(
        RRect.fromLTRBR(-.96, -.46, -.86, .3, const Radius.circular(.05)),
        Paint()..color = _cream,
      )
      // Calico spot on the forearm.
      ..save()
      ..clipRRect(arm)
      ..drawCircle(const Offset(-1.3, -.05), .2, Paint()..color = _orange)
      ..restore()
      ..drawRRect(arm, _outline);
    // Paw with toe lines, sitting on top of the arm.
    const paw = Offset(-1.06, -.7);
    const pawRect = Rect.fromLTRB(-1.36, -.95, -.76, -.45);
    canvas
      ..drawOval(pawRect, Paint()..color = _fur)
      ..drawOval(pawRect, _outline);
    for (final x in const [-.12, 0.0, .12]) {
      canvas.drawLine(
        paw + Offset(x, -.24),
        paw + Offset(x, -.12),
        _line(_ink, .04),
      );
    }
    canvas.restore();
  }

  /// Gold koban (drawn right, mirrored) with a paw curled over its top; a shine sweeps
  /// across it (.52-.64).
  void _coinPaw(Canvas canvas) {
    const coin = Rect.fromLTRB(.72, -.06, 1.3, 1.02);
    final coinPath = Path()..addOval(coin);
    canvas
      ..drawPath(
        coinPath,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFFE27A), _gold, Color(0xFFF2A91C)],
          ).createShader(coin),
      )
      ..drawOval(coin.deflate(.06), _line(_goldDark, .025));
    // Stylised stamped marks (decorative, not real characters).
    final mark = _line(const Color(0xFF8A5A12), .045);
    for (final y in const [.28, .5, .72]) {
      canvas
        ..drawLine(Offset(.9, y), Offset(1.12, y - .04), mark)
        ..drawLine(Offset(1.0, y - .08), Offset(.98, y + .08), mark);
    }
    final shine = _seg(.52, .64);
    if (shine > 0 && shine < 1) {
      final x = coin.left - .3 + (coin.width + .6) * shine;
      canvas
        ..save()
        ..clipPath(coinPath)
        ..drawPath(
          Path()
            ..moveTo(x, coin.top)
            ..lineTo(x + .14, coin.top)
            ..lineTo(x - .16, coin.bottom)
            ..lineTo(x - .3, coin.bottom)
            ..close(),
          Paint()..color = Colors.white.withValues(alpha: .7),
        )
        ..restore();
    }
    canvas.drawPath(coinPath, _outline);
    // Paw hooked over the coin's upper-left edge.
    const paw = Offset(.8, .12);
    canvas
      ..drawOval(
        Rect.fromCenter(center: paw, width: .44, height: .38),
        Paint()..color = _fur,
      )
      ..drawOval(
        Rect.fromCenter(center: paw, width: .44, height: .38),
        _outline,
      );
    for (final y in const [.08, .18]) {
      canvas.drawLine(
        paw + Offset(.08, y - .1),
        paw + Offset(.2, y - .08),
        _line(_ink, .035),
      );
    }
  }
}
