import 'package:Cartoria/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Space carries colorHex', () {
    final space = Space(
      id: 's1',
      name: 'Test',
      icon: '📓',
      createdAt: DateTime.utc(2025),
      colorHex: '#00695C',
    );
    expect(space.colorHex, '#00695C');
  });

  test('Space.copyWith replaces colorHex', () {
    final space = Space(
      id: 's1',
      name: 'Test',
      icon: '📓',
      createdAt: DateTime.utc(2025),
      colorHex: '#00695C',
    );
    expect(space.copyWith(colorHex: '#1565C0').colorHex, '#1565C0');
  });

  test('Space.copyWith without colorHex preserves existing', () {
    final space = Space(
      id: 's1',
      name: 'Test',
      icon: '📓',
      createdAt: DateTime.utc(2025),
      colorHex: '#00695C',
    );
    expect(space.copyWith(name: 'Renamed').colorHex, '#00695C');
  });
}