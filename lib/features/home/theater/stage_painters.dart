import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../core/app_theme.dart';

const _gold = [
  AppColors.goldShadow,
  AppColors.gold,
  AppColors.goldLight,
  AppColors.gold,
  AppColors.goldShadow,
];

/// Soft floor contact, drawn separately from the rotating poster surface.
class TheaterGroundShadowPainter extends CustomPainter {
  const TheaterGroundShadowPainter({
    required this.anchor,
    required this.projectedWidth,
    required this.castLength,
  });

  final Offset anchor;
  final double projectedWidth, castLength;

  @override
  void paint(Canvas canvas, Size size) {
    if (projectedWidth <= 0 || castLength <= 0) return;
    final startWidth = projectedWidth * .55;
    final endWidth = projectedWidth * .75;
    final endY = anchor.dy + castLength;
    final cast = Path()
      ..moveTo(anchor.dx - startWidth / 2, anchor.dy)
      ..quadraticBezierTo(
        anchor.dx - endWidth / 2,
        endY - castLength * .15,
        anchor.dx - endWidth / 2,
        endY,
      )
      ..quadraticBezierTo(anchor.dx, endY + 3, anchor.dx + endWidth / 2, endY)
      ..quadraticBezierTo(
        anchor.dx + endWidth / 2,
        endY - castLength * .15,
        anchor.dx + startWidth / 2,
        anchor.dy,
      )
      ..close();
    canvas.drawPath(
      cast,
      Paint()
        ..shader =
            const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x2E000000), Color(0x12000000), Color(0x00000000)],
              stops: [0, .45, 1],
            ).createShader(
              Rect.fromLTWH(
                anchor.dx - endWidth / 2,
                anchor.dy,
                endWidth,
                castLength,
              ),
            )
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
    canvas.drawOval(
      Rect.fromCenter(center: anchor, width: projectedWidth * .72, height: 8),
      Paint()
        ..color = const Color(0x22000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
    canvas.drawOval(
      Rect.fromCenter(center: anchor, width: startWidth, height: 3),
      Paint()
        ..color = const Color(0x30000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
  }

  @override
  bool shouldRepaint(TheaterGroundShadowPainter oldDelegate) =>
      oldDelegate.anchor != anchor ||
      oldDelegate.projectedWidth != projectedWidth ||
      oldDelegate.castLength != castLength;
}

class StageBackdropPainter extends CustomPainter {
  const StageBackdropPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final wall = Rect.fromLTWH(0, 0, w, h * .76);
    final stripe = w >= 1024
        ? 56.0
        : w >= 768
        ? 48.0
        : 34.0;
    canvas.drawRect(Offset.zero & size, Paint()..color = AppColors.background);
    for (var i = 0; i * stripe < w; i++) {
      canvas.drawRect(
        Rect.fromLTWH(i * stripe, 0, stripe, wall.height),
        Paint()
          ..color = i.isEven
              ? const Color(0xFF57231D)
              : const Color(0xFF74332A),
      );
    }
    canvas.drawRect(
      wall,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x59000000), Colors.transparent, Color(0xA6000000)],
          stops: [0, .3, .96],
        ).createShader(wall),
    );
    _drawEllipticalGradient(
      canvas,
      clip: wall,
      ellipse: Rect.fromCenter(
        center: Offset(w * .5, wall.height * .3),
        width: w * 2.4,
        height: wall.height * 1.8,
      ),
      colors: const [Colors.transparent, Color(0x8C000000)],
      stops: const [.4, 1],
    );
    _drawEllipticalGradient(
      canvas,
      clip: wall,
      ellipse: Rect.fromCenter(
        center: Offset(w * .5, 0),
        width: w * 1.7,
        height: wall.height * 2.4,
      ),
      colors: const [Color(0x73FFEECD), Color(0x24FFEECD), Colors.transparent],
      stops: const [0, .45, .72],
    );
    for (double x = 0; x < w; x += 30) {
      final streak = Rect.fromLTWH(x, 0, 2, wall.height);
      canvas.drawRect(
        streak,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x17FFF6E1), Colors.transparent],
          ).createShader(streak),
      );
    }
    final random = math.Random(41);
    final grain = Paint()..color = Colors.white.withValues(alpha: .035);
    for (var i = 0; i < 1500; i++) {
      canvas.drawCircle(
        Offset(random.nextDouble() * w, random.nextDouble() * wall.height),
        .45,
        grain,
      );
    }
    final floor = Rect.fromLTWH(0, h * .7, w, h * .3);
    canvas.drawRect(floor, Paint()..color = const Color(0xFFB2A086));
    final sourceLeft = -w * .3;
    final sourceRight = w * 1.3;
    final sourceHeight = floor.height * 3.4;
    final rotation = 54 * math.pi / 180;
    Offset project(double x, double y) {
      final perspective = 1 - math.sin(rotation) * y / 700;
      return Offset(
        w * .5 + (x - w * .5) / perspective,
        floor.top + math.cos(rotation) * y / perspective,
      );
    }

    void board(double x, double width, Color color) {
      final right = math.min(sourceRight, x + width);
      if (right <= x) return;
      final topLeft = project(x, 0);
      final topRight = project(right, 0);
      final bottomRight = project(right, sourceHeight);
      final bottomLeft = project(x, sourceHeight);
      canvas.drawPath(
        Path()
          ..moveTo(topLeft.dx, topLeft.dy)
          ..lineTo(topRight.dx, topRight.dy)
          ..lineTo(bottomRight.dx, bottomRight.dy)
          ..lineTo(bottomLeft.dx, bottomLeft.dy)
          ..close(),
        Paint()..color = color,
      );
    }

    canvas.save();
    canvas.clipRect(floor);
    for (double x = sourceLeft; x < sourceRight; x += 172) {
      board(x, 84, const Color(0xFFB2A086));
      board(x + 84, 4, const Color(0xFFA08E74));
      board(x + 88, 80, const Color(0xFFBFAE93));
      board(x + 168, 4, const Color(0xFF8F7D63));
    }
    canvas.restore();
    final sourceFloor = Rect.fromLTWH(-w * .8, 0, w * 1.6, sourceHeight);
    final floorPerspective = Matrix4.identity()
      ..setEntry(1, 1, math.cos(rotation))
      ..setEntry(3, 1, -math.sin(rotation) / 700);
    canvas.save();
    canvas.clipRect(floor);
    canvas.translate(w * .5, floor.top);
    canvas.transform(floorPerspective.storage);
    canvas.drawRect(
      sourceFloor,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x73000000), Color(0x1A000000), Colors.transparent],
          stops: [0, .3, .55],
        ).createShader(sourceFloor),
    );
    canvas.restore();
    canvas.drawRect(
      floor,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x29FFF4DC), Colors.transparent],
          stops: [0, .6],
        ).createShader(floor),
    );
    final pool = Rect.fromLTWH(w * .13, h * .712, w * .74, h * .234);
    _drawEllipticalGradient(
      canvas,
      clip: floor,
      ellipse: Rect.fromCenter(
        center: Offset(pool.center.dx, pool.top + pool.height * .4),
        width: pool.width,
        height: pool.height * 1.1,
      ),
      colors: const [Color(0x6BFFE8B4), Color(0x24FFE8B4), Colors.transparent],
      stops: const [0, .55, .75],
    );
  }

  @override
  bool shouldRepaint(StageBackdropPainter oldDelegate) => false;
}

void _drawEllipticalGradient(
  Canvas canvas, {
  required Rect clip,
  required Rect ellipse,
  required List<Color> colors,
  required List<double> stops,
}) {
  canvas.save();
  canvas.clipRect(clip);
  canvas.translate(ellipse.center.dx, ellipse.center.dy);
  canvas.scale(ellipse.width / 2, ellipse.height / 2);
  canvas.drawPaint(
    Paint()
      ..shader = RadialGradient(
        colors: colors,
        stops: stops,
      ).createShader(const Rect.fromLTWH(-1, -1, 2, 2)),
  );
  canvas.restore();
}

class SpotlightPainter extends CustomPainter {
  const SpotlightPainter({this.stageTopInset = 80});

  final double stageTopInset;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final cone = Rect.fromLTWH(w * .19, 0, w * .62, h * .84);
    canvas.drawPath(
      Path()
        ..moveTo(cone.left + cone.width * .46, 0)
        ..lineTo(cone.left + cone.width * .54, 0)
        ..lineTo(cone.left + cone.width * .94, cone.bottom)
        ..lineTo(cone.left + cone.width * .06, cone.bottom)
        ..close(),
      Paint()
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, w < 768 ? 8 : 14)
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0x8CFFEEC4),
            Color(0x47FFEEC4),
            Color(0x14FFEEC4),
            Colors.transparent,
          ],
          stops: [0, .3, .7, .96],
        ).createShader(cone),
    );
    final source = Rect.fromLTWH(w * .37, -h * .04, w * .26, h * .14);
    canvas.drawOval(
      source,
      Paint()
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6)
        ..shader = const RadialGradient(
          colors: [Color(0xCCFFF4D6), Colors.transparent],
        ).createShader(source),
    );
    final leak = Rect.fromLTWH(
      w * .2,
      stageTopInset + h * .08,
      w * .6,
      h * .12,
    );
    canvas.saveLayer(
      leak.inflate(30),
      Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
    );
    _drawEllipticalGradient(
      canvas,
      clip: leak.inflate(30),
      ellipse: leak,
      colors: const [Color(0x80FFF0C8), Color(0x26FFF0C8), Colors.transparent],
      stops: const [0, .55, .8],
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(SpotlightPainter oldDelegate) =>
      oldDelegate.stageTopInset != stageTopInset;
}

class CurtainPainter extends CustomPainter {
  const CurtainPainter({required this.right});
  final bool right;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.save();
    canvas.clipRect(rect);
    canvas.drawRect(rect, Paint()..color = const Color(0xFF4A0D10));
    for (double x = 0; x < size.width; x += 78) {
      canvas.drawRect(
        Rect.fromLTWH(x + 22, 0, 22, size.height),
        Paint()..color = const Color(0xFF7E1B20),
      );
      canvas.drawRect(
        Rect.fromLTWH(x + 44, 0, 34, size.height),
        Paint()..color = const Color(0xFF5C1216),
      );
    }
    canvas.save();
    canvas.clipRect(rect);
    for (double x = 0; x < size.width; x += 58) {
      canvas.drawRect(
        Rect.fromLTWH(x, 0, 6, size.height),
        Paint()..color = const Color(0x59000000),
      );
      canvas.drawRect(
        Rect.fromLTWH(x + 26, 0, 8, size.height),
        Paint()..color = const Color(0x1AFFFFFF),
      );
    }
    canvas.restore();
    final innerShadow = Rect.fromLTWH(
      right ? 0 : size.width - 78,
      0,
      78,
      size.height,
    );
    canvas.drawRect(
      innerShadow,
      Paint()
        ..shader = LinearGradient(
          begin: right ? Alignment.centerLeft : Alignment.centerRight,
          end: right ? Alignment.centerRight : Alignment.centerLeft,
          colors: const [
            Color(0xD9000000),
            Color(0x73000000),
            Colors.transparent,
          ],
          stops: const [0, .44, 1],
        ).createShader(innerShadow),
    );
    final outerShadow = Rect.fromLTWH(
      right ? size.width - 30 : 0,
      0,
      30,
      size.height,
    );
    canvas.drawRect(
      outerShadow,
      Paint()
        ..shader = LinearGradient(
          begin: right ? Alignment.centerRight : Alignment.centerLeft,
          end: right ? Alignment.centerLeft : Alignment.centerRight,
          colors: const [Color(0x73000000), Colors.transparent],
        ).createShader(outerShadow),
    );
    final random = math.Random(right ? 29 : 17);
    for (var i = 0; i < 1800; i++) {
      canvas.drawCircle(
        Offset(
          random.nextDouble() * size.width,
          random.nextDouble() * size.height,
        ),
        .4,
        Paint()..color = Colors.white.withValues(alpha: .18),
      );
    }
    final braid = Rect.fromLTWH(right ? 0 : size.width - 6, 0, 6, size.height);
    canvas.drawRect(
      braid,
      Paint()..shader = const LinearGradient(colors: _gold).createShader(braid),
    );
    for (double y = 0; y < size.height; y += 4) {
      canvas.drawLine(
        Offset(braid.left, y),
        Offset(braid.right, y + 3),
        Paint()
          ..color = AppColors.goldShadow
          ..strokeWidth = .7,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(CurtainPainter oldDelegate) => right != oldDelegate.right;
}

class ValancePainter extends CustomPainter {
  const ValancePainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 1440, size.height / 190);
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(1440, 0)
      ..lineTo(1440, 60)
      ..cubicTo(1350, 160, 1170, 160, 1080, 70)
      ..cubicTo(990, 165, 810, 165, 720, 70)
      ..cubicTo(630, 165, 450, 165, 360, 70)
      ..cubicTo(270, 160, 90, 160, 0, 60)
      ..close();
    canvas.drawShadow(path, Colors.black, 12, false);
    canvas.drawPath(
      path,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF8C2126), Color(0xFF6B151A), Color(0xFF3C0A0D)],
          stops: [0, .45, 1],
        ).createShader(const Rect.fromLTWH(0, 0, 1440, 150)),
    );
    canvas.save();
    canvas.clipPath(path);
    for (var i = 0; i < 4; i++) {
      final x = i * 360.0;
      final foldPaint = Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0x29FF8273);
      canvas.drawPath(
        Path()
          ..moveTo(x + 40, 12)
          ..cubicTo(x + 110, 105, x + 250, 115, x + 320, 45),
        foldPaint..strokeWidth = 9,
      );
      canvas.drawPath(
        Path()
          ..moveTo(x + 80, 8)
          ..cubicTo(x + 140, 80, x + 220, 88, x + 280, 30),
        foldPaint..strokeWidth = 6,
      );
      canvas.drawPath(
        Path()
          ..moveTo(x + 20, 20)
          ..cubicTo(x + 100, 130, x + 260, 140, x + 340, 55),
        foldPaint..strokeWidth = 5,
      );
    }
    canvas.restore();
    final braid = Path()
      ..moveTo(0, 60)
      ..cubicTo(90, 160, 270, 160, 360, 70)
      ..cubicTo(450, 165, 630, 165, 720, 70)
      ..cubicTo(810, 165, 990, 165, 1080, 70)
      ..cubicTo(1170, 160, 1350, 160, 1440, 60);
    canvas.drawPath(
      braid,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..shader = const LinearGradient(
          colors: [Color(0xFF8A6A30), Color(0xFFF0D9A0), Color(0xFF8A6A30)],
        ).createShader(const Rect.fromLTWH(0, 60, 1440, 100)),
    );
    final fringePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..color = const Color(0xCCC5A059);
    for (final metric in braid.shift(const Offset(0, 8)).computeMetrics()) {
      for (double d = 0; d < metric.length; d += 7) {
        canvas.drawPath(
          metric.extractPath(d, math.min(d + 2, metric.length)),
          fringePaint,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(ValancePainter oldDelegate) => false;
}

class ProsceniumPainter extends CustomPainter {
  const ProsceniumPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final a = w >= 1024
        ? 26.0
        : w >= 768
        ? 20.0
        : 10.0;
    final beam = Rect.fromLTWH(0, 0, w, a);
    final base = Rect.fromLTWH(0, h - a * .75, w, a * .75);
    final frame = Path()
      ..addRect(beam)
      ..addRect(Rect.fromLTWH(0, 0, a, h))
      ..addRect(Rect.fromLTWH(w - a, 0, a, h))
      ..addRect(base);
    canvas.drawPath(
      frame,
      Paint()
        ..color = AppColors.gold.withValues(alpha: .35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 20),
    );
    canvas.drawRect(
      beam,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.goldLight, AppColors.gold, AppColors.goldShadow],
          stops: [0, .4, 1],
        ).createShader(beam),
    );
    for (final x in [0.0, w - a]) {
      final column = Rect.fromLTWH(x, 0, a, h);
      canvas.drawRect(
        column,
        Paint()
          ..shader = const LinearGradient(
            colors: _gold,
            stops: [0, .3, .55, .75, 1],
          ).createShader(column),
      );
      for (double y = a; y < h; y += 8) {
        canvas.drawRect(
          Rect.fromLTWH(x, y, a, 2),
          Paint()..color = const Color(0x26000000),
        );
      }
    }
    canvas.drawRect(
      base,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFE6CD92), AppColors.gold, Color(0xFF6B5226)],
          stops: [0, .4, 1],
        ).createShader(base),
    );
    for (final right in [false, true]) {
      canvas.save();
      if (right) {
        canvas.translate(w, 0);
        canvas.scale(-1, 1);
      }
      final corner = Path()
        ..moveTo(a * .5, a * 4)
        ..lineTo(a * .5, a * 3)
        ..arcToPoint(Offset(a * 3, a * .5), radius: Radius.circular(a * 2.5))
        ..lineTo(a * 4, a * .5);
      canvas.drawPath(
        corner,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = a
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.goldLight, AppColors.gold, AppColors.goldShadow],
          ).createShader(Rect.fromLTWH(0, 0, a * 4, a * 4)),
      );
      canvas.drawPath(
        corner,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = AppColors.goldLight.withValues(alpha: .7),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(ProsceniumPainter oldDelegate) => false;
}
