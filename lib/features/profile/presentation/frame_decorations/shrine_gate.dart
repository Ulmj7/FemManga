import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Palette and paint helpers for the shrine art, shared by the shrine frame
/// and the effect animations that show the same gate.
abstract final class Shrine {
  static const shu = Color(0xFFE5472B);
  static const shuLight = Color(0xFFF2694A);
  static const shuDark = Color(0xFFB02A1C);
  static const shuDeep = Color(0xFF7E1D14);
  static const lacquer = Color(0xFF1A1514);
  static const lacquerLight = Color(0xFF3B312D);
  static const stoneLight = Color(0xFFA9B1BF);
  static const stone = Color(0xFF7C8596);
  static const stoneDark = Color(0xFF4A5263);
  static const stoneDeep = Color(0xFF2E3441);
  static const paper = Color(0xFFF7F3EA);
  static const rope = Color(0xFFD9C79A);
  static const ropeDark = Color(0xFF9C8654);
  static const glow = Color(0xFFFFB347);
  static const glowCore = Color(0xFFFFE2A6);
  static const petal = Color(0xFFFFC9D9);

  static Paint fill(Color color) => Paint()..color = color;

  static Paint stroke(Color color, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = color;

  static Paint vertical(Rect rect, List<Color> colors, [List<double>? stops]) =>
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
          stops: stops,
        ).createShader(rect);

  static Paint horizontal(
    Rect rect,
    List<Color> colors, [
    List<double>? stops,
  ]) => Paint()
    ..shader = LinearGradient(colors: colors, stops: stops).createShader(rect);
}

/// A closed band between `top(x)` and `top(x) + thick(x)` over [from]..[to].
Path shrineBand(
  double from,
  double to,
  double Function(double x) top,
  double Function(double x) thick,
) {
  const steps = 28;
  final xs = [for (var i = 0; i <= steps; i++) from + (to - from) * i / steps];
  final path = Path()..moveTo(xs.first, top(xs.first));
  for (final x in xs.skip(1)) {
    path.lineTo(x, top(x));
  }
  for (final x in xs.reversed) {
    path.lineTo(x, top(x) + thick(x));
  }
  return path..close();
}

/// An open polyline along `y(x)` over [from]..[to].
Path shrineLine(double from, double to, double Function(double x) y) {
  const steps = 28;
  final path = Path()..moveTo(from, y(from));
  for (var i = 1; i <= steps; i++) {
    final x = from + (to - from) * i / steps;
    path.lineTo(x, y(x));
  }
  return path;
}

/// A torii gate drawn into [size]: two pillars on black bases, the straight
/// nuki, a plaque between the beams, and the upswept kasagi over a shimaki.
/// Horizontals follow the width; verticals hang from the top edge or stand on
/// the ground at the bottom.
///
/// The parts are painted separately, back to front — [paintPillars],
/// [paintNuki], [paintPlaque], [paintBeams] — so a caller can clip or move
/// them on their own, as the effect animations do while the gate assembles.
class ShrineGate {
  const ShrineGate(this.size);

  static const _pillarWidth = 14.0;
  static const _pillarEdge = 8.0;
  static const _groundHeight = 16.0;
  static const nukiTop = 58.0;
  static const nukiBottom = 71.0;

  final Size size;

  double get w => size.width;
  double get h => size.height;
  double get ground => h - _groundHeight;

  Rect get leftPillar =>
      Rect.fromLTRB(_pillarEdge, 10, _pillarEdge + _pillarWidth, ground);
  Rect get rightPillar => Rect.fromLTRB(
    w - _pillarEdge - _pillarWidth,
    10,
    w - _pillarEdge,
    ground,
  );

  /// Kasagi: tips at y 3 curving down to y 13 mid-span; 12 thick at the tips,
  /// 17 mid-span.
  double kasagiTop(double x) {
    final u = (x - 1) / (w - 2);
    return 3 + 40 * u * (1 - u);
  }

  double kasagiThick(double x) {
    final u = (x - 1) / (w - 2);
    return 12 + 20 * u * (1 - u);
  }

  /// Both pillars with their bases: lacquered shafts, black bases with a gold
  /// band, stone plinths.
  void paintPillars(Canvas canvas) {
    for (final pillar in [leftPillar, rightPillar]) {
      _pillar(canvas, pillar);
      _base(canvas, pillar.center.dx);
    }
  }

  /// Lacquered shaft: lit on the left of centre, deep on the right.
  void _pillar(Canvas canvas, Rect r) {
    canvas
      ..drawRect(
        r,
        Shrine.horizontal(
          r,
          const [Shrine.shuDark, Shrine.shuLight, Shrine.shu, Shrine.shuDeep],
          const [0, .3, .65, 1],
        ),
      )
      ..drawRect(
        Rect.fromLTWH(r.left + 3.6, r.top, 1.4, r.height),
        Shrine.fill(Colors.white.withValues(alpha: .16)),
      );
  }

  /// Black lacquered base with a gold band, on a stone plinth.
  void _base(Canvas canvas, double cx) {
    final plinth = Rect.fromLTRB(cx - 13, ground - 12, cx + 13, ground);
    final base = RRect.fromLTRBAndCorners(
      cx - 10,
      ground - 44,
      cx + 10,
      ground - 12,
      topLeft: const Radius.circular(5),
      topRight: const Radius.circular(5),
    );
    canvas
      ..drawRect(
        plinth,
        Shrine.vertical(plinth, const [
          Shrine.stoneLight,
          Shrine.stone,
          Shrine.stoneDark,
        ]),
      )
      ..drawRRect(
        base,
        Shrine.horizontal(
          base.outerRect,
          const [Shrine.lacquer, Shrine.lacquerLight, Shrine.lacquer],
          const [0, .3, 1],
        ),
      )
      ..drawRect(
        Rect.fromLTWH(cx - 10, ground - 41, 20, 2.2),
        Shrine.fill(AppColors.gold),
      );
  }

  /// The straight tie beam, with gilded fittings where it passes the pillars.
  void paintNuki(Canvas canvas) {
    final beam = Rect.fromLTRB(3, nukiTop, w - 3, nukiBottom);
    final shade = Rect.fromLTRB(
      leftPillar.right,
      beam.bottom,
      rightPillar.left,
      beam.bottom + 6,
    );
    canvas
      ..drawRect(
        shade,
        Shrine.vertical(shade, [
          Colors.black.withValues(alpha: .35),
          Colors.transparent,
        ]),
      )
      ..drawRect(
        beam,
        Shrine.vertical(beam, const [
          Shrine.shuLight,
          Shrine.shu,
          Shrine.shuDark,
        ]),
      )
      ..drawRect(
        Rect.fromLTWH(beam.left, beam.top, beam.width, 1.2),
        Shrine.fill(Colors.white.withValues(alpha: .22)),
      );
    for (final pillar in [leftPillar, rightPillar]) {
      final centre = Offset(pillar.center.dx, 64.5);
      final plate = RRect.fromRectAndRadius(
        Rect.fromCenter(center: centre, width: 17, height: 19),
        const Radius.circular(2.5),
      );
      canvas
        ..drawRRect(
          plate,
          Shrine.vertical(
            plate.outerRect,
            const [Color(0xFFF7E3A1), AppColors.gold, AppColors.goldShadow],
            const [0, .45, 1],
          ),
        )
        ..drawRRect(
          plate.deflate(2),
          Shrine.stroke(AppColors.goldLight.withValues(alpha: .75), .7),
        )
        ..drawRRect(plate, Shrine.stroke(Shrine.shuDeep, .8))
        ..drawCircle(centre, 2.2, Shrine.fill(Shrine.shuDeep));
    }
  }

  /// Gakuzuka strut between the beams, carrying a gold-edged plaque.
  void paintPlaque(Canvas canvas) {
    final cx = w / 2;
    final strut = Rect.fromLTRB(cx - 19, 36, cx + 19, nukiTop + 1);
    final plate = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx, 48), width: 28, height: 17),
      const Radius.circular(1.5),
    );
    canvas
      ..drawRect(
        strut,
        Shrine.horizontal(strut, const [
          Shrine.shuDark,
          Shrine.shu,
          Shrine.shuDeep,
        ]),
      )
      ..drawRRect(plate, Shrine.fill(Shrine.lacquer))
      ..drawRRect(plate.deflate(1.4), Shrine.stroke(AppColors.gold, 1))
      ..drawCircle(Offset(cx, 48), 3, Shrine.fill(Shrine.shuLight))
      ..drawCircle(Offset(cx, 48), 3, Shrine.stroke(AppColors.goldLight, .6));
  }

  /// Shimaki under the kasagi; the kasagi is black lacquer with the vermilion
  /// body set inside it, so a black cap shows on top and at the tips.
  void paintBeams(Canvas canvas) {
    double kasagiBottom(double x) => kasagiTop(x) + kasagiThick(x);
    final shimaki = shrineBand(16, w - 16, kasagiBottom, (_) => 8);
    final cap = shrineBand(1, w - 1, kasagiTop, kasagiThick);
    final body = shrineBand(
      5,
      w - 5,
      (x) => kasagiTop(x) + 5,
      (x) => kasagiThick(x) - 5.5,
    );
    canvas
      ..drawPath(shimaki, Shrine.fill(Shrine.shu))
      ..drawPath(
        shrineLine(16, w - 16, (x) => kasagiBottom(x) + .6),
        Shrine.stroke(Shrine.shuDeep, 1.2),
      )
      ..drawPath(
        shrineLine(16, w - 16, (x) => kasagiBottom(x) + 6.6),
        Shrine.stroke(Shrine.shuDark, 2),
      )
      ..drawPath(cap, Shrine.fill(Shrine.lacquer))
      ..drawPath(body, Shrine.fill(Shrine.shu))
      ..drawPath(
        shrineLine(7, w - 7, (x) => kasagiTop(x) + 6.6),
        Shrine.stroke(Shrine.shuLight, 1.6),
      )
      ..drawPath(
        shrineLine(7, w - 7, (x) => kasagiBottom(x) - 2.4),
        Shrine.stroke(Shrine.shuDark, 2.4),
      );
  }
}
