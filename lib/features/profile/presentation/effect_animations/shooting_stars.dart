part of 'effect_animations.dart';

/// A meteor shower with molten rock bodies, fire plumes and breaking debris.
/// Geometry is deterministic; only this painter repaints from the shared clock.
class _ShootingStarsPainter extends CustomPainter {
  const _ShootingStarsPainter(this.timeline) : super(repaint: timeline);

  static const cycle = Duration(seconds: 10);
  static const _ice = Color(0xFFFFB54A);
  static const _violet = Color(0xFFFF6336);
  static const _gold = Color(0xFFFFE4A0);
  static const _meteors = [
    // Three overlapping waves, with smaller companions around the lead stars.
    _ShootingStar(.55, 1.45, Offset(1.01, -.03), Offset(.18, .66), 1, _ice),
    _ShootingStar(.98, 1.15, Offset(.69, -.04), Offset(-.12, .56), .55, _gold),
    _ShootingStar(
      1.22,
      1.45,
      Offset(.44, -.02),
      Offset(-.16, .72),
      .6,
      _violet,
    ),
    _ShootingStar(1.65, 1.65, Offset(1.02, .02), Offset(.29, .84), .8, _violet),
    _ShootingStar(1.92, 1.25, Offset(.82, -.03), Offset(.12, .81), .7, _ice),
    _ShootingStar(2.18, 1.2, Offset(1.04, .12), Offset(.48, .88), .5, _gold),
    _ShootingStar(3.55, 1.3, Offset(.97, -.04), Offset(.06, .76), .9, _ice),
    _ShootingStar(
      3.83,
      1.3,
      Offset(.53, -.03),
      Offset(-.12, .67),
      .55,
      _violet,
    ),
    _ShootingStar(4.1, 1.5, Offset(1.03, .02), Offset(.37, .93), .65, _gold),
    _ShootingStar(4.38, 1.35, Offset(.77, -.02), Offset(.17, .88), .75, _ice),
    _ShootingStar(4.65, 1.2, Offset(.58, -.05), Offset(-.13, .71), .5, _violet),
    _ShootingStar(4.95, 1.15, Offset(1.02, .18), Offset(.49, .91), .6, _gold),
    _ShootingStar(6.3, 1.6, Offset(1.02, -.03), Offset(.13, .88), 1.05, _ice),
    _ShootingStar(6.42, 1.4, Offset(.64, -.03), Offset(-.14, .76), .6, _gold),
    _ShootingStar(6.53, 1.3, Offset(.88, -.02), Offset(.32, .9), .7, _violet),
    _ShootingStar(6.66, 1.2, Offset(.38, -.02), Offset(-.15, .65), .5, _ice),
    _ShootingStar(6.78, 1.1, Offset(1.04, .13), Offset(.55, .92), .65, _gold),
    _ShootingStar(6.9, 1.05, Offset(.74, -.03), Offset(.04, .84), .55, _violet),
  ];

  final Animation<double> timeline;

  static Future<EffectRun?> start(
    BuildContext context,
    Animation<double> timeline,
  ) async => EffectRun(_ShootingStarsPainter(timeline));

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final seconds = timeline.value * cycle.inSeconds;
    // Blank at the loop seam and during the final quiet beat.
    if (seconds < .2 || seconds > 8.65) return;
    final scale = (size.width / 480).clamp(.5, 1.35);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (var i = 0; i < 14; i++) {
      final phase = (seconds - .2 - (i % 5) * .17) / 2.3;
      if (phase <= 0 || phase >= 1) continue;
      final alpha = math.pow(math.sin(phase * math.pi), 2).toDouble() * .38;
      final position = Offset(
        size.width * (.08 + ((i * 37) % 87) / 100),
        size.height * (.025 + ((i * 13) % 24) / 100),
      );
      _spark(canvas, position, (.65 + i % 3 * .35) * scale, _ice, alpha);
    }
    for (final meteor in _meteors) {
      final elapsed = seconds - meteor.delay;
      if (elapsed < 0 || elapsed > meteor.flight + .7) continue;
      final start = Offset(
        meteor.from.dx * size.width,
        meteor.from.dy * size.height,
      );
      final end = Offset(meteor.to.dx * size.width, meteor.to.dy * size.height);
      final vector = end - start;
      if (elapsed <= meteor.flight) {
        final progress = elapsed / meteor.flight;
        final travel = Curves.easeInQuad.transform(progress);
        final head = start + vector * travel;
        final alpha = math
            .min(progress / .08, (1 - progress) / .17)
            .clamp(0.0, 1.0);
        final radius = meteor.weight * scale * 9;
        // Delayed samples leave a tapering string of small glowing fragments.
        final normal = Offset(-vector.dy, vector.dx) / vector.distance;
        for (var j = 0; j < 7; j++) {
          final age = .026 + j * .024;
          final lag = progress - age;
          if (lag < 0) continue;
          final point =
              start +
              vector * Curves.easeInQuad.transform(lag) +
              normal * math.sin(j * 2.4) * (2.0 + j) * radius;
          _spark(
            canvas,
            point,
            (1.7 - j * .17) * radius,
            j.isEven ? meteor.color : _gold,
            alpha * (1 - j / 8) * .85,
          );
        }
        canvas.save();
        canvas.translate(head.dx, head.dy);
        canvas.rotate(math.atan2(vector.dy, vector.dx));
        _meteor(
          canvas,
          math.min(460 * meteor.weight * scale, vector.distance * travel),
          radius,
          meteor.color,
          alpha,
          elapsed * 1.6,
        );
        canvas.restore();
      } else {
        // A spreading pressure ring and twelve tumbling molten fragments.
        final fade = (elapsed - meteor.flight) / .7;
        final alpha = math.sin(fade * math.pi) * (1 - fade) * .85;
        _spark(
          canvas,
          end,
          (1 - fade) * 22 * meteor.weight * scale,
          meteor.color,
          alpha,
        );
        canvas.drawCircle(
          end,
          (18 + fade * 118) * meteor.weight * scale,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = (1 - fade) * 5 * scale
            ..color = _gold.withValues(alpha: alpha * .6),
        );
        for (var j = 0; j < 12; j++) {
          final angle = j * math.pi * 2 / 12 - .7;
          final point =
              end +
              Offset(math.cos(angle), math.sin(angle)) *
                  (18 + fade * (92 + j % 3 * 22)) *
                  meteor.weight *
                  scale;
          _spark(
            canvas,
            point,
            (1 - fade) * 8 * meteor.weight * scale,
            j.isEven ? meteor.color : _gold,
            alpha,
          );
        }
      }
    }
    canvas.restore();
  }

  void _meteor(
    Canvas canvas,
    double length,
    double scale,
    Color color,
    double alpha,
    double rotation,
  ) {
    if (length <= 0 || alpha <= 0) return;
    final width = 5.6 * scale;
    final rect = Rect.fromLTRB(-length, -width, 4 * scale, width);
    final tail = Path()
      ..moveTo(-length, 0)
      ..cubicTo(-length * .54, -width * .12, -length * .12, -width, 0, -scale)
      ..lineTo(4 * scale, 0)
      ..lineTo(0, scale)
      ..cubicTo(-length * .12, width, -length * .54, width * .12, -length, 0)
      ..close();
    canvas.drawPath(
      tail,
      Paint()
        ..shader = LinearGradient(
          colors: [
            _violet.withValues(alpha: 0),
            _violet.withValues(alpha: alpha * .42),
            color.withValues(alpha: alpha * .9),
            _gold.withValues(alpha: alpha),
          ],
          stops: const [0, .38, .82, 1],
        ).createShader(rect),
    );
    // Two hot inner tongues run through the broad orange fire plume.
    for (final side in [-1.0, 1.0]) {
      final flame = Path()
        ..moveTo(-length * .86, side * width * .08)
        ..quadraticBezierTo(
          -length * .3,
          side * width * .5,
          -scale,
          side * scale,
        )
        ..lineTo(scale * 2, 0)
        ..quadraticBezierTo(
          -length * .2,
          side * width * .1,
          -length * .86,
          side * width * .08,
        )
        ..close();
      canvas.drawPath(
        flame,
        Paint()
          ..shader = LinearGradient(
            colors: [
              _gold.withValues(alpha: 0),
              _gold.withValues(alpha: alpha * .9),
            ],
          ).createShader(rect),
      );
    }
    canvas.drawLine(
      Offset(-length * .67, 0),
      Offset(2 * scale, 0),
      Paint()
        ..strokeWidth = .85 * scale
        ..shader = LinearGradient(
          colors: [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: alpha * .9),
          ],
        ).createShader(rect),
    );
    _spark(canvas, Offset.zero, 4.8 * scale, color, alpha);
    canvas.save();
    canvas.rotate(rotation);
    final rock = Path()
      ..moveTo(-2.7 * scale, -.9 * scale)
      ..lineTo(-1.4 * scale, -2.5 * scale)
      ..lineTo(.7 * scale, -2.9 * scale)
      ..lineTo(2.8 * scale, -1.3 * scale)
      ..lineTo(3.1 * scale, .8 * scale)
      ..lineTo(1.3 * scale, 2.7 * scale)
      ..lineTo(-1.2 * scale, 2.3 * scale)
      ..lineTo(-2.9 * scale, .6 * scale)
      ..close();
    canvas.drawPath(
      rock,
      Paint()
        ..shader =
            LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF785248).withValues(alpha: alpha),
                Color(0xFF281D21).withValues(alpha: alpha),
                _violet.withValues(alpha: alpha),
              ],
              stops: const [0, .64, 1],
            ).createShader(
              Rect.fromCircle(center: Offset.zero, radius: scale * 3.2),
            ),
    );
    canvas.drawPath(
      rock,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .38 * scale
        ..color = _gold.withValues(alpha: alpha),
    );
    final cracks = Path()
      ..moveTo(-1.4 * scale, -2.5 * scale)
      ..lineTo(-.6 * scale, -.5 * scale)
      ..lineTo(.7 * scale, .1 * scale)
      ..lineTo(1.3 * scale, 2.7 * scale)
      ..moveTo(.7 * scale, .1 * scale)
      ..lineTo(2.8 * scale, -1.3 * scale)
      ..moveTo(-.6 * scale, -.5 * scale)
      ..lineTo(-2.9 * scale, .6 * scale);
    canvas.drawPath(
      cracks,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .42 * scale
        ..color = _violet.withValues(alpha: alpha),
    );
    canvas.drawCircle(
      Offset(-.7 * scale, -1.3 * scale),
      .5 * scale,
      Paint()..color = const Color(0xFF201B20).withValues(alpha: alpha),
    );
    canvas.restore();
  }

  void _spark(
    Canvas canvas,
    Offset point,
    double radius,
    Color color,
    double alpha,
  ) {
    if (radius <= 0 || alpha <= 0) return;
    final glow = radius * 2.8;
    final rect = Rect.fromCircle(center: point, radius: glow);
    canvas.drawCircle(
      point,
      glow,
      Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: alpha * .5),
            color.withValues(alpha: 0),
          ],
        ).createShader(rect),
    );
    canvas.drawCircle(
      point,
      radius * .55,
      Paint()..color = Colors.white.withValues(alpha: alpha * .95),
    );
  }

  @override
  bool shouldRepaint(_ShootingStarsPainter oldDelegate) =>
      oldDelegate.timeline != timeline;
}

class _ShootingStar {
  const _ShootingStar(
    this.delay,
    this.flight,
    this.from,
    this.to,
    this.weight,
    this.color,
  );

  final double delay;
  final double flight;
  final Offset from;
  final Offset to;
  final double weight;
  final Color color;
}
