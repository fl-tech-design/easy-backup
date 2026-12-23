import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/settings_store.dart';
import 'package:app/main.dart';
import 'package:app/models/app_theme.dart';

class _MemorySettingsSink implements SettingsSink {
  _MemorySettingsSink([this.stored]);

  AppThemeMode? stored;
  int saves = 0;

  @override
  Future<AppThemeMode?> loadThemeMode() async => stored;

  @override
  Future<void> saveThemeMode(AppThemeMode mode) async {
    saves++;
    stored = mode;
  }
}

/// Scheitert beim Lesen und Schreiben – prüft den Weg ohne Absturz.
class _FailingSettingsSink implements SettingsSink {
  @override
  Future<AppThemeMode?> loadThemeMode() async =>
      throw const FileSystemException('keine Rechte');

  @override
  Future<void> saveThemeMode(AppThemeMode mode) async =>
      throw const FileSystemException('keine Rechte');
}

MaterialApp _app(WidgetTester tester) =>
    tester.widget<MaterialApp>(find.byType(MaterialApp));

Future<void> _pump(WidgetTester tester, SettingsSink sink) async {
  tester.view.physicalSize = const Size(1400, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(EasyBackupApp(settings: sink));
  // Kein pumpAndSettle: die Screens laden Dateien/Assets, was im Test-Fake-Async
  // nie fertig wird. Für das Erscheinungsbild genügen einzelne Frames.
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('startet dunkel und schaltet auf hell um', (tester) async {
    final sink = _MemorySettingsSink();
    await _pump(tester, sink);

    expect(_app(tester).themeMode, ThemeMode.dark);
    expect(find.byTooltip('Hell umschalten'), findsOneWidget);

    await tester.tap(find.byKey(const Key('theme-toggle')));
    await tester.pump();
    await tester.pump();

    expect(_app(tester).themeMode, ThemeMode.light);
    expect(sink.stored, AppThemeMode.light);
    expect(sink.saves, 1);
    expect(find.byTooltip('Dunkel umschalten'), findsOneWidget);
  });

  testWidgets('gespeicherte Wahl (hell) wird beim Start übernommen',
      (tester) async {
    await _pump(tester, _MemorySettingsSink(AppThemeMode.light));

    expect(_app(tester).themeMode, ThemeMode.light);
  });

  testWidgets('nicht lesbare Einstellung: Standard dunkel bleibt',
      (tester) async {
    await _pump(tester, _FailingSettingsSink());

    expect(_app(tester).themeMode, ThemeMode.dark);

    // Umschalten klappt trotzdem – nur das Speichern scheitert still.
    await tester.tap(find.byKey(const Key('theme-toggle')));
    await tester.pump();
    await tester.pump();

    expect(_app(tester).themeMode, ThemeMode.light);
  });
}
