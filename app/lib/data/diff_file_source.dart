import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../models/diff_file.dart';

/// Woher der Vergleich **einer** Datei kommt (Ticket #4,
/// `GET /snapshots/{id}/diff/file?path=…&against=…&context=5`).
///
/// Der Vergleich wird nur beim Anklicken einer Zeile geladen – nie vorab für
/// die ganze Liste.
abstract interface class DiffFileSource {
  /// Lädt den Vergleich zu [path]. `null` = Pfad gibt es nicht (entspricht
  /// `404 PATH_NOT_FOUND`), die UI zeigt dann „Vergleich nicht verfügbar".
  ///
  /// [snapshotId] ist der angezeigte Stand, [againstSnapshotId] der Stand davor
  /// (Ticket #15). Die Mock-Quelle sucht weiterhin nur über den Pfad; fehlende
  /// Angaben heißen „nimm den Vorgänger des Snapshots".
  /// Wirft bei kaputten Daten eine [FormatException].
  Future<DiffFile?> loadFile(
    String path, {
    String? snapshotId,
    String? againstSnapshotId,
  });
}

/// Liest die Datei-Vergleiche aus `assets/mock/diff_files.json`.
///
/// Der Dateiinhalt ist eine JSON-Liste von Vergleichs-Objekten; gesucht wird
/// über `path` – so wie die Gegenseite später über den Abfrage-Parameter.
class DiffFileRepository implements DiffFileSource {
  DiffFileRepository({
    Future<String> Function()? readJson,
    this.assetPath = defaultAssetPath,
  }) : _readJson = readJson ?? (() => rootBundle.loadString(assetPath));

  /// Pfad der Mock-Datei im App-Paket.
  static const String defaultAssetPath = 'assets/mock/diff_files.json';

  final String assetPath;
  final Future<String> Function() _readJson;

  @override
  Future<DiffFile?> loadFile(
    String path, {
    String? snapshotId,
    String? againstSnapshotId,
  }) async {
    final raw = await _readJson();
    return parseFile(raw, path);
  }

  /// Sucht den Vergleich zu [path] – getrennt vom Lesen, damit Tests ohne
  /// Asset-Bundle laufen.
  static DiffFile? parseFile(String rawJson, String path) {
    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException catch (error) {
      throw FormatException(
        '$defaultAssetPath ist kein gültiges JSON: ${error.message}',
      );
    }
    if (decoded is! List) {
      throw const FormatException(
        '$defaultAssetPath muss eine JSON-Liste sein '
        '(GET /snapshots/{id}/diff/file)',
      );
    }
    for (var index = 0; index < decoded.length; index++) {
      final entry = decoded[index];
      if (entry is! Map<String, dynamic>) {
        throw FormatException(
          '$defaultAssetPath: Eintrag $index ist kein JSON-Objekt',
        );
      }
      final file = DiffFile.fromJson(entry);
      if (file.path == path) {
        return file;
      }
    }
    return null;
  }
}
