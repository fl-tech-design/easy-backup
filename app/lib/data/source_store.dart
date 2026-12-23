import 'dart:convert';
import 'dart:io';

import '../models/source.dart';
import 'config_dir.dart';

/// Merkt sich die Quellen des Nutzers samt Ziel-Zuordnung (Ticket #3).
///
/// Bewusst **ohne Fremdpaket** (kein `shared_preferences`, keine Datenbank):
/// eine einzelne JSON-Liste, atomar geschrieben – gleiche Bauart wie
/// `selection.json` aus Ticket #1. Der Aufbau jedes Eintrags entspricht
/// `docs/api.md` (`GET /sources`), damit App und Agent dieselbe Registry sehen.
abstract interface class SourceSink {
  /// Liefert die gespeicherten Quellen oder `null`, wenn noch nichts
  /// gespeichert ist – dann zeigt die App die Mock-Liste der Gegenseite.
  Future<List<Source>?> loadSources();

  /// Ersetzt die gespeicherte Liste vollständig.
  Future<void> saveSources(List<Source> sources);
}

/// Datei-basierter Speicher (`sources.json`).
class SourceStore implements SourceSink {
  SourceStore({File? file}) : file = file ?? configFile(fileName);

  static const String fileName = 'sources.json';

  /// Ablageort der Quellen-Registry.
  final File file;

  @override
  Future<List<Source>?> loadSources() async {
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
      // Kaputte Datei = keine eigene Liste. Nicht reparieren, nicht raten –
      // die App zeigt dann die Mock-Quellen.
      return null;
    }
    if (decoded is! List) {
      return null;
    }
    final sources = <Source>[];
    for (final entry in decoded) {
      if (entry is! Map<String, dynamic>) {
        return null;
      }
      try {
        sources.add(Source.fromJson(entry));
      } on FormatException {
        return null;
      }
    }
    return sources;
  }

  @override
  Future<void> saveSources(List<Source> sources) async {
    final payload = jsonEncode(<Map<String, dynamic>>[
      for (final source in sources) source.toJson(),
    ]);
    await file.parent.create(recursive: true);
    // Atomar: erst in eine temporäre Datei schreiben, dann umbenennen.
    // So bleibt bei einem Absturz nie eine halbe Datei zurück.
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(payload, flush: true);
    await temp.rename(file.path);
  }
}
