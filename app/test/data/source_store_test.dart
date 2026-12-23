import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/source_store.dart';
import 'package:app/models/source.dart';

void main() {
  late Directory tempDir;
  late File file;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('easy_backup_sources_');
    file = File('${tempDir.path}${Platform.pathSeparator}sources.json');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('ohne Datei gibt es keine eigene Liste', () async {
    expect(await SourceStore(file: file).loadSources(), isNull);
  });

  test('Quelle + Zuordnung überleben einen Neustart', () async {
    const source = Source(
      id: 'k-backup',
      kind: SourceKind.local,
      path: '/x',
      host: 'SOUNDSTATION',
      targetId: 'budisc',
    );
    await SourceStore(file: file).saveSources(<Source>[source]);

    final again = await SourceStore(file: file).loadSources();

    expect(again, isNotNull);
    expect(again!.single.id, 'k-backup');
    expect(again.single.targetId, 'budisc');
    expect(again.single.host, 'SOUNDSTATION');
  });

  test('schreibt eine JSON-Liste ohne temp-Rest', () async {
    await SourceStore(file: file).saveSources(const <Source>[
      Source(id: 'wsl-home', kind: SourceKind.remote, path: '/home/tohan'),
    ]);

    final decoded = jsonDecode(await file.readAsString()) as List<dynamic>;
    expect(decoded, hasLength(1));
    expect((decoded.single as Map<String, dynamic>)['id'], 'wsl-home');
    expect(
      (decoded.single as Map<String, dynamic>)['target_id'],
      isNull,
    );
    expect(await File('${file.path}.tmp').exists(), isFalse);
  });

  test('leere Liste bleibt eine leere Liste', () async {
    await SourceStore(file: file).saveSources(const <Source>[]);

    expect(await SourceStore(file: file).loadSources(), isEmpty);
  });

  test('kaputte Datei ergibt keine eigene Liste statt Absturz', () async {
    await file.writeAsString('{kaputt');

    expect(await SourceStore(file: file).loadSources(), isNull);
  });

  test('leere Datei ergibt keine eigene Liste', () async {
    await file.writeAsString('   ');

    expect(await SourceStore(file: file).loadSources(), isNull);
  });

  test('falscher Eintragstyp ergibt keine eigene Liste', () async {
    await file.writeAsString('["k-backup"]');

    expect(await SourceStore(file: file).loadSources(), isNull);
  });

  test('Eintrag ohne Pfad ergibt keine eigene Liste', () async {
    await file.writeAsString('[{"id": "x", "kind": "local", "origin": {}}]');

    expect(await SourceStore(file: file).loadSources(), isNull);
  });

  test('fehlendes Verzeichnis wird angelegt', () async {
    final nested = File(
      '${tempDir.path}${Platform.pathSeparator}a'
      '${Platform.pathSeparator}b'
      '${Platform.pathSeparator}sources.json',
    );

    await SourceStore(file: nested)
        .saveSources(const <Source>[
          Source(id: 'x', kind: SourceKind.local, path: '/x'),
        ]);

    expect(await nested.exists(), isTrue);
  });

  test('Standard-Ablageort heißt easy_backup/sources.json', () {
    expect(
      SourceStore().file.path,
      endsWith(
        '${Platform.pathSeparator}easy_backup'
        '${Platform.pathSeparator}sources.json',
      ),
    );
  });
}
