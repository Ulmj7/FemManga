part of 'avatar_decorations.dart';

/// Mad: a red broken ring spinning behind the avatar, and in front a
/// heavy-breathing huff and a pulsing anger mark. One 1.6s burst at the start
/// of every 4s cycle, then rest.
class _MadPainter extends _DecorationPainter {
  const _MadPainter(super.animation, super.avatarSize, {required this.front});

  final bool front;

  @override
  void paint(Canvas canvas, Size size) {
    final t = (progress / .4).clamp(0.0, 1.0);
    if (!front) {
      // Ring centred on the avatar, swelling slightly with the burst.
      final ring = Size.square(avatarSize + 16);
      final spin = Curves.easeInOutCubic.transform(t) * math.pi * 2;
      canvas
        ..save()
        ..translate(size.width / 2, size.height / 2)
        ..scale(1 + math.sin(t * math.pi) * .06)
        ..translate(-ring.width / 2, -ring.height / 2);
      _MadRingPainter(spin).paint(canvas, ring);
      canvas.restore();
      return;
    }
    _HuffPainter(t, avatarSize).paint(canvas, size);
    // Anger mark in the top-right corner: two quick pops per burst.
    const mark = Size.square(52);
    canvas
      ..save()
      ..translate(size.width - mark.width / 2, mark.height / 2)
      ..scale(1 + math.sin(t * math.pi * 2).abs() * .6)
      ..translate(-mark.width / 2, -mark.height / 2);
    const _AngerMarkPainter().paint(canvas, mark);
    canvas.restore();
  }
}

class _MadRingPainter extends CustomPainter {
  const _MadRingPainter(this.spin);

  final double spin;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final paint = Paint()
      ..color = const Color(0xFFE33B46)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final outer = Rect.fromCircle(center: center, radius: size.width / 2 - 2);
    final inner = outer.deflate(5);
    // Outer broken ring spins one way, thin inner ring the other.
    paint.strokeWidth = 3.5;
    canvas.drawArc(outer, -.25 + spin, 2.25, false, paint);
    canvas.drawArc(outer, 2.35 + spin, 3.05, false, paint);
    paint.strokeWidth = 1.6;
    canvas.drawArc(inner, 1.1 - spin, 1.6, false, paint);
    canvas.drawArc(inner, 3.3 - spin, 2.4, false, paint);
  }

  @override
  bool shouldRepaint(covariant _MadRingPainter oldDelegate) =>
      oldDelegate.spin != spin;
}

/// Manga "heavy breathing" huff: a white puff with two speed lines (like 💨)
/// that pops out left of the lower face once per burst.
class _HuffPainter extends CustomPainter {
  const _HuffPainter(this.t, this.avatarSize);

  /// Burst progress 0..1; nothing is drawn while resting.
  final double t;
  final double avatarSize;

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0 || t >= 1) return;
    // Pop in with overshoot, throb, then fade out over the last quarter.
    final scale = t < .2
        ? Curves.easeOutBack.transform(t / .2)
        : 1 + math.sin((t - .2) / .8 * math.pi * 2) * .06;
    final fade = t < .75 ? 1.0 : 1 - (t - .75) / .25;
    final s = avatarSize * .38;
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * .09
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF1F1B20).withValues(alpha: fade);
    final fill = Paint()..color = Colors.white.withValues(alpha: fade);
    // Cloud around the origin, bumps facing right, in units of its height;
    // mirrored below so it blows away from the avatar with lines trailing back.
    final bumps = [
      (Offset(s * .02, -s * .26), s * .24),
      (Offset(s * .24, 0), s * .26),
      (Offset(s * .02, s * .26), s * .24),
      (Offset(-s * .04, 0), s * .28),
    ];
    canvas
      ..save()
      // Left of the mouth, 20% up from the avatar's bottom edge.
      ..translate(
        size.width / 2 - avatarSize * (.5 + .06 * t),
        size.height / 2 + avatarSize * .3,
      )
      // Tilted 45° so it blows down-left, away from the mouth.
      ..rotate(-math.pi / 4)
      ..scale(-scale, scale);
    // Stroke every circle before filling so the cloud reads as one shape.
    for (final (c, r) in bumps) {
      canvas.drawCircle(c, r, ink);
    }
    for (final (c, r) in bumps) {
      canvas.drawCircle(c, r, fill);
    }
    // Speed lines: white with a dark edge so they read on any background.
    final lines = [
      (Offset(-s * .95, -s * .1), Offset(-s * .36, -s * .1)),
      (Offset(-s * .8, s * .14), Offset(-s * .42, s * .14)),
    ];
    final edge = Paint.from(ink)..strokeWidth = s * .17;
    final core = Paint.from(ink)
      ..color = fill.color
      ..strokeWidth = s * .08;
    for (final (a, b) in lines) {
      canvas.drawLine(a, b, edge);
    }
    for (final (a, b) in lines) {
      canvas.drawLine(a, b, core);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _HuffPainter oldDelegate) =>
      oldDelegate.t != t || oldDelegate.avatarSize != avatarSize;
}

class _AngerMarkPainter extends CustomPainter {
  const _AngerMarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFFF3B45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.square
      ..strokeJoin = StrokeJoin.miter;
    final path = Path()
      ..moveTo(3, 17)
      ..lineTo(13, 18)
      ..lineTo(12, 5)
      ..moveTo(25, 4)
      ..lineTo(25, 16)
      ..lineTo(39, 14)
      ..moveTo(39, 27)
      ..lineTo(27, 26)
      ..lineTo(28, 39)
      ..moveTo(16, 39)
      ..lineTo(16, 28)
      ..lineTo(3, 29);
    // Path is authored on a 42px grid.
    canvas.scale(size.width / 42);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _AngerMarkPainter oldDelegate) => false;
}
