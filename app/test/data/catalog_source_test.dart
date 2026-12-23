import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/catalog_source.dart';
import 'package:app/data/engine_settings.dart';
import 'package:app/data/source_source.dart';
import 'package:app/models/catalog.dart';
import 'package:app/models/source.dart';
import 'package:app/models/source_status.dart';

const String _catalogJson = '''
{
  "ok": true,
  "motor_version": "0.3.0",
  "catalog": {
    "repo": "/tmp/repo",
    "format_version": 1,
    "sources": [
      {
        "source": "/home/tohan/testdata/Testordner1",
        "tag": "testordner1",
        "snapshot_count": 2,
        "last_snapshot": {
          "id": "2026-12-23T205309",
          "time": "2026-12-23T20:53:09+01:00",
          "status": "complete",
          "parent": "2026-12-23T204737",
          "files_total": 2,
          "bytes_total": 420169,
          "new_files": 1,
          "changed_files": 1,
          "deleted_files": 1,
          "blocks_new": 1,
          "bytes_new": 198,
          "duration_ms": 6
        },
        "changes_since_last": { "new": 1, "changed": 1, "deleted": 1 },
        "entries": [
          {
            "change": "new",
            "path": "bild.jpg",
            "new_size_bytes": 40122,
            "new_modified_at": "2026-12-23T20:41:02Z",
            "is_text": null
          }
        ],
        "truncated": false,
        "entries_unknown": false
      }
    ]
  }
}
''';

class _FakeSettings implements EngineSettingsSink {
  _FakeSettings(this.settings);

  final EngineSettings settings;

  @override
  Future<EngineSettings> load() async => settings;

  @override
  Future<void> save(EngineSettings settings) async {}
}

class _FixedSourceSource implements SourceSource {
  _FixedSourceSource(this.sources);

  final List<Source> sources;

  @override
  Future<List<Source>> loadSources() async => sources;
}

/// Legt ein ausführbares Skript an, das den Motor nachahmt.
Future<File> _fakeMotor(Directory dir, String body) async {
  final file = File('${dir.path}${Platform.pathSeparator}fake-motor.sh');
  await file.writeAsString('#!/bin/sh\n$body\n');
  await Process.run('chmod', <String>['+x', file.path]);
  return file;
}

void main() {
  late Directory tempDir;
  late String repoPath;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('catalog-source-');
    repoPath = '${tempDir.path}${Platform.pathSeparator}repo';
    await Directory(repoPath).create(recursive: true);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('Antwort des Motors wird zum Katalog', () async {
    final motor = await _fakeMotor(tempDir, "cat <<'EOF'\n$_catalogJson\nEOF");
    await File('$repoPath${Platform.pathSeparator}repo.json')
        .writeAsString('{"format_version":1}');
    final source = EngineCatalogSource(
      settingsStore: _FakeSettings(
        EngineSettings(repoPath: repoPath, agentPath: 'egal'),
      ),
      pythonExecutable: motor.path,
    );
    final catalog = await source.loadCatalog();
    expect(catalog.sources, hasLength(1));
    expect(catalog.sources.single.lastSnapshot?.id, '2026-12-23T205309');
    expect(catalog.sources.single.entries.single.path, 'bild.jpg');
    expect(catalog.sources.single.entries.single.isText, isNull);
  });

  test('ohne Repo wird der Motor nicht gestartet', () async {
    final marker = File('${tempDir.path}${Platform.pathSeparator}gestartet');
    final motor = await _fakeMotor(
      tempDir,
      'echo gestartet > "${marker.path}"\necho "{}"',
    );
    final source = EngineCatalogSource(
      settingsStore: _FakeSettings(
        EngineSettings(repoPath: repoPath, agentPath: 'egal'),
      ),
      pythonExecutable: motor.path,
    );
    final catalog = await source.loadCatalog();
    expect(catalog.sources, isEmpty);
    expect(await marker.exists(), isFalse);
  });

  test('Fehler des Motors wird im Klartext gemeldet', () async {
    final motor = await _fakeMotor(
      tempDir,
      r'''echo '{"ok": false, "error": "Kein Repo unter /tmp/x"}'
exit 2''',
    );
    await File('$repoPath${Platform.pathSeparator}repo.json')
        .writeAsString('{"format_version":1}');
    final source = EngineCatalogSource(
      settingsStore: _FakeSettings(
        EngineSettings(repoPath: repoPath, agentPath: 'egal'),
      ),
      pythonExecutable: motor.path,
    );
    await expectLater(
      source.loadCatalog(),
      throwsA(
        isA<CatalogError>().having(
          (error) => error.message,
          'message',
          contains('Kein Repo'),
        ),
      ),
    );
  });

  test('parseCatalog trennt Erfolg und Fehler', () {
    expect(parseCatalog(_catalogJson).sources, hasLength(1));
    expect(
      () => parseCatalog('{"ok": false, "error": "GESPERRT"}'),
      throwsA(isA<CatalogError>()),
    );
    expect(() => parseCatalog('<html>'), throwsA(isA<CatalogError>()));
    expect(() => parseCatalog('{"ok": true}'), throwsA(isA<CatalogError>()));
  });

  test('Läufe entstehen nur für Quellen mit Snapshot', () {
    final catalog = parseCatalog(_catalogJson);
    const matched = Source(
      id: 'testordner1',
      kind: SourceKind.local,
      path: '/home/tohan/testdata/Testordner1',
    );
    const other = Source(
      id: 'nie-gesichert',
      kind: SourceKind.local,
      path: '/home/tohan/anderer-Ordner',
    );
    final jobs = jobsFromCatalog(catalog, <Source>[matched, other]);
    expect(jobs, hasLength(1));
    final job = jobs.single;
    expect(job.sourceId, 'testordner1');
    expect(job.id, '2026-12-23T205309');
    expect(job.result?.newFiles, 1);
    expect(job.result?.bytesTransferred, 198); // neu geschriebene Bytes
    expect(job.result?.durationMs, 6);

    final status = SourceStatus.fromJobs(matched, jobs);
    expect(status.hasRun, isTrue);
    expect(status.lastSnapshotId, '2026-12-23T205309');
    expect(status.changedFiles, 1);

    // Ohne Lauf bleibt die Karte bei „Noch keine Sicherung".
    final empty = SourceStatus.fromJobs(other, jobs);
    expect(empty.hasRun, isFalse);
  });

  test('Änderungsliste kommt aus dem Katalog', () {
    final catalog = parseCatalog(_catalogJson);
    const source = Source(
      id: 'testordner1',
      kind: SourceKind.local,
      path: '/home/tohan/testdata/Testordner1/',
    );
    final diffs = diffsFromCatalog(catalog, <Source>[source]);
    expect(diffs, hasLength(1));
    final diff = diffs.single;
    expect(diff.sourceId, 'testordner1');
    expect(diff.toSnapshotId, '2026-12-23T205309');
    expect(diff.fromSnapshotId, '2026-12-23T204737');
    expect(diff.newCount, 1);
    expect(diff.changedCount, 1);
    expect(diff.deletedCount, 1);
    expect(diff.entries.single.path, 'bild.jpg');
  });

  test('leerer Katalog ergibt keine Läufe und keine Änderungen', () {
    const source = Source(
      id: 'x',
      kind: SourceKind.local,
      path: '/home/tohan/x',
    );
    final sources = _FixedSourceSource(const <Source>[source]);
    expect(sources.sources, hasLength(1));
    expect(jobsFromCatalog(Catalog.empty, sources.sources), isEmpty);
    expect(diffsFromCatalog(Catalog.empty, sources.sources), isEmpty);
  });
}
