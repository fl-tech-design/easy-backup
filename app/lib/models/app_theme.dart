/// Erscheinungsbild der Oberfläche.
///
/// **Standard ist dunkel:** Solange in `settings.json` nichts anderes steht,
/// startet die App dunkel. Umschaltbar auf hell, weil nicht jeder dunkel mag.
library;

enum AppThemeMode {
  dark('dark'),
  light('light');

  const AppThemeMode(this.wire);

  /// Wert, wie er in `settings.json` steht.
  final String wire;

  /// Anzeigetext für Tooltips.
  String get label => switch (this) {
        AppThemeMode.dark => 'dunkel',
        AppThemeMode.light => 'hell',
      };

  /// Die jeweils andere Wahl – für den Umschalter.
  AppThemeMode get opposite =>
      this == AppThemeMode.dark ? AppThemeMode.light : AppThemeMode.dark;

  /// Wandelt den gespeicherten Wert um. Unbekannt → [FormatException].
  static AppThemeMode parse(Object? value) {
    for (final mode in AppThemeMode.values) {
      if (mode.wire == value) {
        return mode;
      }
    }
    throw FormatException('Unbekanntes Erscheinungsbild: $value');
  }
}
