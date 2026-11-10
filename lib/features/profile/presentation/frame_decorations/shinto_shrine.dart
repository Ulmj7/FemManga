import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import 'shrine_gate.dart';

// Shinto shrine frame: a vermilion torii gate around the whole profile, after
// the Fushimi Inari gates. Top: an upswept, black-capped kasagi over a
// shimaki, a straight nuki with gold fittings, a small plaque between the
// beams, a shimenawa with paper shide and two paper lanterns. Bottom: black
// pillar bases on stone plinths, stone steps and two stone lanterns.
//
// `ShrineStill` draws all of that once. `ShrineMotion` adds the shide's
// sway, the lanterns' glow and drifting sakura petals; every loop is periodic
// in the 4s cycle, so the wrap is seamless. It rests at .18 for reduced
// motion.

/// Where everything sits, shared by both layers so they always agree.
/// Horizontals follow the width; verticals hang from the top edge or stand on
/// the ground at the bottom.
class _ShrineLayout extends ShrineGate {
  const _ShrineLayout(super.size);

  /// Room the gate keeps around the profile.
  static const insets = EdgeInsets.fromLTRB(22, 84, 22, 84);

  /// Shimenawa: hangs from the nuki between the two paper lanterns, 8 deep.
  double get ropeLeft => 60;
  double get ropeSpan => w - 120;
  double ropeY(double x) {
    final u = (x - ropeLeft) / ropeSpan;
    return 73 + 32 * u * (1 - u);
  }

  Offset paperLantern(bool right) => Offset(right ? w - 46 : 46, 91);

  /// Foot of a stone lantern, standing on the ground.
  Offset stoneLantern(bool right) => Offset(right ? w - 68 : 68, ground);

  Rect stoneWindow(bool right) {
    final foot = stoneLantern(right);
    return Rect.fromLTWH(foot.dx - 3, foot.dy - 37, 6, 7);
  }

  /// Widest step; kept clear of the stone lanterns on narrow screens.
  double get stepsWidth =>
      math.min(w * .5, w - 176).clamp(96.0, 260.0).toDouble();
}

/// Everything that holds still, painted once.
class ShrineStill extends CustomPainter {
  const ShrineStill();

  @override
  void paint(Canvas canvas, Size size) {
    final g = _ShrineLayout(size);
    _fades(canvas, g);
    _ground(canvas, g);
    g.paintPillars(canvas);
    _steps(canvas, g);
    for (final right in const [false, true]) {
      _stoneLantern(canvas, g, right);
    }
    g.paintNuki(canvas);
    g.paintPlaque(canvas);
    g.paintBeams(canvas);
    _rope(canvas, g);
    for (final right in const [false, true]) {
      _paperLantern(canvas, g, right);
    }
  }

  /// Content that scrolls up to the gate fades into the page instead of
  /// ending in a hard cut; the top one doubles as the gate's shadow.
  void _fades(Canvas canvas, _ShrineLayout g) {
    const bg = AppColors.background;
    final top = Rect.fromLTWH(0, _ShrineLayout.insets.top, g.w, 14);
    final bottom = Rect.fromLTRB(
      0,
      g.h - _ShrineLayout.insets.bottom - 18,
      g.w,
      g.h - _ShrineLayout.insets.bottom,
    );
    canvas
      ..drawRect(
        top,
        Shrine.vertical(top, [
          bg.withValues(alpha: .8),
          bg.withValues(alpha: 0),
        ]),
      )
      ..drawRect(
        bottom,
        Shrine.vertical(bottom, [bg.withValues(alpha: 0), bg]),
      );
  }

  void _ground(Canvas canvas, _ShrineLayout g) {
    final rect = Rect.fromLTRB(0, g.ground, g.w, g.h);
    canvas
      ..drawRect(
        rect,
        Shrine.vertical(rect, const [Shrine.stone, Shrine.stoneDeep]),
      )
      ..drawRect(
        Rect.fromLTWH(0, g.ground, g.w, 1.2),
        Shrine.fill(Shrine.stoneLight.withValues(alpha: .55)),
      );
  }

  void _steps(Canvas canvas, _ShrineLayout g) {
    final cx = g.w / 2;
    for (var i = 0; i < 3; i++) {
      final width = g.stepsWidth - 28 * i;
      final top = g.ground - 13 * (i + 1);
      final tread = Rect.fromLTWH(cx - width / 2, top, width, 3);
      final riser = Rect.fromLTWH(cx - width / 2, top + 3, width, 10);
      canvas
        ..drawRect(
          riser,
          Shrine.vertical(riser, const [Shrine.stone, Shrine.stoneDark]),
        )
        ..drawRect(tread, Shrine.fill(Shrine.stoneLight))
        ..drawRect(
          Rect.fromLTWH(riser.left, riser.bottom - 1, width, 1),
          Shrine.fill(Shrine.stoneDeep.withValues(alpha: .7)),
        );
    }
  }

  /// Tōrō: slab, post, deck, fire box (its window glows in the moving layer),
  /// hipped roof and finial.
  void _stoneLantern(Canvas canvas, _ShrineLayout g, bool right) {
    final foot = g.stoneLantern(right);
    final x = foot.dx;
    final y = foot.dy;
    final roof = Path()
      ..moveTo(x - 17, y - 39)
      ..quadraticBezierTo(x - 9, y - 41, x - 6, y - 48)
      ..lineTo(x + 6, y - 48)
      ..quadraticBezierTo(x + 9, y - 41, x + 17, y - 39)
      ..quadraticBezierTo(x, y - 36, x - 17, y - 39)
      ..close();
    final post = Rect.fromLTWH(x - 4, y - 22, 8, 16);
    const stoneTones = [Shrine.stoneLight, Shrine.stone, Shrine.stoneDark];
    for (final part in [
      Rect.fromLTWH(x - 14, y - 6, 28, 6),
      Rect.fromLTWH(x - 6, y - 16, 12, 3.5),
      Rect.fromLTWH(x - 11, y - 27, 22, 5),
    ]) {
      canvas.drawRect(part, Shrine.vertical(part, stoneTones));
    }
    canvas
      ..drawRect(
        post,
        Shrine.horizontal(post, const [
          Shrine.stoneDark,
          Shrine.stone,
          Shrine.stoneDark,
        ]),
      )
      ..drawRect(
        Rect.fromLTWH(x - 7, y - 40, 14, 13),
        Shrine.fill(Shrine.stoneDark),
      )
      ..drawRect(g.stoneWindow(right), Shrine.fill(const Color(0xFF1E1A16)))
      ..drawPath(
        roof,
        Shrine.vertical(roof.getBounds(), const [
          Shrine.stone,
          Shrine.stoneDark,
        ]),
      )
      ..drawPath(roof, Shrine.stroke(Shrine.stoneDeep, .8))
      ..drawRect(
        Rect.fromLTWH(x - 1.5, y - 51, 3, 3.5),
        Shrine.fill(Shrine.stone),
      )
      ..drawCircle(Offset(x, y - 52), 2.6, Shrine.fill(Shrine.stoneLight));
  }

  /// Shimenawa: twisted straw rope tied up under the nuki.
  void _rope(Canvas canvas, _ShrineLayout g) {
    final right = g.ropeLeft + g.ropeSpan;
    final twist = Shrine.stroke(Shrine.ropeDark.withValues(alpha: .75), 1)
      ..strokeCap = StrokeCap.butt;
    final path = shrineLine(g.ropeLeft, right, g.ropeY);
    canvas
      ..drawPath(path, Shrine.stroke(Shrine.ropeDark, 5.4))
      ..drawPath(path, Shrine.stroke(Shrine.rope, 4.2));
    for (var x = g.ropeLeft + 4; x < right - 2; x += 6.5) {
      final y = g.ropeY(x);
      canvas.drawLine(Offset(x, y - 2), Offset(x + 2.6, y + 2), twist);
    }
    for (final x in [g.ropeLeft, right]) {
      final tie = Offset(x, g.ropeY(x));
      canvas
        ..drawLine(
          Offset(x, ShrineGate.nukiBottom),
          tie,
          Shrine.stroke(Shrine.lacquer, 1.4),
        )
        ..drawCircle(tie, 3.2, Shrine.fill(Shrine.rope))
        ..drawCircle(tie, 3.2, Shrine.stroke(Shrine.ropeDark, .8));
    }
  }

  /// Chōchin hanging from the nuki; its glow is the moving layer's.
  void _paperLantern(Canvas canvas, _ShrineLayout g, bool right) {
    final c = g.paperLantern(right);
    final body = Rect.fromCenter(center: c, width: 20, height: 24);
    final oval = Path()..addOval(body);
    canvas
      ..drawLine(
        Offset(c.dx, ShrineGate.nukiBottom),
        Offset(c.dx, body.top),
        Shrine.stroke(Shrine.lacquer, 1.2),
      )
      ..drawPath(
        oval,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-.3, -.3),
            radius: .9,
            colors: [Color(0xFFFF7A4D), Shrine.shu, Shrine.shuDark],
          ).createShader(body),
      )
      ..save()
      ..clipPath(oval);
    for (final dy in const [-6.0, 0.0, 6.0]) {
      canvas.drawLine(
        Offset(body.left, c.dy + dy),
        Offset(body.right, c.dy + dy),
        Shrine.stroke(Shrine.shuDeep.withValues(alpha: .55), .9),
      );
    }
    canvas
      ..restore()
      ..drawPath(oval, Shrine.stroke(Shrine.shuDeep, .8))
      ..drawRect(
        Rect.fromLTWH(c.dx - 6, body.top - 3, 12, 3.5),
        Shrine.fill(Shrine.lacquer),
      )
      ..drawRect(
        Rect.fromLTWH(c.dx - 5, body.bottom - .5, 10, 3),
        Shrine.fill(Shrine.lacquer),
      )
      ..drawLine(
        Offset(c.dx, body.bottom + 2.5),
        Offset(c.dx, body.bottom + 7),
        Shrine.stroke(AppColors.gold, 1.2),
      );
  }

  @override
  bool shouldRepaint(covariant ShrineStill oldDelegate) => false;
}

/// What moves: shide sway, lantern glow, falling petals.
class ShrineMotion extends CustomPainter {
  const ShrineMotion(this.animation) : super(repaint: animation);

  final Animation<double> animation;

  /// Where along the shimenawa each shide hangs (0..1).
  static const _shideAt = [.16, .33, .5, .67, .84];

  /// Petals: x as a fraction of the width, phase in the cycle, scale, and
  /// whether it falls past the gate (true) or onto the steps (false).
  static const _petals = <(double, double, double, bool)>[
    (.06, .00, 1.0, true),
    (.15, .42, .8, true),
    (.90, .21, 1.0, true),
    (.82, .66, .8, true),
    (.97, .88, .9, true),
    (.10, .25, 1.0, false),
    (.22, .60, .8, false),
    (.34, .05, 1.1, false),
    (.47, .80, .9, false),
    (.60, .35, 1.0, false),
    (.72, .10, .8, false),
    (.84, .55, 1.1, false),
    (.93, .92, .9, false),
  ];

  /// A shide strip folded twice into steps, hanging from the rope at (0, 0).
  static final _shide = Path()
    ..moveTo(-1.8, 0)
    ..lineTo(-1.8, 6)
    ..lineTo(1.8, 9)
    ..lineTo(1.8, 15)
    ..lineTo(-1.8, 18)
    ..lineTo(-1.8, 23);

  /// A cherry petal, 10 long and 8 wide, notched at the tip.
  static final _petal = Path()
    ..moveTo(0, -5)
    ..cubicTo(4.2, -4, 4.2, 2.6, 1.2, 5)
    ..lineTo(0, 3.9)
    ..lineTo(-1.2, 5)
    ..cubicTo(-4.2, 2.6, -4.2, -4, 0, -5)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    final g = _ShrineLayout(size);
    final t = animation.value;
    _glow(canvas, g, t);
    _sway(canvas, g, t);
    _fall(canvas, g, t);
  }

  /// Two paper lanterns and two stone-lantern windows, each pulsing twice a
  /// cycle out of step with the others.
  void _glow(Canvas canvas, _ShrineLayout g, double t) {
    for (var i = 0; i < 4; i++) {
      final stone = i >= 2;
      final right = i.isOdd;
      final pulse = .5 + .5 * math.sin(2 * math.pi * (2 * t + i * .27));
      final window = g.stoneWindow(right);
      final c = stone ? window.center : g.paperLantern(right);
      final radius = stone ? 24.0 : 30.0;
      canvas.drawCircle(
        c,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Shrine.glow.withValues(alpha: .2 + .12 * pulse),
              Shrine.glow.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: c, radius: radius)),
      );
      if (stone) {
        canvas.drawRect(
          window,
          Shrine.fill(Color.lerp(Shrine.glow, Shrine.glowCore, pulse)!),
        );
      } else {
        final core = Rect.fromCenter(center: c, width: 14, height: 18);
        canvas.drawOval(
          core,
          Paint()
            ..shader = RadialGradient(
              colors: [
                Shrine.glowCore.withValues(alpha: .5 + .3 * pulse),
                Shrine.glowCore.withValues(alpha: 0),
              ],
            ).createShader(core),
        );
      }
    }
  }

  /// Shide swing a few degrees about the rope, each a little behind the last.
  void _sway(Canvas canvas, _ShrineLayout g, double t) {
    final shadow = Shrine.stroke(const Color(0x59000000), 5.6)
      ..strokeJoin = StrokeJoin.miter
      ..strokeCap = StrokeCap.butt;
    final paper = Shrine.stroke(Shrine.paper, 4.4)
      ..strokeJoin = StrokeJoin.miter
      ..strokeCap = StrokeCap.butt;
    for (var i = 0; i < _shideAt.length; i++) {
      final x = g.ropeLeft + g.ropeSpan * _shideAt[i];
      canvas
        ..save()
        ..translate(x, g.ropeY(x) + 1)
        ..rotate(.09 * math.sin(2 * math.pi * (t + i * .17)))
        ..translate(.9, .9)
        ..drawPath(_shide, shadow)
        ..translate(-.9, -.9)
        ..drawPath(_shide, paper)
        ..restore();
    }
  }

  /// Each petal falls once per cycle, drifting and turning, and is only
  /// visible mid-fall so the wrap never pops.
  void _fall(Canvas canvas, _ShrineLayout g, double t) {
    final paint = Paint();
    for (final (fx, phase, scale, pastGate) in _petals) {
      final p = (t + phase) % 1.0;
      final y = pastGate ? 6 + 94 * p : g.h - 100 + 86 * p;
      final x = g.w * fx + 10 * math.sin(2 * math.pi * (p + phase));
      paint.color = Shrine.petal.withValues(alpha: .85 * math.sin(math.pi * p));
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(2 * math.pi * (.6 * p + phase))
        ..scale(scale)
        ..drawPath(_petal, paint)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(covariant ShrineMotion oldDelegate) =>
      oldDelegate.animation != animation;
}
