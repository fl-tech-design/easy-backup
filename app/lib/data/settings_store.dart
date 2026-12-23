import 'dart:convert';
import 'dart:io';

import '../models/app_theme.dart';
import 'config_dir.dart';

/// Merkt sich Einstellungen der Oberfläche (heute: das Erscheinungsbild).
///
/// Bewusst **ohne Fremdpaket** und in derselben Bauart wie `selection.json`
/// und `sources.json`: eine kleine JSON-Datei, atomar geschrieben.
abstract interface class SettingsSink {
  /// Liefert die gespeicherte Wahl oder `null` (= noch nichts gewählt,
  /// die App startet dann dunkel).
  Future<AppThemeMode?> loadThemeMode();

  /// Speichert das gewählte Erscheinungsbild dauerhaft.
  Future<void> saveThemeMode(AppThemeMode mode);
}

/// Datei-basierter Speicher (`settings.json`).
class SettingsStore implements SettingsSink {
  SettingsStore({File? file}) : file = file ?? configFile(fileName);

  static const String fileName = 'settings.json';

  /// Ablageort der Einstellungen.
  final File file;

  @override
  Future<AppThemeMode?> loadThemeMode() async {
    if (!await file.exists()) {
      return null;
    }
    final raw = await file.readAsString();
    if (raw.trim().isEmpty) {
      return null;
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      // Kaputte Datei = keine Wahl. Nicht reparieren, nicht raten –
      // die App startet dann mit dem Standard (dunkel).
      return null;
    }
    if (decoded is! Map) {
      return null;
    }
    final value = decoded['theme_mode'];
    if (value is! String) {
      return null;
    }
    try {
      return AppThemeMode.parse(value);
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> saveThemeMode(AppThemeMode mode) async {
    final payload = jsonEncode(<String, Object?>{
      'theme_mode': mode.wire,
      'saved_at': DateTime.now().toUtc().toIso8601String(),
    });
    await file.parent.create(recursive: true);
    // Atomar: erst in eine temporäre Datei schreiben, dann umbenennen.
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(payload, flush: true);
    await temp.rename(file.path);
  }
}
