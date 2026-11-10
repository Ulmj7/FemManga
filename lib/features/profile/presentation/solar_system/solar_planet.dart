import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Surface data shared by Solar King's orbiting planets and the profile frame.
/// Positions, orbit timing and layout belong to their respective decorations.
class SolarPlanet {
  const SolarPlanet(
    this.color, {
    this.stripes = const [],
    this.land,
    this.ringed = false,
    this.cratered = false,
  });

  final Color color;
  final List<Color> stripes;
  final Color? land;
  final bool ringed;
  final bool cratered;

  static const mercury = SolarPlanet(Color(0xFF9E9A94), cratered: true);
  static const venus = SolarPlanet(Color(0xFFE8C98A));
  static const earth = SolarPlanet(Color(0xFF2F6FD0), land: Color(0xFF4E9A45));
  static const mars = SolarPlanet(Color(0xFFC1502E), cratered: true);
  static const jupiter = SolarPlanet(
    Color(0xFFD9B48A),
    stripes: [Color(0xFFA8744F), Color(0xFFF1DEC0), Color(0xFFB5835A)],
  );
  static const saturn = SolarPlanet(
    Color(0xFFE3CD91),
    stripes: [Color(0xFFC5A96E), Color(0xFFF4E2B0), Color(0xFFB69B68)],
    ringed: true,
  );
  static const uranus = SolarPlanet(Color(0xFF8DDFDF));
  static const neptune = SolarPlanet(
    Color(0xFF3C64DC),
    stripes: [Color(0xFF688BF0), Color(0xFF294CBE)],
  );
}

/// The original avatar's sun-facing shading and split front/back Saturn rings.
/// [detailed] adds texture at the larger scale used by profile frame artwork.
void paintSolarPlanet(
  Canvas canvas,
  SolarPlanet planet,
  Offset position,
  double radius,
  Offset sun, {
  bool detailed = false,
  bool shaded = true,
}) {
  if (radius <= 0) return;
  final rect = Rect.fromCircle(center: position, radius: radius);
  final rings = Rect.fromCenter(
    center: position,
    width: radius * 4,
    height: radius * 1.3,
  );
  final ringPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = radius * .45
    ..color = const Color(0xCCD8C4A0);

  void ringHalf(double start) {
    canvas.drawArc(rings, start, math.pi, false, ringPaint);
    if (!detailed) return;
    for (var i = 0; i < 6; i++) {
      final factor = .82 + i * .065;
      canvas.drawArc(
        Rect.fromCenter(
          center: position,
          width: rings.width * factor,
          height: rings.height * factor,
        ),
        start,
        math.pi,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = radius * .025
          ..color = i.isEven
              ? const Color(0xBFFFF1CF)
              : const Color(0x887A6380),
      );
    }
  }

  if (planet.ringed) {
    canvas.save();
    canvas.translate(position.dx, position.dy);
    canvas.rotate(detailed ? -.30 : 0);
    canvas.translate(-position.dx, -position.dy);
    ringHalf(math.pi);
    canvas.restore();
  }
  canvas
    ..save()
    ..clipPath(Path()..addOval(rect))
    ..drawRect(rect, Paint()..color = planet.color);
  for (var i = 0; i < planet.stripes.length; i++) {
    canvas.drawRect(
      Rect.fromLTWH(
        rect.left,
        rect.top + radius * (.45 + i * .45),
        radius * 2,
        radius * .28,
      ),
      Paint()..color = planet.stripes[i],
    );
  }
  if (planet.land case final land?) {
    final paint = Paint()..color = land;
    canvas
      ..drawOval(
        Rect.fromLTWH(
          position.dx - radius * .7,
          position.dy - radius * .6,
          radius,
          radius * .8,
        ),
        paint,
      )
      ..drawOval(
        Rect.fromLTWH(
          position.dx + radius * .1,
          position.dy,
          radius * .7,
          radius * .9,
        ),
        paint,
      );
  }
  if (detailed) {
    final grain = Paint();
    // Fixed seed: stable on rebuilds, no texture assets or unbounded cache.
    final random = math.Random(planet.color.toARGB32());
    for (var i = 0; i < 90; i++) {
      final point =
          position +
          Offset(
            (random.nextDouble() * 2 - 1) * radius,
            (random.nextDouble() * 2 - 1) * radius,
          );
      grain.color = (i.isEven ? Colors.white : Colors.black).withValues(
        alpha: .06 + random.nextDouble() * .10,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: point,
          width: radius * (.08 + random.nextDouble() * .24),
          height: radius * (planet.cratered ? .12 : .04),
        ),
        grain,
      );
    }
    if (planet == SolarPlanet.jupiter) {
      canvas.drawOval(
        Rect.fromCenter(
          center: position + Offset(radius * .28, radius * .32),
          width: radius * .55,
          height: radius * .25,
        ),
        Paint()..color = const Color(0xFFC16E4F),
      );
    }
    if (planet.land != null) {
      canvas.drawArc(
        rect.deflate(radius * .28),
        -.9,
        2.2,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = radius * .09
          ..color = const Color(0xAADDFAFF),
      );
    }
  }
  if (shaded) paintSolarPlanetShadow(canvas, position, radius, sun);
  canvas.restore();
  if (detailed) {
    canvas.drawCircle(
      position,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius * .035
        ..color = planet.color.withValues(alpha: .45),
    );
  }
  if (planet.ringed) {
    canvas.save();
    canvas.translate(position.dx, position.dy);
    canvas.rotate(detailed ? -.30 : 0);
    canvas.translate(-position.dx, -position.dy);
    ringHalf(0);
    canvas.restore();
  }
}

/// Separate lighting lets an orbit reuse its recorded surface while the sun's
/// direction changes. The avatar uses this same shading inside its body clip.
void paintSolarPlanetShadow(
  Canvas canvas,
  Offset position,
  double radius,
  Offset sun,
) {
  final toSun = sun - position;
  final light = toSun.distance == 0
      ? const Offset(-.7, -.7)
      : toSun / toSun.distance;
  final rect = Rect.fromCircle(center: position, radius: radius);
  canvas.drawCircle(
    position,
    radius,
    Paint()
      ..shader = RadialGradient(
        center: Alignment(light.dx * .6, light.dy * .6),
        radius: 1.1,
        colors: const [Color(0x55FFFFFF), Color(0x00000000), Color(0xC0000000)],
        stops: const [0, .45, 1],
      ).createShader(rect),
  );
}
