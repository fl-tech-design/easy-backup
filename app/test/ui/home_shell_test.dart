import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/target_source.dart';
import 'package:app/main.dart';
import 'package:app/models/target.dart';

/// Ziele für den Rahmen-Test: kein SSH, keine Liste.
class _NoTargets implements TargetSource {
  @override
  Future<List<Target>> loadTargets() async => const <Target>[];
}

void main() {
  testWidgets('Navigationsschiene führt von den Quellen zu den Zielen',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // `pump` statt `pumpAndSettle`: die Screens laden echte Dateien/Assets,
    // was im Test-Fake-Async nie fertig wird – der Ladezustand genügt.
    await tester.pumpWidget(EasyBackupApp(targetSource: _NoTargets()));
    await tester.pump();

    expect(find.byKey(const Key('home-rail')), findsOneWidget);
    // Quellen stehen zuoberst – dort startet die App (GUI 0.9.0).
    expect(find.text('Backup-Quellen'), findsOneWidget);
    expect(find.text('Backup-Ziel wählen'), findsNothing);

    await tester.tap(find.text('Ziele'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Backup-Ziel wählen'), findsOneWidget);
    expect(find.text('Backup-Quellen'), findsNothing);

    await tester.tap(find.text('Quellen'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Backup-Quellen'), findsOneWidget);
  });

  testWidgets('Navigationsschiene führt zu den Änderungen', (tester) async {
    tester.view.physicalSize = const Size(1400, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(EasyBackupApp(targetSource: _NoTargets()));
    await tester.pump();

    await tester.tap(find.text('Änderungen'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Änderungen je Quelle'), findsOneWidget);
    expect(find.text('Backup-Ziel wählen'), findsNothing);
  });

  test('GUI-Version passt zu pubspec.yaml', () {
    expect(appVersion, '0.11.0');
  });
}
