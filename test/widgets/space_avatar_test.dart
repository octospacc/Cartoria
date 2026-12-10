import 'package:Cartoria/data/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Copy of the avatar logic from space_list.dart, or import the widget.
// Simplest: re-implement the pure colour computation as a small helper
// that the widget uses, then test the helper directly.

import 'package:Cartoria/ui/screens/space_list.dart' show kSpaceAvatarColor;

void main() {
  test('light mode avatar is pastel (high lightness)', () {
    final bg = kSpaceAvatarColor(
      seedHex: '#00695C',
      brightness: Brightness.light,
    );
    final lightness = HSLColor.fromColor(bg).lightness;
    expect(lightness, greaterThan(0.65));
  });

  test('dark mode avatar is deep (low lightness)', () {
    final bg = kSpaceAvatarColor(
      seedHex: '#00695C',
      brightness: Brightness.dark,
    );
    final lightness = HSLColor.fromColor(bg).lightness;
    expect(lightness, lessThan(0.55));
  });

  test('default (no hex) uses app seed hue, inverted per brightness', () {
    final lightBg = kSpaceAvatarColor(
      seedHex: null,
      brightness: Brightness.light,
    );
    final darkBg = kSpaceAvatarColor(
      seedHex: null,
      brightness: Brightness.dark,
    );
    expect(HSLColor.fromColor(lightBg).lightness, greaterThan(0.65));
    expect(HSLColor.fromColor(darkBg).lightness, lessThan(0.55));
    // Hue matches the app seed (~15°) after inversion.
    expect((HSLColor.fromColor(lightBg).hue - 15).abs(), lessThan(20));
  });
}