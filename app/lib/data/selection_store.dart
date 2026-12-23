import 'dart:convert';
import 'dart:io';

import 'config_dir.dart';

/// Merkt sich, welches Backup-Ziel der Nutzer gewählt hat.
///
/// Bewusst **ohne Fremdpaket** (kein `shared_preferences`): eine einzelne
/// JSON-Datei, die atomar geschrieben wird. Es geht um genau einen Wert,
/// lokal, ohne Nebenläufigkeit – eine Datenbank wäre dafür überdimensioniert.
abstract interface class SelectionSink {
  /// Liefert die gespeicherte Ziel-Kennung oder `null`.
  Future<String?> loadSelectedId();

  /// Speichert die Ziel-Kennung dauerhaft.
  Future<void> saveSelectedId(String id);
}

/// Datei-basierter Speicher (`selection.json`).
class SelectionStore implements SelectionSink {
  SelectionStore({File? file}) : file = file ?? defaultFile();

  static const String fileName = 'selection.json';

  /// Ablageort der Auswahl.
  final File file;

  /// Standard-Ablageort je Plattform:
  /// * Windows: `%APPDATA%\easy_backup\selection.json`
  /// * Linux/macOS: `$XDG_CONFIG_HOME/easy_backup/…` bzw. `~/.config/easy_backup/…`
  ///
  /// Die Ortslogik liegt in `config_dir.dart`, damit `sources.json`
  /// (Ticket #3) im selben Verzeichnis landet. Fehlen die Umgebungsvariablen,
  /// wird das temporäre Verzeichnis genutzt – die App stürzt nicht ab, die
  /// Ablage überlebt dann aber keinen Systemneustart.
  static File defaultFile() => configFile(fileName);

  @override
  Future<String?> loadSelectedId() async {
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
      // Kaputte Datei = keine Auswahl. Nicht reparieren, nicht raten.
      return null;
    }
    if (decoded is! Map) {
      return null;
    }
    final id = decoded['target_id'];
    if (id is String && id.isNotEmpty) {
      return id;
    }
    return null;
  }

  @override
  Future<void> saveSelectedId(String id) async {
    final payload = jsonEncode(<String, Object?>{
      'target_id': id,
      'saved_at': DateTime.now().toUtc().toIso8601String(),
    });
    await file.parent.create(recursive: true);
    // Atomar: erst in eine temporäre Datei schreiben, dann umbenennen.
    // So bleibt bei einem Absturz nie eine halbe Datei zurück.
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(payload, flush: true);
    await temp.rename(file.path);
  }
}
