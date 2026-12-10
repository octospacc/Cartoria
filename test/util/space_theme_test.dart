import 'package:Cartoria/util/space_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final lightBase = ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFFA0432B),
      brightness: Brightness.light,
    ),
    useMaterial3: true,
  );
  final darkBase = ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFFA0432B),
      brightness: Brightness.dark,
    ),
    useMaterial3: true,
  );

  group('spaceThemeFor', () {
    test('null hex → base unchanged', () {
      expect(spaceThemeFor(lightBase, null), lightBase);
      expect(spaceThemeFor(darkBase, ''), darkBase);
    });

    test('invalid hex → base unchanged', () {
      expect(spaceThemeFor(lightBase, 'not-a-hex'), lightBase);
    });

    test('valid hex changes primary and secondary', () {
      final themed = spaceThemeFor(lightBase, '#00695C');
      expect(themed.colorScheme.primary, isNot(lightBase.colorScheme.primary));
      expect(
          themed.colorScheme.secondary, isNot(lightBase.colorScheme.secondary));
    });

    test('brightness preserved', () {
      final light = spaceThemeFor(lightBase, '#00695C');
      final dark = spaceThemeFor(darkBase, '#00695C');
      expect(light.brightness, Brightness.light);
      expect(dark.brightness, Brightness.dark);
    });

    test('same hex → different primary in light and dark', () {
      final light = spaceThemeFor(lightBase, '#1565C0');
      final dark = spaceThemeFor(darkBase, '#1565C0');
      expect(light.colorScheme.primary, isNot(dark.colorScheme.primary));
      expect(light.colorScheme.secondary, isNot(dark.colorScheme.secondary));
    });

    test('primary and secondary differ from each other', () {
      final themed = spaceThemeFor(lightBase, '#00695C');
      expect(
        themed.colorScheme.primary,
        isNot(themed.colorScheme.secondary),
      );
    });

    test('primary contrasts with onPrimary in light mode', () {
      for (final hex in [
        '#A0432B', '#2E7D32', '#1565C0', '#6A1B9A', '#D32F2F',
      ]) {
        final themed = spaceThemeFor(lightBase, hex);
        final ratio = _contrast(
          themed.colorScheme.primary,
          themed.colorScheme.onPrimary,
        );
        expect(ratio, greaterThanOrEqualTo(4.5), reason: hex);
      }
    });

    test('primary contrasts with onPrimary in dark mode', () {
      for (final hex in [
        '#A0432B', '#2E7D32', '#1565C0', '#6A1B9A', '#D32F2F',
      ]) {
        final themed = spaceThemeFor(darkBase, hex);
        final ratio = _contrast(
          themed.colorScheme.primary,
          themed.colorScheme.onPrimary,
        );
        expect(ratio, greaterThanOrEqualTo(4.5), reason: hex);
      }
    });

    test('secondary contrasts with onSecondary in both modes', () {
      for (final hex in ['#00695C', '#B26A00', '#283593']) {
        final light = spaceThemeFor(lightBase, hex);
        final dark = spaceThemeFor(darkBase, hex);
        expect(
          _contrast(light.colorScheme.secondary,
              light.colorScheme.onSecondary),
          greaterThanOrEqualTo(4.5),
          reason: 'light $hex',
        );
        expect(
          _contrast(dark.colorScheme.secondary,
              dark.colorScheme.onSecondary),
          greaterThanOrEqualTo(4.5),
          reason: 'dark $hex',
        );
      }
    });

    test('swatch colours produce visibly different primaries', () {
      const swatches = <String>[
        '#A0432B', '#2E7D32', '#1565C0', '#6A1B9A', '#AD1457',
      ];
      final seen = <Color>{};
      for (final hex in swatches) {
        seen.add(spaceThemeFor(lightBase, hex).colorScheme.primary);
      }
      expect(seen.length, swatches.length);
    });

    test('primary lightness is inverted vs M3 defaults', () {
      // Light mode pastel (tone ~80 → lightness high)
      final light = spaceThemeFor(lightBase, '#A0432B');
      final lightL = HSLColor.fromColor(light.colorScheme.primary).lightness;
      expect(lightL, greaterThan(0.65));

      // Dark mode deep (tone ~40 → lightness low)
      final dark = spaceThemeFor(darkBase, '#A0432B');
      final darkL = HSLColor.fromColor(dark.colorScheme.primary).lightness;
      expect(darkL, lessThan(0.55));
    });

    test('surface is tinted toward the picked hue', () {
      final blueThemed = spaceThemeFor(lightBase, '#1565C0');
      final rustThemed = spaceThemeFor(lightBase, '#A0432B');
      // Blue's surface hue is closer to blue (≈217°) than rust's (≈15°).
      final blueHue =
          HSLColor.fromColor(blueThemed.colorScheme.surface).hue;
      final rustHue =
          HSLColor.fromColor(rustThemed.colorScheme.surface).hue;
      expect((blueHue - 217).abs(), lessThan(30));
      expect((rustHue - 15).abs(), lessThan(30));
      // And the two surfaces differ.
      expect(
        blueThemed.colorScheme.surface,
        isNot(rustThemed.colorScheme.surface),
      );
    });

    test('surfaceContainerHighest is tinted too', () {
      final themed = spaceThemeFor(lightBase, '#00695C');
      final seedHue = HSLColor.fromColor(const Color(0xFF00695C)).hue;
      final sHue =
          HSLColor.fromColor(themed.colorScheme.surfaceContainerHighest).hue;
      expect((sHue - seedHue).abs(), lessThan(30));
    });

    test('secondaryContainer is in the seed hue family', () {
      for (final hex in ['#A0432B', '#1565C0', '#00695C', '#6A1B9A']) {
        final themed = spaceThemeFor(lightBase, hex);
        final seedHue = HSLColor.fromColor(
                Color(int.parse('FF${hex.replaceFirst('#', '')}', radix: 16)))
            .hue;
        final containerHue =
            HSLColor.fromColor(themed.colorScheme.secondaryContainer).hue;
        expect(
          (containerHue - seedHue).abs(),
          lessThan(40),
          reason: hex,
        );
      }
    });

    test('onSecondaryContainer contrasts with secondaryContainer', () {
      for (final hex in ['#A0432B', '#1565C0', '#00695C']) {
        final themed = spaceThemeFor(lightBase, hex);
        final ratio = _contrast(
          themed.colorScheme.secondaryContainer,
          themed.colorScheme.onSecondaryContainer,
        );
        expect(ratio, greaterThanOrEqualTo(4.5), reason: hex);
      }
    });

    test('primary keeps standard M3 tones (not inverted)', () {
      // Light mode: tone 40 → lightness in the 0.3–0.5 range.
      final light = spaceThemeFor(lightBase, '#A0432B');
      final lightL =
          HSLColor.fromColor(light.colorScheme.primary).lightness;
      expect(lightL, lessThan(0.55));

      // Dark mode: tone 80 → lightness in the 0.6–0.85 range.
      final dark = spaceThemeFor(darkBase, '#A0432B');
      final darkL =
          HSLColor.fromColor(dark.colorScheme.primary).lightness;
      expect(darkL, greaterThan(0.6));
    });
  });
}

double _contrast(Color a, Color b) {
  double lum(Color c) {
    double f(double v) => v <= 0.03928
        ? v / 12.92
        : _pow((v + 0.055) / 1.055, 2.4);
    return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
  }

  final la = lum(a);
  final lb = lum(b);
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

double _pow(double a, double b) {
  var result = 1.0;
  var n = b.floor();
  var frac = b - n;
  for (var i = 0; i < n; i++) {
    result *= a;
  }
  return result * (1 + frac * (a - 1));
}