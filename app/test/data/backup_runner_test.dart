import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/backup_runner.dart';
import 'package:app/data/engine_settings.dart';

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
    tempDir = await Directory.systemTemp.createTemp('backup-runner-');
    repoPath = '${tempDir.path}${Platform.pathSeparator}repo';
    await Directory(repoPath).create(recursive: true);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('Antwort des Motors wird zu einem Ergebnis', () async {
    final motor = await _fakeMotor(tempDir, r'''
echo '{"ok":true,"snapshot":{"id":"2026-12-23T210000","stats":{"files":2,"bytes":420169,"blocks_new":2,"bytes_new":420169,"duration_s":0.5,"files_new":2,"files_changed":0,"files_deleted":0}},"transfer":{"files":6,"bytes":46400,"remote":"aihq01-server-host:/E:/Backup 01"}}'
''');
    final runner = EngineBackupRunner(pythonExecutable: motor.path);
    final outcome = await runner.run(
      sourcePath: '/home/tohan/testdata/Testordner1',
      settings: EngineSettings(repoPath: repoPath, agentPath: 'egal'),
      mount: r'E:\',
    );
    expect(outcome.ok, isTrue);
    expect(outcome.snapshotId, '2026-12-23T210000');
    expect(outcome.files, 2);
    expect(outcome.blocksNew, 2);
    expect(outcome.remote, 'aihq01-server-host:/E:/Backup 01');
    expect(outcome.lines.first.contains('Snapshot'), isTrue);
  });

  test('Fehler des Motors wird nicht verschluckt', () async {
    final motor = await _fakeMotor(tempDir, r'''
echo '{"ok":false,"error":"Repo ist gesperrt durch pid=1"}'
exit 3
''');
    final runner = EngineBackupRunner(pythonExecutable: motor.path);
    final outcome = await runner.run(
      sourcePath: '/home/tohan/testdata/Testordner1',
      settings: EngineSettings(repoPath: repoPath, agentPath: 'egal'),
      mount: r'E:\',
    );
    expect(outcome.ok, isFalse);
    expect(outcome.error, contains('gesperrt'));
    expect(outcome.lines.first, contains('fehlgeschlagen'));
  });

  test('Kurzname wird aus dem Ordnernamen gebildet', () {
    expect(EngineBackupRunner.tagFor('/home/tohan/Testordner1'), 'testordner1');
    expect(EngineBackupRunner.tagFor('/home/tohan/Mein Ordner!'), 'mein-ordner');
    expect(EngineBackupRunner.tagFor('/'), 'quelle');
  });
}
