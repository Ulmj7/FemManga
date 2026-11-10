import 'package:flutter/material.dart';

/// Measured from the mobile /ranking page, rather than the app's manga ranks.
abstract final class RankStyle {
  static const background = Color(0xFF0B0F15);
  static const gold = Color(0xFFFCDC51);
  static const points = Color(0xFFF0B100);
  static const silver = Color(0xFFCAD5E2);
  static const bronze = Color(0xFFFF8904);
  static const text = Color(0xFFE2E8F0);
  // Both pass AA on [background] (6.2:1); the originals were 4.0:1 and 2.8:1.
  static const muted = Color(0xFF8494AB);
  static const label = Color(0xFF8494AB);

  static Color levelColor(int level) => switch (level) {
    >= 50 => const Color(0xFF00D3F2),
    >= 30 => const Color(0xFFFDC700),
    >= 10 => silver,
    _ => bronze,
  };

  static TextStyle type(
    double size, {
    FontWeight weight = FontWeight.w700,
    Color color = text,
    double? height,
    double? tracking,
    bool monospace = false,
  }) => TextStyle(
    inherit: false,
    fontFamily: monospace ? 'monospace' : 'RankNotoSans',
    fontFamilyFallback: const ['Noto Sans', 'sans-serif'],
    fontSize: size,
    // The site's Noto Sans import ends at 800, including font-black text.
    fontWeight: weight == FontWeight.w900 ? FontWeight.w800 : weight,
    fontVariations: monospace
        ? null
        : [
            FontVariation(
              'wght',
              (weight == FontWeight.w900 ? FontWeight.w800 : weight).value
                  .toDouble(),
            ),
          ],
    color: color,
    height: height ?? 1.4,
    letterSpacing: tracking ?? 0,
    leadingDistribution: TextLeadingDistribution.even,
  );
}
