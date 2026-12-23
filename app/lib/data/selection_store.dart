import 'dart:convert';
import 'dart:io';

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
  static const String _appDirName = 'easy_backup';

  /// Ablageort der Auswahl.
  final File file;

  /// Standard-Ablageort je Plattform:
  /// * Windows: `%APPDATA%\easy_backup\selection.json`
  /// * Linux/macOS: `$XDG_CONFIG_HOME/easy_backup/…` bzw. `~/.config/easy_backup/…`
  ///
  /// Fehlen die Umgebungsvariablen, wird das temporäre Verzeichnis genutzt –
  /// die App stürzt dann nicht ab, die Auswahl überlebt aber keinen
  /// Systemneustart.
  static File defaultFile() {
    final env = Platform.environment;
    final separator = Platform.pathSeparator;

    if (Platform.isWindows) {
      final base = env['APPDATA'] ?? env['USERPROFILE'];
      if (base != null && base.isNotEmpty) {
        return File('$base$separator$_appDirName$separator$fileName');
      }
    } else {
      final xdg = env['XDG_CONFIG_HOME'];
      final home = env['HOME'];
      final String? base;
      if (xdg != null && xdg.isNotEmpty) {
        base = xdg;
      } else if (home != null && home.isNotEmpty) {
        base = '$home$separator.config';
      } else {
        base = null;
      }
      if (base != null) {
        return File('$base$separator$_appDirName$separator$fileName');
      }
    }

    return File(
      '${Directory.systemTemp.path}$separator$_appDirName'
      '$separator$fileName',
    );
  }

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
