import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/catalog_source.dart';
import 'package:app/data/engine_settings.dart';
import 'package:app/data/engine_setup.dart';

const String _okReply = '''
{"ok":true,"setup":{"ok":true,"alias":"easy-backup-192-168-1-25",
"key":"/home/tohan/.ssh/id_ed25519_easybackup",
"steps":["Schlüssel: /home/tohan/.ssh/id_ed25519_easybackup",
"Verbindungstest: OK"]}}
''';

const String _failReply = '''
{"ok":false,"error":"Schritt am Ziel gescheitert: Zugriff verweigert"}
''';

class _MemoryEngine implements EngineSettingsSink {
  EngineSettings settings = const EngineSettings();
  int saves = 0;

  @override
  Future<EngineSettings> load() async => settings;

  @override
  Future<void> save(EngineSettings value) async {
    saves++;
    settings = value;
  }
}

Future<File> _fakeMotor(Directory dir, String body) async {
  final file = File('${dir.path}${Platform.pathSeparator}fake-motor.sh');
  await file.writeAsString('#!/bin/sh\ncat > /dev/null\n$body\n');
  await Process.run('chmod', <String>['+x', file.path]);
  return file;
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('engine-setup-');
  });

  tearDown(() async {
    await tempDir.delete(recursive: true);
  });

  test('Erfolg liefert Alias und übernimmt ihn in engine.json', () async {
    final motor = await _fakeMotor(tempDir, "cat <<'JSON'\n$_okReply\nJSON");
    final engine = _MemoryEngine();
    final runner = EngineSetupRunner(
      settingsStore: engine,
      pythonExecutable: motor.path,
    );

    final outcome = await runner.run(
      host: '192.168.1.25',
      user: 'hansp',
      password: 'geheim',
    );

    expect(outcome.ok, isTrue);
    expect(outcome.alias, 'easy-backup-192-168-1-25');
    expect(outcome.steps, hasLength(2));
    expect(engine.saves, 1);
    expect(engine.settings.host, 'easy-backup-192-168-1-25');
  });

  test('Fehler des Motors kommt als Outcome mit Klartext', () async {
    final motor = await _fakeMotor(
      tempDir,
      "cat <<'JSON'\n$_failReply\nJSON\nexit 2",
    );
    final engine = _MemoryEngine();
    final runner = EngineSetupRunner(
      settingsStore: engine,
      pythonExecutable: motor.path,
    );

    final outcome = await runner.run(
      host: '192.168.1.25',
      user: 'hansp',
      password: 'falsch',
    );

    expect(outcome.ok, isFalse);
    expect(outcome.error, contains('Zugriff verweigert'));
    expect(engine.saves, 0);
  });

  test('unlesbare Antwort ist ein CatalogError', () async {
    final motor = await _fakeMotor(tempDir, 'echo kein-json');
    final runner = EngineSetupRunner(
      settingsStore: _MemoryEngine(),
      pythonExecutable: motor.path,
    );

    await expectLater(
      runner.run(host: 'x', user: 'y', password: 'z'),
      throwsA(isA<CatalogError>()),
    );
  });
}
