import 'dart:ui';
import 'package:Cartoria/util/contrast.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('contrastRatio', () {
    test('black on white is 21', () {
      expect(contrastRatio(const Color(0xFF000000), const Color(0xFFFFFFFF)),
          closeTo(21, 0.01));
    });
    test('same colour is 1', () {
      const c = Color(0xFF808080);
      expect(contrastRatio(c, c), closeTo(1, 0.001));
    });
  });

  group('ensureReadable', () {
    test('already-legible colour unchanged', () {
      const dark = Color(0xFF111111);
      const light = Color(0xFFFFFFFF);
      expect(ensureReadable(dark, light), dark);
    });
    test('illegible dark text on dark surface gets lightened, not blacked', () {
      const fg = Color(0xFF202020);
      const bg = Color(0xFF1C1B1F);
      final fixed = ensureReadable(fg, bg);
      expect(contrastRatio(fixed, bg), greaterThanOrEqualTo(4.5));
      // Must have moved *toward white*, not stayed dark.
      expect(relativeLuminance(fixed), greaterThan(relativeLuminance(fg)));
    });
    test('illegible light text on light surface gets darkened, not whitened', () {
      const fg = Color(0xFFEEEEEE);
      const bg = Color(0xFFFFF8F6);
      final fixed = ensureReadable(fg, bg);
      expect(contrastRatio(fixed, bg), greaterThanOrEqualTo(4.5));
      expect(relativeLuminance(fixed), lessThan(relativeLuminance(fg)));
    });
    test('mid-tone nudged in the right direction on both surfaces', () {
      const fg = Color(0xFF546E7A);
      final onLight = ensureReadable(fg, const Color(0xFFFFF8F6));
      final onDark = ensureReadable(fg, const Color(0xFF1A110F));
      expect(contrastRatio(onLight, const Color(0xFFFFF8F6)),
          greaterThanOrEqualTo(4.5));
      expect(contrastRatio(onDark, const Color(0xFF1A110F)),
          greaterThanOrEqualTo(4.5));
      // Light surface → darker, dark surface → lighter.
      expect(relativeLuminance(onLight), lessThanOrEqualTo(relativeLuminance(fg)));
      expect(relativeLuminance(onDark), greaterThanOrEqualTo(relativeLuminance(fg)));
    });
    test('red palette colour renders red-ish, not black', () {
      const red = Color(0xFFD32F2F);
      final fixed = ensureReadable(red, const Color(0xFFFFF8F6));
      // Even after adjustment it should still be recognisably red.
      expect(fixed.r, greaterThan(fixed.g));
      expect(fixed.r, greaterThan(fixed.b));
      expect(relativeLuminance(fixed), greaterThan(0.0));
    });
  });
}