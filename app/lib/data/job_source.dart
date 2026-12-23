import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../models/job.dart';

/// Woher die Job-Liste kommt – Grundlage der Status-Karte einer Quelle.
///
/// Heute: Mock-Datei im App-Paket, später `GET /jobs` der Gegenseite.
abstract interface class JobSource {
  /// Lädt alle Läufe (neueste zuerst oder unsortiert – die Auswertung sucht
  /// selbst den neuesten je Quelle). Wirft bei kaputten Daten eine
  /// [FormatException].
  Future<List<Job>> loadJobs();
}

/// Liest die Läufe aus `assets/mock/jobs.json`.
class JobRepository implements JobSource {
  JobRepository({
    Future<String> Function()? readJson,
    this.assetPath = defaultAssetPath,
  }) : _readJson = readJson ?? (() => rootBundle.loadString(assetPath));

  /// Pfad der Mock-Datei im App-Paket.
  static const String defaultAssetPath = 'assets/mock/jobs.json';

  final String assetPath;
  final Future<String> Function() _readJson;

  @override
  Future<List<Job>> loadJobs() async {
    final raw = await _readJson();
    return parseJobs(raw);
  }

  /// Wertet den Dateiinhalt aus – getrennt vom Lesen, damit Tests ohne
  /// Asset-Bundle laufen.
  static List<Job> parseJobs(String rawJson) {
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
        '$defaultAssetPath muss eine JSON-Liste sein (GET /jobs)',
      );
    }
    final jobs = <Job>[];
    for (var index = 0; index < decoded.length; index++) {
      final entry = decoded[index];
      if (entry is! Map<String, dynamic>) {
        throw FormatException(
          '$defaultAssetPath: Eintrag $index ist kein JSON-Objekt',
        );
      }
      jobs.add(Job.fromJson(entry));
    }
    return jobs;
  }
}
