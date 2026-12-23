import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/settings_store.dart';
import 'package:app/models/app_theme.dart';

void main() {
  late Directory tempDir;
  late File file;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('easy_backup_settings_');
    file = File('${tempDir.path}${Platform.pathSeparator}settings.json');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('ohne Datei gibt es keine Wahl (Standard bleibt dunkel)', () async {
    expect(await SettingsStore(file: file).loadThemeMode(), isNull);
  });

  test('Wahl überlebt einen Neustart', () async {
    await SettingsStore(file: file).saveThemeMode(AppThemeMode.light);

    expect(
      await SettingsStore(file: file).loadThemeMode(),
      AppThemeMode.light,
    );
  });

  test('schreibt theme_mode und saved_at, ohne temp-Rest', () async {
    await SettingsStore(file: file).saveThemeMode(AppThemeMode.dark);

    final decoded = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    expect(decoded['theme_mode'], 'dark');
    expect(decoded['saved_at'], isA<String>());
    expect(await File('${file.path}.tmp').exists(), isFalse);
  });

  test('kaputte Datei ergibt keine Wahl statt Absturz', () async {
    await file.writeAsString('{kaputt');

    expect(await SettingsStore(file: file).loadThemeMode(), isNull);
  });

  test('leere Datei ergibt keine Wahl', () async {
    await file.writeAsString('  ');

    expect(await SettingsStore(file: file).loadThemeMode(), isNull);
  });

  test('unbekannter Wert ergibt keine Wahl', () async {
    await file.writeAsString('{"theme_mode": "neon"}');

    expect(await SettingsStore(file: file).loadThemeMode(), isNull);
  });

  test('falscher Typ ergibt keine Wahl', () async {
    await file.writeAsString('{"theme_mode": 3}');

    expect(await SettingsStore(file: file).loadThemeMode(), isNull);
  });

  test('fehlendes Verzeichnis wird angelegt', () async {
    final nested = File(
      '${tempDir.path}${Platform.pathSeparator}a'
      '${Platform.pathSeparator}b'
      '${Platform.pathSeparator}settings.json',
    );

    await SettingsStore(file: nested).saveThemeMode(AppThemeMode.light);

    expect(await nested.exists(), isTrue);
  });

  test('Standard-Ablageort heißt easy_backup/settings.json', () {
    expect(
      SettingsStore().file.path,
      endsWith(
        '${Platform.pathSeparator}easy_backup'
        '${Platform.pathSeparator}settings.json',
      ),
    );
  });
}
