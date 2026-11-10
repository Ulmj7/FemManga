part of 'effect_animations.dart';

/// Only the supplied samurai, torii, red sun and slash, blended at 90%.
class _SamuraiFightPainter extends CustomPainter {
  _SamuraiFightPainter(this.timeline, this.shots) : super(repaint: timeline);

  static const cycle = Duration(seconds: 10);
  static const opacity = .9;
  final Animation<double> timeline;
  final _SamuraiShots shots;

  static Future<EffectRun?> start(
    BuildContext context,
    Animation<double> timeline,
  ) async {
    final wanted =
        MediaQuery.sizeOf(context).width *
        MediaQuery.devicePixelRatioOf(context);
    final shots = await _SamuraiShots.load(
      math.min(1080, math.max(540, wanted.round())),
    );
    if (shots == null) return null;
    return EffectRun(
      _SamuraiFightPainter(timeline, shots),
      dispose: shots.dispose,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    // One continuous cut and follow-through, then rest until the next cycle.
    final t = timeline.value * cycle.inSeconds;
    double segment(double from, double to) =>
        ((t - from) / (to - from)).clamp(0.0, 1.0);
    final visibility =
        Curves.easeInOut.transform(segment(.2, .9)) *
        (1 - Curves.easeInOut.transform(segment(4.8, 5.6)));
    if (visibility <= 0) return;

    final rect = Offset.zero & size;
    final stage = _Stage(size);
    canvas
      ..save()
      ..clipRect(rect)
      ..saveLayer(
        rect,
        Paint()..color = Colors.white.withValues(alpha: opacity * visibility),
      );

    if (t < 1.9) {
      final reveal = Curves.easeInOut.transform(segment(1.2, 1.9));
      _draw(canvas, stage.plate, shots.plate, _plateMask, 1 - reveal);
      _draw(canvas, stage.dst, shots.stance, _standingMask, reveal);
    } else {
      final cut = Curves.easeInOutCubic.transform(segment(2.8, 3.25));
      final followThrough = Curves.easeInOutCubic.transform(
        segment(3.15, 3.85),
      );
      _draw(canvas, stage.dst, shots.stance, _standingMask, 1 - cut);
      _draw(
        canvas,
        stage.dst,
        shots.slash,
        _cutMask,
        cut * (1 - followThrough),
      );
      _draw(canvas, stage.dst, shots.after, _afterMask, cut * followThrough);
    }

    // Feather the scene's perimeter. These masks never dim the profile itself.
    for (final gradient in const [
      LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0x00FFFFFF),
          Colors.white,
          Colors.white,
          Color(0x00FFFFFF),
        ],
        stops: [0, .05, .82, 1],
      ),
      LinearGradient(
        colors: [
          Color(0x00FFFFFF),
          Colors.white,
          Colors.white,
          Color(0x00FFFFFF),
        ],
        stops: [0, .04, .96, 1],
      ),
    ]) {
      canvas.drawRect(
        rect,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = gradient.createShader(rect),
      );
    }
    canvas
      ..restore()
      ..restore();
  }

  void _draw(
    Canvas canvas,
    Rect dst,
    ui.Image image,
    Path silhouette,
    double weight,
  ) {
    if (weight <= 0) return;
    canvas
      ..save()
      ..translate(dst.left, dst.top)
      ..scale(dst.width, dst.height)
      ..clipPath(silhouette)
      ..drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        const Rect.fromLTWH(0, 0, 1, 1),
        Paint()
          ..filterQuality = FilterQuality.medium
          // Weights sum to one, so overlapping poses stay at 90% opacity.
          ..blendMode = BlendMode.plus
          ..color = Colors.white.withValues(alpha: weight),
      )
      ..restore();
  }

  /// Source-space silhouettes exclude sky, ground and dust swirls, retaining
  /// the illustrations' original colors and brush textures within the shapes.
  static Path _mask(Rect sun, List<List<Offset>> shapes) {
    var path = Path()..addOval(sun);
    for (final points in shapes) {
      final polygon = Path()..moveTo(points.first.dx, points.first.dy);
      for (final point in points.skip(1)) {
        polygon.lineTo(point.dx, point.dy);
      }
      polygon.close();
      path = Path.combine(PathOperation.union, path, polygon);
    }
    return path;
  }

  static final _plateMask = _mask(
    const Rect.fromLTRB(.28, .055, .72, .73),
    const [
      [
        Offset(.385, .35),
        Offset(.427, .35),
        Offset(.415, .765),
        Offset(.375, .77),
      ],
      [
        Offset(.576, .35),
        Offset(.618, .35),
        Offset(.63, .77),
        Offset(.59, .765),
      ],
    ],
  );

  static const _gatePillars = [
    [
      Offset(.272, .39),
      Offset(.333, .39),
      Offset(.306, .687),
      Offset(.247, .689),
    ],
    [
      Offset(.665, .39),
      Offset(.728, .39),
      Offset(.757, .685),
      Offset(.699, .687),
    ],
  ];
  static const _sun = Rect.fromLTRB(.025, .20, .975, .652);

  static final _standingMask = _mask(_sun, const [
    ..._gatePillars,
    [
      Offset(.43, .47),
      Offset(.575, .46),
      Offset(.64, .535),
      Offset(.665, .6),
      Offset(.603, .635),
      Offset(.578, .644),
      Offset(.604, .689),
      Offset(.61, .726),
      Offset(.605, .747),
      Offset(.602, .776),
      Offset(.608, .813),
      Offset(.627, .834),
      Offset(.633, .843),
      Offset(.609, .847),
      Offset(.579, .837),
      Offset(.569, .81),
      Offset(.554, .769),
      Offset(.536, .746),
      Offset(.523, .728),
      Offset(.518, .708),
      Offset(.495, .71),
      Offset(.492, .735),
      Offset(.48, .75),
      Offset(.469, .759),
      Offset(.471, .79),
      Offset(.457, .828),
      Offset(.445, .838),
      Offset(.387, .845),
      Offset(.382, .839),
      Offset(.403, .827),
      Offset(.42, .814),
      Offset(.426, .777),
      Offset(.421, .752),
      Offset(.408, .73),
      Offset(.407, .712),
      Offset(.423, .669),
      Offset(.442, .64),
      Offset(.41, .651),
      Offset(.394, .68),
      Offset(.369, .689),
      Offset(.354, .682),
      Offset(.361, .665),
      Offset(.376, .584),
    ],
    // Drawn katana and scabbard outside the body.
    [
      Offset(.37, .681),
      Offset(.369, .691),
      Offset(.209, .788),
      Offset(.187, .797),
      Offset(.2, .784),
      Offset(.349, .69),
    ],
    [
      Offset(.57, .637),
      Offset(.584, .64),
      Offset(.629, .676),
      Offset(.671, .709),
      Offset(.695, .728),
      Offset(.697, .73),
      Offset(.694, .734),
      Offset(.688, .731),
      Offset(.66, .705),
      Offset(.615, .669),
    ],
  ]);

  // Both action poses share this body outline. Follow the inside of each leg
  // up to the armour's hem so the earth between them stays transparent.
  static const _cutFigure = [
    [
      Offset(.431, .461),
      Offset(.579, .459),
      Offset(.61, .498),
      Offset(.584, .522),
      Offset(.611, .556),
      Offset(.613, .615),
      Offset(.604, .648),
      Offset(.633, .674),
      Offset(.657, .699),
      Offset(.676, .714),
      Offset(.674, .721),
      Offset(.682, .73),
      Offset(.704, .74),
      Offset(.716, .751),
      Offset(.72, .762),
      Offset(.742, .771),
      Offset(.75, .782),
      Offset(.772, .792),
      Offset(.787, .803),
      Offset(.798, .816),
      Offset(.802, .831),
      Offset(.793, .839),
      Offset(.774, .839),
      Offset(.755, .836),
      Offset(.752, .829),
      Offset(.758, .819),
      Offset(.757, .809),
      Offset(.736, .798),
      Offset(.706, .788),
      Offset(.676, .778),
      Offset(.648, .769),
      Offset(.619, .758),
      Offset(.597, .749),
      Offset(.582, .739),
      Offset(.566, .729),
      Offset(.551, .719),
      Offset(.536, .716),
      Offset(.49, .716),
      Offset(.474, .721),
      Offset(.462, .727),
      Offset(.442, .732),
      Offset(.429, .737),
      Offset(.429, .745),
      Offset(.434, .751),
      Offset(.435, .758),
      Offset(.43, .791),
      Offset(.443, .817),
      Offset(.444, .828),
      Offset(.429, .83),
      Offset(.402, .827),
      Offset(.365, .829),
      Offset(.341, .826),
      Offset(.339, .823),
      Offset(.356, .82),
      Offset(.383, .81),
      Offset(.392, .803),
      Offset(.388, .785),
      Offset(.37, .753),
      Offset(.35, .735),
      Offset(.337, .719),
      Offset(.334, .717),
      Offset(.34, .703),
      Offset(.351, .694),
      Offset(.36, .687),
      Offset(.418, .649),
      Offset(.379, .604),
      Offset(.311, .568),
      Offset(.311, .529),
    ],
    [
      Offset(.584, .646),
      Offset(.751, .666),
      Offset(.759, .672),
      Offset(.754, .674),
      Offset(.607, .654),
      Offset(.744, .695),
      Offset(.793, .712),
      Offset(.812, .72),
      Offset(.805, .723),
      Offset(.785, .714),
      Offset(.724, .697),
      Offset(.578, .659),
    ],
  ];

  static final _cutMask = _mask(_sun, const [
    ..._gatePillars,
    ..._cutFigure,
    // The source's white slash and blade, without an added flash or trails.
    [
      Offset(0, .624),
      Offset(.055, .559),
      Offset(.265, .47),
      Offset(.51, .402),
      Offset(.79, .374),
      Offset(1, .375),
      Offset(1, .419),
      Offset(.784, .425),
      Offset(.563, .467),
      Offset(.325, .522),
      Offset(.23, .574),
      Offset(.105, .621),
    ],
  ]);

  // The follow-through has a much thinner stroke and a lower blade. Reusing
  // the broad slash mask here also reveals a wedge of the source background.
  static final _afterMask = _mask(_sun, const [
    ..._gatePillars,
    ..._cutFigure,
    [
      Offset(.077, .543),
      Offset(.176, .504),
      Offset(.326, .46),
      Offset(.501, .421),
      Offset(.714, .386),
      Offset(.865, .377),
      Offset(1, .38),
      Offset(1, .384),
      Offset(.865, .381),
      Offset(.714, .391),
      Offset(.501, .425),
      Offset(.326, .465),
      Offset(.176, .509),
      Offset(.077, .547),
    ],
    [
      Offset(.045, .544),
      Offset(.072, .558),
      Offset(.286, .605),
      Offset(.4, .626),
      Offset(.403, .62),
      Offset(.292, .6),
      Offset(.092, .552),
    ],
  ]);

  @override
  bool shouldRepaint(covariant _SamuraiFightPainter oldDelegate) =>
      oldDelegate.timeline != timeline || oldDelegate.shots != shots;
}

class _Stage {
  _Stage(this.size);
  final Size size;

  late final scale = math.min(
    math.max(
          size.width / _SamuraiShots.width,
          size.height / _SamuraiShots.height,
        ) *
        1.15,
    size.height / (.55 * _SamuraiShots.height),
  );
  // Lower the artwork a little while keeping every pose and the gate aligned.
  late final verticalOffset = math.min(32.0, size.height * .05);
  late final dst = Rect.fromLTWH(
    (size.width - _SamuraiShots.width * scale) / 2,
    size.height - _SamuraiShots.height * scale + verticalOffset,
    _SamuraiShots.width * scale,
    _SamuraiShots.height * scale,
  );

  // Align the landscape gate's beam with the beam in the portrait poses.
  late final plate = Rect.fromLTWH(
    dst.center.dx - dst.width * 2.2 / 2,
    dst.top + dst.height * .342 - dst.width * 2.2 * (1117 / 2048) * .27,
    dst.width * 2.2,
    dst.width * 2.2 * (1117 / 2048),
  );
}
