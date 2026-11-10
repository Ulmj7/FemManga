import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../catalog.dart';
import 'app_colors.dart';

class MangaDetailPalette {
  const MangaDetailPalette({
    required this.background,
    required this.surface,
    required this.accent,
    required this.foreground,
  });

  final Color background;
  final Color surface;
  final Color accent;
  final Color foreground;

  static const reader = MangaDetailPalette(
    background: AppColors.background,
    surface: AppColors.surface,
    accent: AppColors.gold,
    foreground: AppColors.text,
  );

  static double contrast(Color first, Color second) {
    final a = first.computeLuminance();
    final b = second.computeLuminance();
    return a >= b ? (a + .05) / (b + .05) : (b + .05) / (a + .05);
  }

  static Color inkOn(Color background, {Color? preferred}) {
    if (preferred != null && contrast(preferred, background) >= 4.5) {
      return preferred;
    }
    const dark = Color(0xFF111827);
    final best =
        contrast(Colors.white, background) >= contrast(dark, background)
        ? Colors.white
        : dark;
    return contrast(best, background) >= 4.5 ? best : Colors.black;
  }

  Color get pageForeground => inkOn(background, preferred: foreground);
  Color get surfaceForeground => inkOn(surface, preferred: foreground);
  Color get accentForeground => inkOn(accent);
  Color get cardBackground =>
      Color.alphaBlend(surface.withValues(alpha: .78), background);
  Color get cardForeground => inkOn(cardBackground, preferred: foreground);

  /// Raise the opacity of secondary text until it is readable on this surface.
  Color textOn(Color background, {double opacity = 1}) {
    final ink = inkOn(background, preferred: foreground);
    for (var alpha = opacity; alpha < 1; alpha += .05) {
      final candidate = ink.withValues(alpha: alpha.clamp(0, 1));
      if (contrast(Color.alphaBlend(candidate, background), background) >=
          4.5) {
        return candidate;
      }
    }
    return ink;
  }

  ThemeData theme(ThemeData base) {
    final ink = pageForeground;
    final surfaceInk = surfaceForeground;
    final scheme = base.colorScheme.copyWith(
      brightness: background.computeLuminance() > .179
          ? Brightness.light
          : Brightness.dark,
      primary: accent,
      onPrimary: accentForeground,
      secondary: accent,
      onSecondary: accentForeground,
      primaryContainer: surface,
      onPrimaryContainer: surfaceInk,
      secondaryContainer: surface,
      onSecondaryContainer: surfaceInk,
      surface: surface,
      onSurface: surfaceInk,
      onSurfaceVariant: surfaceInk.withValues(alpha: .72),
      surfaceContainer: surface,
      surfaceContainerLow: surface,
      surfaceContainerLowest: background,
      surfaceContainerHigh: surface,
      surfaceContainerHighest: surface,
      outline: surfaceInk.withValues(alpha: .35),
      outlineVariant: surfaceInk.withValues(alpha: .15),
      surfaceTint: Colors.transparent,
    );
    return base.copyWith(
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      textTheme: base.textTheme.apply(bodyColor: ink, displayColor: ink),
      iconTheme: IconThemeData(color: ink),
      filledButtonTheme: FilledButtonThemeData(
        style:
            base.filledButtonTheme.style?.copyWith(
              backgroundColor: WidgetStateProperty.resolveWith(
                (states) =>
                    states.contains(WidgetState.disabled) ? surface : accent,
              ),
              foregroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.disabled)
                    ? surfaceInk.withValues(alpha: .45)
                    : accentForeground,
              ),
              surfaceTintColor: const WidgetStatePropertyAll(
                Colors.transparent,
              ),
            ) ??
            FilledButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: accentForeground,
              disabledBackgroundColor: surface,
              disabledForegroundColor: surfaceInk.withValues(alpha: .45),
            ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          disabledForegroundColor: ink.withValues(alpha: .35),
          side: BorderSide(color: ink.withValues(alpha: .2)),
          minimumSize: const Size(48, 48),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: textOn(background)),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: ink,
        selectionColor: accent.withValues(alpha: .35),
        selectionHandleColor: ink,
      ),
    );
  }
}

abstract final class DetailPaletteLoader {
  static final Map<String, Future<MangaDetailPalette>> _cache = {};

  static Future<MangaDetailPalette> load(MangaDetailData manga) {
    final override = manga.detailThemeOverride;
    if (override != null) {
      return Future.value(
        MangaDetailPalette(
          background: override.background,
          surface:
              override.surface ?? _mix(override.background, Colors.white, .08),
          accent: override.accent,
          foreground: MangaDetailPalette.inkOn(
            override.background,
            preferred: override.foreground,
          ),
        ),
      );
    }
    final media = manga.heroBackground ?? manga.cover;
    if (media == null) return Future.value(_fallback);
    return _cache.putIfAbsent(media.location, () => _fromImage(media));
  }

  static const _fallback = MangaDetailPalette(
    background: Color(0xFF020617),
    surface: Color(0xFF0F172A),
    accent: Color(0xFFC5A059),
    foreground: Color(0xFFF8FAFC),
  );

  static Future<MangaDetailPalette> _fromImage(MediaRef media) async {
    try {
      final source = media.asset
          ? AssetImage(media.location) as ImageProvider
          : NetworkImage(media.location);
      final provider = ResizeImage(source, width: 64, height: 64);
      final stream = provider.resolve(
        const ImageConfiguration(size: Size(64, 64)),
      );
      final completer = Completer<ui.Image>();
      late ImageStreamListener listener;
      listener = ImageStreamListener(
        (info, _) {
          if (!completer.isCompleted) completer.complete(info.image);
          stream.removeListener(listener);
        },
        onError: (Object error, StackTrace? stack) {
          if (!completer.isCompleted) completer.completeError(error, stack);
          stream.removeListener(listener);
        },
      );
      stream.addListener(listener);
      final image = await completer.future;
      final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (bytes == null) return _fallback;
      final data = bytes.buffer.asUint8List();
      var red = 0, green = 0, blue = 0, count = 0;
      final pixels = image.width * image.height;
      final step = (pixels ~/ 2500).clamp(1, pixels);
      for (var pixel = 0; pixel < pixels; pixel += step) {
        final offset = pixel * 4;
        if (data[offset + 3] < 96) continue;
        red += data[offset];
        green += data[offset + 1];
        blue += data[offset + 2];
        count++;
      }
      if (count == 0) return _fallback;
      final dominant = Color.fromARGB(
        255,
        red ~/ count,
        green ~/ count,
        blue ~/ count,
      );
      final background = _mix(dominant, Colors.black, .38);
      final accent = _boost(dominant);
      return MangaDetailPalette(
        background: background,
        surface: _mix(background, Colors.white, .08),
        accent: accent,
        foreground: MangaDetailPalette.inkOn(background),
      );
    } catch (_) {
      return _fallback;
    }
  }

  static Color _mix(Color first, Color second, double amount) =>
      Color.lerp(first, second, amount)!;

  static Color _boost(Color color) {
    final hsl = HSLColor.fromColor(color);
    return hsl
        .withSaturation((hsl.saturation * 1.35).clamp(.35, .9))
        .withLightness(hsl.lightness.clamp(.45, .68))
        .toColor();
  }
}
