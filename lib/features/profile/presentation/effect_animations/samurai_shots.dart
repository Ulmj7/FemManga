part of 'effect_animations.dart';

/// Original illustrations from Images/, copied unchanged into bundled assets.
/// The painter isolates the sun, gate, samurai and blade, and blends the whole
/// scene at 90% opacity. The landscape plate has its own camera alignment.
class _SamuraiShots {
  const _SamuraiShots(this.plate, this.stance, this.slash, this.after);

  static const _folder = 'assets/images/profile_effects/samurai';

  /// Size the shots were made at; the anchors below are shares of it.
  static const width = 1080.0;
  static const height = 1935.0;

  /// The landscape gate and red sun.
  final ui.Image plate;

  /// The samurai standing in front of it, hand on the hilt.
  final ui.Image stance;

  /// Mid-cut: the blade is a brush stroke of light.
  final ui.Image slash;

  /// The follow-through, with a thin line of light still in the air.
  final ui.Image after;

  /// Decodes the shots at [pixelWidth] wide; null when any cannot be read.
  static Future<_SamuraiShots?> load(int pixelWidth) async {
    Future<ui.Image?> decode(String name) async {
      try {
        final data = await rootBundle.load('$_folder/$name.jpg');
        final codec = await ui.instantiateImageCodec(
          data.buffer.asUint8List(),
          targetWidth: pixelWidth,
        );
        final frame = await codec.getNextFrame();
        codec.dispose();
        return frame.image;
      } on Object catch (error, stack) {
        // The effect then does not play; say why instead of failing silently.
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: 'profile effect',
            context: ErrorDescription('while loading the shot "$name"'),
          ),
        );
        return null;
      }
    }

    final shots = await Future.wait([
      decode('plate'),
      decode('stance'),
      decode('slash'),
      decode('after'),
    ]);
    if (shots.any((shot) => shot == null)) {
      for (final shot in shots) {
        shot?.dispose();
      }
      return null;
    }
    return _SamuraiShots(shots[0]!, shots[1]!, shots[2]!, shots[3]!);
  }

  void dispose() {
    for (final shot in [plate, stance, slash, after]) {
      shot.dispose();
    }
  }
}
