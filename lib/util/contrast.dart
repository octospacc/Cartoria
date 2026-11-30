import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Relative luminance per WCAG 2.x.
double _lum(double c) => c <= 0.03928
    ? c / 12.92
    : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double relativeLuminance(Color c) =>
    0.2126 * _lum(c.r) + 0.7152 * _lum(c.g) + 0.0722 * _lum(c.b);

/// WCAG 2.x contrast ratio, 1.0 – 21.0. AA requires ≥ 4.5:1 for normal
/// text and ≥ 3:1 for large text (18.66px bold / 24px regular) — see
/// WCAG 1.4.3[reference:0].
double contrastRatio(Color a, Color b) {
  final la = relativeLuminance(a);
  final lb = relativeLuminance(b);
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

/// Returns [fg] if it already meets [minRatio] against [bg]; otherwise
/// nudges its lightness (toward white or black, whichever direction
/// gains contrast) until it does. The stored colour is never modified —
/// only the rendered colour.
Color ensureReadable(
  Color fg,
  Color bg, {
  double minRatio = 4.5,
}) {
  if (contrastRatio(fg, bg) >= minRatio) return fg;
  final towardWhite = relativeLuminance(bg) < 0.5;
  var lo = 0.0;
  var hi = 1.0;
  // Binary-search the HSL lightness that just satisfies minRatio.
  for (var i = 0; i < 18; i++) {
    final mid = (lo + hi) / 2;
    final candidate = HSLColor.fromColor(fg)
        .withLightness(towardWhite ? 1 - mid * 0.5 : mid * 0.5)
        .toColor();
    if (contrastRatio(candidate, bg) >= minRatio) {
      hi = mid;
    } else {
      lo = mid;
    }
  }
  return HSLColor.fromColor(fg)
      .withLightness(towardWhite ? 1 - hi * 0.5 : hi * 0.5)
      .toColor();
}