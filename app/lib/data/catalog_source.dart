import 'dart:convert';
import 'dart:io';

import '../models/catalog.dart';
import '../models/diff.dart';
import '../models/job.dart';
import '../models/source.dart';
import 'diff_source.dart';
import 'engine_settings.dart';
import 'job_source.dart';
import 'source_source.dart';
import 'source_store.dart';

/// Fehler der Katalog-Anbindung – Klartext für die Oberfläche.
///
/// Kein [FormatException], damit die Screens den Grund unverändert anzeigen
/// („Motor nicht aufrufbar", „Kein Repo unter …").
class CatalogError implements Exception {
  CatalogError(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Woher der Katalog kommt (Ticket #11).
///
/// Heute: der Motor als Unterprozess (`catalog --json`). Die Schnittstelle
/// bleibt, wenn später eine HTTP-Gegenseite antwortet (`docs/api.md`).
abstract interface class CatalogSource {
  Future<Catalog> loadCatalog();
}

/// Ruft `agent/main.py catalog --repo … --json` auf und wertet die Antwort aus.
class EngineCatalogSource implements CatalogSource {
  EngineCatalogSource({
    EngineSettingsSink? settingsStore,
    String? pythonExecutable,
  })  : settingsStore = settingsStore ?? EngineSettingsStore(),
        pythonExecutable =
            pythonExecutable ?? (Platform.isWindows ? 'python' : 'python3');

  final EngineSettingsSink settingsStore;
  final String pythonExecutable;

  @override
  Future<Catalog> loadCatalog() async {
    final settings = await settingsStore.load();
    final repoFile = File(
      '${settings.repoPath}${Platform.pathSeparator}repo.json',
    );
    // Ohne Repo gibt es keine Läufe. Das ist kein Fehler, sondern der Zustand
    // „noch keine Sicherung" – der Motor würde hier nur „init nötig" melden.
    if (!await repoFile.exists()) {
      return Catalog.empty;
    }
    final ProcessResult result;
    try {
      result = await Process.run(pythonExecutable, <String>[
        settings.agentPath,
        'catalog',
        '--repo',
        settings.repoPath,
        '--json',
      ]);
    } on ProcessException catch (error) {
      throw CatalogError('Motor nicht aufrufbar: ${error.message}');
    }
    final stdout = result.stdout is String ? result.stdout as String : '';
    if (result.exitCode != 0) {
      throw CatalogError(_failureText(result, stdout));
    }
    return parseCatalog(stdout);
  }

  /// Grund des Fehlschlags: Antwort des Motors, sonst die letzte stderr-Zeile.
  static String _failureText(ProcessResult result, String stdout) {
    try {
      final decoded = jsonDecode(stdout);
      if (decoded is Map<String, dynamic>) {
        final message = decoded['error'];
        if (message is String && message.trim().isNotEmpty) {
          return message;
        }
      }
    } on FormatException {
      // kein JSON → unten weiter
    }
    final stderr = result.stderr is String ? (result.stderr as String) : '';
    final lines = stderr.trim().split('\n');
    if (lines.isNotEmpty && lines.first.trim().isNotEmpty) {
      return lines.first.trim();
    }
    return 'Der Motor endete mit Code ${result.exitCode}.';
  }
}

/// Wertet die Antwort des Motors aus – getrennt vom Aufruf, damit prüfbar.
Catalog parseCatalog(String rawJson) {
  final Object? decoded;
  try {
    decoded = jsonDecode(rawJson);
  } on FormatException catch (error) {
    throw CatalogError('Katalog ist kein gültiges JSON: ${error.message}');
  }
  if (decoded is! Map<String, dynamic>) {
    throw CatalogError('Katalog muss ein JSON-Objekt sein.');
  }
  if (decoded['ok'] != true) {
    final message = decoded['error'];
    throw CatalogError(
      message is String && message.trim().isNotEmpty
          ? message
          : 'Der Motor hat keinen Katalog geliefert.',
    );
  }
  final catalog = decoded['catalog'];
  if (catalog is! Map<String, dynamic>) {
    throw CatalogError('Antwort ohne "catalog".');
  }
  try {
    return Catalog.fromJson(catalog);
  } on FormatException catch (error) {
    throw CatalogError(error.message);
  }
}

/// Baut aus dem Katalog die Läufe, die die Status-Karte braucht.
///
/// Ein Lauf entsteht **nur** aus einem echten Snapshot des Repos; fehlt er,
/// gibt es keinen Eintrag und die Karte zeigt „Noch keine Sicherung".
/// `bytes_transferred` ist `bytes_new`: die im Lauf **neu geschriebenen** Bytes
/// – die Quellgröße wäre etwas anderes und würde die Karte falsch beschriften.
List<Job> jobsFromCatalog(Catalog catalog, List<Source> sources) {
  final jobs = <Job>[];
  for (final source in sources) {
    final entry = catalog.forPath(source.path);
    final last = entry?.lastSnapshot;
    final time = last?.time;
    if (entry == null || last == null || time == null) {
      continue;
    }
    jobs.add(
      Job(
        id: last.id,
        sourceId: source.id,
        mode: JobMode.backup,
        state: JobState.done,
        startedAt: time,
        result: JobResult(
          snapshotId: last.id,
          newFiles: last.newFiles,
          changedFiles: last.changedFiles,
          deletedFiles: last.deletedFiles,
          bytesTransferred: last.bytesNew,
          durationMs: last.durationMs,
          wroteAnything: true,
        ),
      ),
    );
  }
  return jobs;
}

/// Baut aus dem Katalog die Änderungsliste des letzten Laufs je Quelle.
///
/// `entries` kommt aus den Manifesten; `entriesUnknown` heißt: die Liste fehlt,
/// die Zahlen (`counts`) stehen trotzdem. Es wird nichts ergänzt.
List<Diff> diffsFromCatalog(Catalog catalog, List<Source> sources) {
  final diffs = <Diff>[];
  for (final source in sources) {
    final entry = catalog.forPath(source.path);
    final last = entry?.lastSnapshot;
    if (entry == null || last == null) {
      continue;
    }
    diffs.add(
      Diff(
        sourceId: source.id,
        fromSnapshotId: last.parent,
        toSnapshotId: last.id,
        newCount: entry.newFiles,
        changedCount: entry.changedFiles,
        deletedCount: entry.deletedFiles,
        entries: entry.entries,
        truncated: entry.truncated,
      ),
    );
  }
  return diffs;
}

/// Quellen für die echten Daten: erst die eigene Ablage (`sources.json`),
/// sonst die Mock-Liste – dieselbe Regel wie im Quellen-Screen.
class StoredSourceSource implements SourceSource {
  StoredSourceSource({SourceSink? store, SourceSource? fallback})
      : store = store ?? SourceStore(),
        fallback = fallback ?? SourceRepository();

  final SourceSink store;
  final SourceSource fallback;

  @override
  Future<List<Source>> loadSources() async {
    final stored = await store.loadSources();
    return stored ?? await fallback.loadSources();
  }
}

/// `JobSource` auf echten Repo-Daten (Ticket #11).
class CatalogJobSource implements JobSource {
  CatalogJobSource({required this.catalogSource, required this.sources});

  final CatalogSource catalogSource;
  final SourceSource sources;

  @override
  Future<List<Job>> loadJobs() async {
    final catalog = await catalogSource.loadCatalog();
    return jobsFromCatalog(catalog, await sources.loadSources());
  }
}

/// `DiffSource` auf echten Repo-Daten (Ticket #11).
class CatalogDiffSource implements DiffSource {
  CatalogDiffSource({required this.catalogSource, required this.sources});

  final CatalogSource catalogSource;
  final SourceSource sources;

  @override
  Future<List<Diff>> loadDiffs() async {
    final catalog = await catalogSource.loadCatalog();
    return diffsFromCatalog(catalog, await sources.loadSources());
  }
}
