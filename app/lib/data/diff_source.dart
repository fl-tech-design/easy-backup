import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../models/diff.dart';

/// Woher die Änderungsliste kommt (Ticket #4).
///
/// Heute: Mock-Datei im App-Paket, später `GET /snapshots/{id}/diff` der
/// Gegenseite. Die Antwort ist je Quelle ein [Diff] – deshalb liefert die
/// Schnittstelle eine Liste (eine Quelle kann mehrere Stände haben).
abstract interface class DiffSource {
  /// Lädt die Änderungen aller Quellen. Wirft bei kaputten Daten eine
  /// [FormatException], damit die UI ihren Fehlerzustand zeigt.
  Future<List<Diff>> loadDiffs();
}

/// Liest die Änderungen aus `assets/mock/diffs.json`.
///
/// Der Dateiinhalt ist eine JSON-Liste von `Diff`-Objekten – derselbe Aufbau
/// wie die Live-Antwort von `GET /snapshots/{id}/diff`, nur als Liste.
class DiffRepository implements DiffSource {
  DiffRepository({
    Future<String> Function()? readJson,
    this.assetPath = defaultAssetPath,
  }) : _readJson = readJson ?? (() => rootBundle.loadString(assetPath));

  /// Pfad der Mock-Datei im App-Paket.
  static const String defaultAssetPath = 'assets/mock/diffs.json';

  final String assetPath;
  final Future<String> Function() _readJson;

  @override
  Future<List<Diff>> loadDiffs() async {
    final raw = await _readJson();
    return parseDiffs(raw);
  }

  /// Wertet den Dateiinhalt aus – getrennt vom Lesen, damit Tests ohne
  /// Asset-Bundle laufen.
  static List<Diff> parseDiffs(String rawJson) {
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
        '$defaultAssetPath muss eine JSON-Liste sein (GET /snapshots/{id}/diff)',
      );
    }
    final diffs = <Diff>[];
    for (var index = 0; index < decoded.length; index++) {
      final entry = decoded[index];
      if (entry is! Map<String, dynamic>) {
        throw FormatException(
          '$defaultAssetPath: Eintrag $index ist kein JSON-Objekt',
        );
      }
      diffs.add(Diff.fromJson(entry));
    }
    return diffs;
  }
}
