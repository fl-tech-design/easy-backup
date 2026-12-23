import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../models/target.dart';

/// Woher die Ziel-Liste kommt.
///
/// Heute: Mock-Datei im App-Paket. Später: HTTP-JSON der Gegenseite
/// (`GET /targets`). Laut `docs/api.md` ist dieser Wechsel nur ein Austausch
/// der Datenquelle – die Screens bleiben gleich. Deshalb ist die Quelle eine
/// eigene Schnittstelle.
abstract interface class TargetSource {
  /// Lädt alle Ziel-Datenträger. Wirft bei kaputten Daten eine
  /// [FormatException], damit die UI ihren Fehlerzustand zeigt.
  Future<List<Target>> loadTargets();
}

/// Liest die Ziele aus `assets/mock/targets.json`.
///
/// Der Dateiinhalt ist eine JSON-Liste von `Target`-Objekten – derselbe
/// Aufbau wie die Live-Antwort von `GET /targets`.
class TargetRepository implements TargetSource {
  TargetRepository({
    Future<String> Function()? readJson,
    this.assetPath = defaultAssetPath,
  }) : _readJson = readJson ?? (() => rootBundle.loadString(assetPath));

  /// Pfad der Mock-Datei im App-Paket.
  static const String defaultAssetPath = 'assets/mock/targets.json';

  final String assetPath;
  final Future<String> Function() _readJson;

  @override
  Future<List<Target>> loadTargets() async {
    final raw = await _readJson();
    return parseTargets(raw);
  }

  /// Wertet den Dateiinhalt aus – getrennt vom Lesen, damit Tests ohne
  /// Asset-Bundle laufen.
  static List<Target> parseTargets(String rawJson) {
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
        '$defaultAssetPath muss eine JSON-Liste sein (GET /targets)',
      );
    }
    final targets = <Target>[];
    for (var index = 0; index < decoded.length; index++) {
      final entry = decoded[index];
      if (entry is! Map<String, dynamic>) {
        throw FormatException(
          '$defaultAssetPath: Eintrag $index ist kein JSON-Objekt',
        );
      }
      targets.add(Target.fromJson(entry));
    }
    return targets;
  }
}
