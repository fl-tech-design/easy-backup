import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/selection_store.dart';

void main() {
  late Directory tempDir;
  late File file;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('easy_backup_selection_');
    file = File(
      '${tempDir.path}${Platform.pathSeparator}selection.json',
    );
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('ohne Datei gibt es keine Auswahl', () async {
    expect(await SelectionStore(file: file).loadSelectedId(), isNull);
  });

  test('Auswahl überlebt einen Neustart (neue Instanz, gleiche Datei)',
      () async {
    await SelectionStore(file: file).saveSelectedId('budisc');

    expect(await SelectionStore(file: file).loadSelectedId(), 'budisc');
  });

  test('schreibt target_id und saved_at, ohne temp-Rest', () async {
    await SelectionStore(file: file).saveSelectedId('tera-t2');

    final decoded =
        jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    expect(decoded['target_id'], 'tera-t2');
    expect(decoded['saved_at'], isA<String>());
    expect(await File('${file.path}.tmp').exists(), isFalse);
  });

  test('kaputte Datei ergibt keine Auswahl statt Absturz', () async {
    await file.writeAsString('{kaputt');

    expect(await SelectionStore(file: file).loadSelectedId(), isNull);
  });

  test('leere Datei ergibt keine Auswahl', () async {
    await file.writeAsString('   ');

    expect(await SelectionStore(file: file).loadSelectedId(), isNull);
  });

  test('falscher Typ in target_id ergibt keine Auswahl', () async {
    await file.writeAsString('{"target_id": 42}');

    expect(await SelectionStore(file: file).loadSelectedId(), isNull);
  });

  test('fehlendes Verzeichnis wird angelegt', () async {
    final nested = File(
      '${tempDir.path}${Platform.pathSeparator}a'
      '${Platform.pathSeparator}b'
      '${Platform.pathSeparator}selection.json',
    );

    await SelectionStore(file: nested).saveSelectedId('budisc');

    expect(await nested.exists(), isTrue);
  });

  test('Standard-Ablageort heißt easy_backup/selection.json', () {
    expect(
      SelectionStore.defaultFile().path,
      endsWith(
        '${Platform.pathSeparator}easy_backup'
        '${Platform.pathSeparator}selection.json',
      ),
    );
  });
}
