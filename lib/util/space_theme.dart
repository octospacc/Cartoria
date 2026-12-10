import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'editor_colors.dart';

/// Derives a full theme from [colorHex].
///
/// Primary comes straight from `ColorScheme.fromSeed` with `fidelity`:
/// the M3 algorithm assigns contrast-guaranteed tones (tone 40 in
/// light, tone 80 in dark) and keeps secondary/tertiary in the seed's
/// hue family. No lightness override on primary — that would break
/// AA contrast on buttons, FABs, and AppBar text.
///
/// What we do override:
///  - `secondary` / `secondaryContainer`: anchored to the seed's hue
///    with moderate saturation so chips and indicators read as the
///    picked colour rather than a muted tonalSpot translation.
///  - `surface` / `surfaceContainerHighest`: modestly tinted toward
///    the seed so the space screen background and drive status bar
///    visibly belong to the picked colour.
///
/// The **inverted primary tone** the user wants is confined to
/// `_SpaceAvatar` in the space list — it's a decorative swatch, not a
/// functional role, so contrast rules don't apply the same way.
ThemeData spaceThemeFor(ThemeData base, String? colorHex) {
  if (colorHex == null || colorHex.isEmpty) return base;
  final seed = parseColor(colorHex);
  if (seed == null) return base;

  final brightness = base.brightness;
  final isLight = brightness == Brightness.light;
  final seedHsl = HSLColor.fromColor(seed);

  Color surface(double lightness) => HSLColor.fromAHSL(
        1,
        seedHsl.hue,
        seedHsl.saturation * 0.12,
        lightness,
      ).toColor();

  final sBase = surface(isLight ? 0.94 : 0.13);
  final sHighest = surface(isLight ? 0.88 : 0.20);
  final onSurface = isLight ? Colors.black87 : Colors.white;
  final onSurfaceVariant = isLight ? Colors.black54 : Colors.white70;

  // Secondary at standard tones (40/80), moderate saturation, seed hue.
  final secondary = seedHsl
      .withLightness(isLight ? 0.42 : 0.72)
      .withSaturation(seedHsl.saturation.clamp(0.35, 0.65))
      .toColor();
  final onSecondary =
      _relLum(secondary) > 0.55 ? Colors.black : Colors.white;

  final secondaryContainer = seedHsl
      .withLightness(isLight ? 0.88 : 0.28)
      .withSaturation(seedHsl.saturation.clamp(0.25, 0.5))
      .toColor();
  final onSecondaryContainer =
      _relLum(secondaryContainer) > 0.55 ? Colors.black : Colors.white;

  final scheme = ColorScheme.fromSeed(
    seedColor: seed,
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
  ).copyWith(
    secondary: secondary,
    onSecondary: onSecondary,
    secondaryContainer: secondaryContainer,
    onSecondaryContainer: onSecondaryContainer,
    surface: sBase,
    onSurface: onSurface,
    onSurfaceVariant: onSurfaceVariant,
    surfaceContainerHighest: sHighest,
  );

  return base.copyWith(colorScheme: scheme);
}

double _relLum(Color c) {
  double f(double v) => v <= 0.03928
      ? v / 12.92
      : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
}