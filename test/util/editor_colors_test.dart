import 'package:Cartoria/util/editor_colors.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every palette entry parses', () {
    for (final c in kEditorPalette) {
      expect(parseColor(c.hex), isNotNull, reason: c.name);
    }
  });

  test('parseColor accepts hex and rgb()', () {
    expect(parseColor('#ff0000'), isNotNull);
    expect(parseColor('ff0000'), isNotNull);
    expect(parseColor('rgb(255, 0, 0)'), isNotNull);
    expect(parseColor('red'), isNull);
    expect(parseColor(''), isNull);
  });

  test('colorToHex round-trips through parseColor', () {
    for (final c in kEditorPalette) {
      final color = hexToColor(c.hex);
      expect(colorToHex(color), c.hex.toUpperCase());
    }
  });

  test('8-digit hex is rejected (Quill requires 6)', () {
    expect(parseColor('#ff0000ff'), isNull);
  });
}