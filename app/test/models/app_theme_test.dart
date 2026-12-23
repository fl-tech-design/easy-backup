import 'package:flutter_test/flutter_test.dart';

import 'package:app/models/app_theme.dart';

void main() {
  group('AppThemeMode', () {
    test('liest die gespeicherten Werte', () {
      expect(AppThemeMode.parse('dark'), AppThemeMode.dark);
      expect(AppThemeMode.parse('light'), AppThemeMode.light);
    });

    test('unbekannter Wert ist ein Formatfehler', () {
      expect(() => AppThemeMode.parse('neon'), throwsFormatException);
      expect(() => AppThemeMode.parse(null), throwsFormatException);
    });

    test('opposite liefert die jeweils andere Wahl', () {
      expect(AppThemeMode.dark.opposite, AppThemeMode.light);
      expect(AppThemeMode.light.opposite, AppThemeMode.dark);
    });

    test('Anzeigetexte sind deutsch', () {
      expect(AppThemeMode.dark.label, 'dunkel');
      expect(AppThemeMode.light.label, 'hell');
    });
  });
}
