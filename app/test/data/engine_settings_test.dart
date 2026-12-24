import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/engine_settings.dart';

void main() {
  late Directory tempDir;
  late File file;
  late EngineSettingsStore store;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('engine-settings-');
    file = File('${tempDir.path}${Platform.pathSeparator}engine.json');
    store = EngineSettingsStore(file: file);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('ohne Datei gelten Host und Zielordner als Vorgabe', () async {
    final settings = await store.load();
    expect(settings.host, EngineSettings.defaultHost);
    expect(settings.folder, EngineSettings.defaultFolder);
    expect(
      settings.remoteTargetFor(r'E:\'),
      '${EngineSettings.defaultHost}:/E:/Backup 01',
    );
    // Repo und Motor werden aufgelöst, damit die Oberfläche Pfade anzeigen kann.
    expect(settings.repoPath.isNotEmpty, isTrue);
    expect(settings.agentPath.isNotEmpty, isTrue);
  });

  test('gespeicherte Werte werden wieder gelesen', () async {
    await store.save(
      const EngineSettings(host: 'aihq01-server-host', folder: 'Backup 01'),
    );
    final settings = await store.load();
    expect(settings.host, 'aihq01-server-host');
    expect(settings.folder, 'Backup 01');
    expect(
      settings.remoteTargetFor(r'C:\'),
      'aihq01-server-host:/C:/Backup 01',
    );
    expect(await file.exists(), isTrue);
    final raw = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    expect(raw['folder'], 'Backup 01');
    expect(raw.containsKey('saved_at'), isTrue);
  });

  test('Laufwerksbuchstabe kommt aus dem gewählten Ziel', () {
    const settings = EngineSettings(folder: 'Backup 01');
    expect(settings.remoteTargetFor(r'E:\'), 'aihq01-server-host:/E:/Backup 01');
    expect(settings.remoteTargetFor('C:'), 'aihq01-server-host:/C:/Backup 01');
    expect(settings.remoteTargetFor(r'e:\'), 'aihq01-server-host:/E:/Backup 01');
    expect(EngineSettings.driveLetterOf(r'L:\'), 'L');
    // Unbekanntes Laufwerk wird nicht geraten.
    expect(EngineSettings.driveLetterOf(''), '');
    expect(EngineSettings.driveLetterOf('irgendwas'), '');
  });

  test('kaputte Datei führt auf die Vorgaben zurück', () async {
    await file.parent.create(recursive: true);
    await file.writeAsString('{kein json');
    final settings = await store.load();
    expect(settings.host, EngineSettings.defaultHost);
    expect(settings.folder, EngineSettings.defaultFolder);
  });

  test('leere Felder in der Datei fallen auf die Vorgaben zurück', () async {
    await file.parent.create(recursive: true);
    await file.writeAsString('{"host":"","folder":"  "}');
    final settings = await store.load();
    expect(settings.host, EngineSettings.defaultHost);
    expect(settings.folder, EngineSettings.defaultFolder);
  });
}
