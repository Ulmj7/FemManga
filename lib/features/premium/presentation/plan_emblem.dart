import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// The plans grow like the moon ("сар" means both moon and month in
/// Mongolian): a crescent, a half moon, a full moon, and the sun for a year.
enum PlanPhase { crescent, half, full, sun }

PlanPhase? planPhase(String planId) => switch (planId) {
  'crescent' => PlanPhase.crescent,
  'half-moon' => PlanPhase.half,
  'full-moon' => PlanPhase.full,
  'golden-sun' => PlanPhase.sun,
  _ => null,
};

class PlanEmblem extends StatelessWidget {
  const PlanEmblem({super.key, required this.planId, this.size = 56});

  final String planId;
  final double size;

  @override
  Widget build(BuildContext context) {
    final phase = planPhase(planId);
    return SizedBox.square(
      dimension: size,
      child: phase == null
          ? Icon(
              Icons.workspace_premium,
              color: AppColors.gold,
              size: size * .7,
            )
          : CustomPaint(painter: _EmblemPainter(phase)),
    );
  }
}

class _EmblemPainter extends CustomPainter {
  const _EmblemPainter(this.phase);

  final PlanPhase phase;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final half = size.shortestSide / 2;
    final radius = half * (phase == PlanPhase.sun ? .5 : .72);
    final disc = Rect.fromCircle(center: center, radius: radius);

    // A soft glow that gets stronger as the plan grows.
    final glow = switch (phase) {
      PlanPhase.crescent => .18,
      PlanPhase.half => .26,
      PlanPhase.full => .36,
      PlanPhase.sun => .5,
    };
    canvas.drawCircle(
      center,
      half,
      Paint()
        ..shader = RadialGradient(
          colors: [
            AppColors.gold.withValues(alpha: glow),
            AppColors.gold.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: half)),
    );

    final lit = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [AppColors.goldLight, AppColors.gold, AppColors.goldShadow],
      ).createShader(disc);
    final shadow = Paint()..color = AppColors.raised;
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1, half * .04)
      ..color = AppColors.goldLight.withValues(alpha: .45);

    switch (phase) {
      case PlanPhase.crescent:
        canvas.drawCircle(center, radius, shadow);
        canvas.drawPath(
          Path.combine(
            PathOperation.difference,
            Path()..addOval(disc),
            Path()..addOval(disc.shift(Offset(radius * .5, -radius * .18))),
          ),
          lit,
        );
      case PlanPhase.half:
        canvas.drawCircle(center, radius, shadow);
        canvas.save();
        canvas.clipRect(
          Rect.fromLTRB(disc.left, disc.top, center.dx, disc.bottom),
        );
        canvas.drawCircle(center, radius, lit);
        canvas.restore();
      case PlanPhase.full:
        canvas.drawCircle(center, radius, lit);
        final crater = Paint()
          ..color = AppColors.goldShadow.withValues(alpha: .35);
        for (final (dx, dy, r) in const [
          (-.32, -.22, .16),
          (.28, .1, .2),
          (-.08, .4, .11),
        ]) {
          canvas.drawCircle(
            center + Offset(dx * radius, dy * radius),
            r * radius,
            crater,
          );
        }
      case PlanPhase.sun:
        const rays = 12;
        for (var index = 0; index < rays; index++) {
          final angle = index * 2 * math.pi / rays;
          final direction = Offset(math.cos(angle), math.sin(angle));
          final side = Offset(-direction.dy, direction.dx) * radius * .16;
          final base = center + direction * radius * 1.22;
          final tip = center + direction * radius * (index.isEven ? 1.9 : 1.62);
          canvas.drawPath(
            Path()
              ..moveTo(base.dx + side.dx, base.dy + side.dy)
              ..lineTo(tip.dx, tip.dy)
              ..lineTo(base.dx - side.dx, base.dy - side.dy)
              ..close(),
            lit,
          );
        }
        canvas.drawCircle(center, radius, lit);
    }
    canvas.drawCircle(center, radius, rim);
  }

  @override
  bool shouldRepaint(_EmblemPainter oldDelegate) => oldDelegate.phase != phase;
}
