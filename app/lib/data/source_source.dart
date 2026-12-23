import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../models/source.dart';

/// Woher die Quellen-Liste kommt.
///
/// Heute: Mock-Datei im App-Paket. Später: HTTP-JSON der Gegenseite
/// (`GET /sources`). Wie bei den Zielen bleibt der Screen gleich – deshalb
/// ist die Quelle eine eigene Schnittstelle.
abstract interface class SourceSource {
  /// Lädt alle Quellen. Wirft bei kaputten Daten eine [FormatException],
  /// damit die UI ihren Fehlerzustand zeigt.
  Future<List<Source>> loadSources();
}

/// Liest die Quellen aus `assets/mock/sources.json`.
///
/// Der Dateiinhalt ist eine JSON-Liste von `Source`-Objekten – derselbe
/// Aufbau wie die Live-Antwort von `GET /sources`.
class SourceRepository implements SourceSource {
  SourceRepository({
    Future<String> Function()? readJson,
    this.assetPath = defaultAssetPath,
  }) : _readJson = readJson ?? (() => rootBundle.loadString(assetPath));

  /// Pfad der Mock-Datei im App-Paket.
  static const String defaultAssetPath = 'assets/mock/sources.json';

  final String assetPath;
  final Future<String> Function() _readJson;

  @override
  Future<List<Source>> loadSources() async {
    final raw = await _readJson();
    return parseSources(raw);
  }

  /// Wertet den Dateiinhalt aus – getrennt vom Lesen, damit Tests ohne
  /// Asset-Bundle laufen.
  static List<Source> parseSources(String rawJson) {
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
        '$defaultAssetPath muss eine JSON-Liste sein (GET /sources)',
      );
    }
    final sources = <Source>[];
    for (var index = 0; index < decoded.length; index++) {
      final entry = decoded[index];
      if (entry is! Map<String, dynamic>) {
        throw FormatException(
          '$defaultAssetPath: Eintrag $index ist kein JSON-Objekt',
        );
      }
      sources.add(Source.fromJson(entry));
    }
    return sources;
  }
}
