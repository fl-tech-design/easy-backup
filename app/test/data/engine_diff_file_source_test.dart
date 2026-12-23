import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/catalog_source.dart';
import 'package:app/data/engine_diff_file_source.dart';
import 'package:app/data/engine_settings.dart';
import 'package:app/models/diff_file.dart';

const String _reply = '''
{"ok":true,"motor_version":"0.4.0","diff_file":{"path":"Notizen-1.txt","mode":"text",
"from_snapshot_id":"2026-12-23T233028","to_snapshot_id":"2026-12-23T233531","context":5,
"old":{"size_bytes":169,"modified_at":"2026-12-23T19:42:03Z"},
"new":{"size_bytes":239,"modified_at":"2026-12-23T23:30:00Z"},
"lines":[{"op":" ","old_line":4,"new_line":4,"text":"Kontext"},
{"op":"-","old_line":5,"new_line":null,"text":"alt"},
{"op":"+","old_line":null,"new_line":5,"text":"neu"}],"truncated":false}}
''';

class _Settings implements EngineSettingsSink {
  @override
  Future<EngineSettings> load() async =>
      const EngineSettings(repoPath: '/tmp/repo', agentPath: 'egal');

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
    tempDir = await Directory.systemTemp.createTemp('diff-file-source-');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('Vergleich des Motors wird zum DiffFile', () async {
    final args = File('${tempDir.path}${Platform.pathSeparator}args.txt');
    final motor = await _fakeMotor(
      tempDir,
      'printf "%s " "\$@" > "${args.path}"\n'
      "cat <<'EOF'\n$_reply\nEOF",
    );
    final source = EngineDiffFileSource(
      settingsStore: _Settings(),
      pythonExecutable: motor.path,
    );
    final file = await source.loadFile(
      'Notizen-1.txt',
      snapshotId: '2026-12-23T233531',
      againstSnapshotId: '2026-12-23T233028',
    );
    expect(file, isNotNull);
    expect(file!.mode, DiffFileMode.text);
    expect(file.oldSizeBytes, 169);
    expect(file.newSizeBytes, 239);
    expect(file.lines, hasLength(3));
    expect(file.lines[1].op, DiffLineOp.removed);
    expect(file.lines[1].oldLine, 5);
    expect(file.lines[2].newLine, 5);
    expect(file.truncated, isFalse);

    final passed = await args.readAsString();
    expect(passed, contains('diff-file'));
    expect(passed, contains('--snapshot 2026-12-23T233531'));
    expect(passed, contains('--against 2026-12-23T233028'));
    expect(passed, contains('--path Notizen-1.txt'));
  });


  test('PATH_NOT_FOUND ergibt null statt Fehler', () async {
    final motor = await _fakeMotor(
      tempDir,
      r'''echo '{"ok": false, "code": "PATH_NOT_FOUND", "error": "Pfad fehlt"}'
exit 2''',
    );
    final source = EngineDiffFileSource(
      settingsStore: _Settings(),
      pythonExecutable: motor.path,
    );
    expect(
      await source.loadFile('weg.txt', snapshotId: '2026-12-23T233531'),
      isNull,
    );
  });

  test('anderer Motorfehler wird im Klartext gemeldet', () async {
    final motor = await _fakeMotor(
      tempDir,
      r'''echo '{"ok": false, "error": "Snapshot 2026-01-01T000000 gibt es nicht."}'
exit 2''',
    );
    final source = EngineDiffFileSource(
      settingsStore: _Settings(),
      pythonExecutable: motor.path,
    );
    await expectLater(
      source.loadFile('a.txt', snapshotId: '2026-01-01T000000'),
      throwsA(
        isA<CatalogError>().having(
          (error) => error.message,
          'message',
          contains('gibt es nicht'),
        ),
      ),
    );
  });

  test('ohne Snapshot wird der Motor nicht gestartet', () async {
    final marker = File('${tempDir.path}${Platform.pathSeparator}gestartet');
    final motor = await _fakeMotor(
      tempDir,
      'echo gestartet > "${marker.path}"\necho "{}"',
    );
    final source = EngineDiffFileSource(
      settingsStore: _Settings(),
      pythonExecutable: motor.path,
    );
    expect(await source.loadFile('a.txt'), isNull);
    expect(await marker.exists(), isFalse);
  });

  test('kaputte Antwort ist ein Fehler, kein stilles Nichts', () async {
    final motor = await _fakeMotor(tempDir, 'echo "kein json"');
    final source = EngineDiffFileSource(
      settingsStore: _Settings(),
      pythonExecutable: motor.path,
    );
    await expectLater(
      source.loadFile('a.txt', snapshotId: '2026-12-23T233531'),
      throwsA(isA<CatalogError>()),
    );
  });
}
