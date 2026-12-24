import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/catalog_source.dart';
import 'package:app/data/engine_settings.dart';
import 'package:app/data/engine_target_source.dart';
import 'package:app/models/target.dart';

const String _reply = '''
{"ok":true,"motor_version":"0.5.0","targets":[
{"id":"drive-e","label":"BUDISC (E:)","host":"SOUNDSTATION","mount":"E:\\\\",
"filesystem":"NTFS","size_bytes":2000397791232,"free_bytes":2000227913728,
"encrypted":null,"repo_present":false,"status":"uninitialized",
"checked_at":"2026-12-24T13:07:44Z"},
{"id":"drive-k","label":"4 TERA T1 (K:)","host":"SOUNDSTATION","mount":"K:\\\\",
"filesystem":"FAT32","size_bytes":2198486384640,"free_bytes":522921738240,
"encrypted":null,"repo_present":false,"status":"readonly",
"checked_at":"2026-12-24T13:07:44Z"}]}
''';

class _Settings implements EngineSettingsSink {
  _Settings(this.agentPath);

  final String agentPath;

  @override
  Future<EngineSettings> load() async => EngineSettings(agentPath: agentPath);

  @override
  Future<void> save(EngineSettings settings) async {}
}

Future<File> _fakeMotor(Directory dir, String body) async {
  final file = File('${dir.path}${Platform.pathSeparator}fake-motor.sh');
  await file.writeAsString('#!/bin/sh\n$body\n');
  await Process.run('chmod', <String>['+x', file.path]);
  return file;
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('target-source-');
  });

  tearDown(() async {
    await tempDir.delete(recursive: true);
  });

  test('Antwort des Motors wird zur Zielliste', () async {
    final motor = await _fakeMotor(tempDir, "cat <<'JSON'\n$_reply\nJSON");
    final source = EngineTargetSource(settingsStore: _Settings('egal'), pythonExecutable: motor.path);

    final targets = await source.loadTargets();

    expect(targets, hasLength(2));
    expect(targets.first.id, 'drive-e');
    expect(targets.first.displayLabel, 'BUDISC (E:)');
    expect(targets.first.filesystem, 'NTFS');
    expect(targets.first.sizeBytes, 2000397791232);
    expect(targets.first.mount, r'E:\');
    expect(targets.first.status, TargetStatus.uninitialized);
    expect(targets[1].status, TargetStatus.readonly);
    expect(targets[1].repoPresent, isFalse);
  });

  test('Fehler des Motors kommt als CatalogError', () async {
    final motor = await _fakeMotor(
      tempDir,
      "echo '{\"ok\":false,\"error\":\"SSH nicht erreichbar\"}'; exit 2",
    );
    final source = EngineTargetSource(settingsStore: _Settings('egal'), pythonExecutable: motor.path);

    await expectLater(
      source.loadTargets(),
      throwsA(isA<CatalogError>().having(
        (error) => error.message,
        'message',
        contains('SSH nicht erreichbar'),
      )),
    );
  });

  test('Antwort ohne targets ist ein Fehler', () async {
    final motor = await _fakeMotor(tempDir, "echo '{\"ok\":true}'");
    final source = EngineTargetSource(settingsStore: _Settings('egal'), pythonExecutable: motor.path);

    await expectLater(source.loadTargets(), throwsA(isA<CatalogError>()));
  });
}
