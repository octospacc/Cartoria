import 'dart:ui';

/// Vivid mid-tones. Each one is deliberately in the middle of the
/// luminance range so it stays legible after `ensureReadable` nudges it
/// toward the theme surface it lands on — a single colour cannot itself
/// satisfy WCAG AA against both a white and a near-black surface, so
/// contrast is corrected at render time instead.
const List<({String hex, String name})> kEditorPalette = [
  (hex: '#D32F2F', name: 'Red'),
  (hex: '#E65100', name: 'Orange'),
  (hex: '#B26A00', name: 'Amber'),
  (hex: '#2E7D32', name: 'Green'),
  (hex: '#00695C', name: 'Teal'),
  (hex: '#1565C0', name: 'Blue'),
  (hex: '#283593', name: 'Indigo'),
  (hex: '#6A1B9A', name: 'Purple'),
  (hex: '#AD1457', name: 'Pink'),
  (hex: '#5D4037', name: 'Brown'),
  (hex: '#546E7A', name: 'Grey'),
];

Color hexToColor(String hex) {
  final cleaned = hex.replaceFirst('#', '');
  return Color(int.parse('FF$cleaned', radix: 16));
}

String colorToHex(Color c) {
  String ch(double v) => (v * 255).round().clamp(0, 255)
      .toRadixString(16)
      .padLeft(2, '0')
      .toUpperCase();
  return '#${ch(c.r)}${ch(c.g)}${ch(c.b)}';
}

/// Accepts `#rrggbb`, `rrggbb`, `rgb(r, g, b)`; returns null otherwise.
Color? parseColor(String raw) {
  final s = raw.trim();
  final hex = RegExp(r'^#?([0-9a-fA-F]{6})$').firstMatch(s);
  if (hex != null) return hexToColor(hex.group(1)!);
  final rgb = RegExp(r'^rgb\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*\)$')
      .firstMatch(s.toLowerCase());
  if (rgb != null) {
    return Color.fromARGB(
      255,
      int.parse(rgb.group(1)!),
      int.parse(rgb.group(2)!),
      int.parse(rgb.group(3)!),
    );
  }
  return null;
}