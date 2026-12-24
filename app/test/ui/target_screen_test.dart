import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/engine_settings.dart';
import 'package:app/data/engine_setup.dart';
import 'package:app/data/selection_store.dart';
import 'package:app/data/target_source.dart';
import 'package:app/models/target.dart';
import 'package:app/ui/target_screen.dart';

class _FakeSource implements TargetSource {
  _FakeSource(this.targets);

  final List<Target> targets;
  int calls = 0;

  @override
  Future<List<Target>> loadTargets() async {
    calls++;
    return targets;
  }
}

/// Scheitert beim ersten Aufruf und liefert danach Daten – für den Retry-Test.
class _FlakySource implements TargetSource {
  _FlakySource(this.targets);

  final List<Target> targets;
  int calls = 0;

  @override
  Future<List<Target>> loadTargets() async {
    calls++;
    if (calls == 1) {
      throw const FormatException('Mock-Datei kaputt');
    }
    return targets;
  }
}

class _MemorySink implements SelectionSink {
  String? saved;

  @override
  Future<String?> loadSelectedId() async => saved;

  @override
  Future<void> saveSelectedId(String id) async {
    saved = id;
  }
}

Target _budisc() => Target(
      id: 'budisc',
      label: 'BUDISC (E:)',
      host: 'SOUNDSTATION',
      mount: r'E:\',
      filesystem: 'NTFS',
      sizeBytes: 2000397791232,
      freeBytes: 2000227909632,
      repoPresent: false,
      status: TargetStatus.uninitialized,
      checkedAt: DateTime.utc(2026, 12, 23, 16, 9),
    );

Target _teraT2() => Target(
      id: 'tera-t2',
      label: '4 TERA T2 (L:)',
      host: 'SOUNDSTATION',
      mount: r'L:\',
      filesystem: 'FAT32',
      sizeBytes: 956703965184,
      freeBytes: 214748364800,
      encrypted: false,
      repoPresent: false,
      status: TargetStatus.readonly,
      checkedAt: DateTime.utc(2026, 12, 23, 16, 9),
    );

Widget _app(
  TargetSource source,
  SelectionSink sink, {
  EngineSettingsSink? engineStore,
  SetupRunner? setupRunner,
}) =>
    MaterialApp(
      home: TargetScreen(
        source: source,
        selectionSink: sink,
        engineStore: engineStore,
        setupRunner: setupRunner,
      ),
    );

/// Motor-Ersatz für den Assistenten: kein Prozess, festes Ergebnis.
class _FakeSetup implements SetupRunner {
  int calls = 0;
  String? lastHost;
  String? lastUser;
  String? lastPassword;

  @override
  Future<SetupOutcome> run({
    required String host,
    required String user,
    required String password,
    int port = 22,
  }) async {
    calls++;
    lastHost = host;
    lastUser = user;
    lastPassword = password;
    return const SetupOutcome(
      ok: true,
      alias: 'easy-backup-192-168-1-25',
      steps: <String>['Verbindungstest: OK'],
    );
  }
}

/// Merkt die Einstellungen im Speicher – ohne Datei.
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

void main() {
  testWidgets('zeigt zwei Ziele mit Status-Badge', (tester) async {
    await tester.pumpWidget(_app(_FakeSource(<Target>[_budisc(), _teraT2()]),
        _MemorySink()));
    await tester.pumpAndSettle();

    expect(find.text('BUDISC (E:)'), findsOneWidget);
    expect(find.text('4 TERA T2 (L:)'), findsOneWidget);
    expect(find.text('kein Repository'), findsOneWidget);
    expect(find.text('nur lesbar'), findsOneWidget);
    expect(find.textContaining('NTFS'), findsOneWidget);
    expect(find.textContaining('FAT32'), findsOneWidget);
    expect(find.byKey(const Key('targets-loading')), findsNothing);
  });

  testWidgets('Klick markiert die Auswahl und speichert sie', (tester) async {
    final sink = _MemorySink();
    await tester
        .pumpWidget(_app(_FakeSource(<Target>[_budisc(), _teraT2()]), sink));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('selected-marker-budisc')), findsNothing);

    await tester.tap(find.byKey(const Key('target-tile-budisc')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('selected-marker-budisc')), findsOneWidget);
    expect(find.byKey(const Key('selected-marker-tera-t2')), findsNothing);
    expect(sink.saved, 'budisc');
  });

  testWidgets('gespeicherte Auswahl ist nach Neustart markiert',
      (tester) async {
    final sink = _MemorySink()..saved = 'tera-t2';

    await tester
        .pumpWidget(_app(_FakeSource(<Target>[_budisc(), _teraT2()]), sink));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('selected-marker-tera-t2')), findsOneWidget);
    expect(find.byKey(const Key('selected-marker-budisc')), findsNothing);
  });

  testWidgets('gespeicherte Kennung ohne passendes Ziel markiert nichts',
      (tester) async {
    final sink = _MemorySink()..saved = 'gibt-es-nicht';

    await tester
        .pumpWidget(_app(_FakeSource(<Target>[_budisc(), _teraT2()]), sink));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.check_circle), findsNothing);
  });

  testWidgets('leerer Zustand, wenn keine Ziele kommen', (tester) async {
    await tester.pumpWidget(
      _app(_FakeSource(const <Target>[]), _MemorySink()),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('targets-empty')), findsOneWidget);
    expect(find.text('Keine Backup-Ziele gefunden'), findsOneWidget);
  });

  testWidgets('Fehlerzustand mit Retry, der dann lädt', (tester) async {
    final source = _FlakySource(<Target>[_budisc()]);
    await tester.pumpWidget(_app(source, _MemorySink()));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('targets-error')), findsOneWidget);
    expect(find.text('Ziele konnten nicht geladen werden'), findsOneWidget);

    await tester.tap(find.byKey(const Key('targets-retry')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('targets-error')), findsNothing);
    expect(find.text('BUDISC (E:)'), findsOneWidget);
    expect(source.calls, 2);
  });

  testWidgets('Zielordner speichert automatisch – kein Merken-Knopf',
      (tester) async {
    final engine = _MemoryEngine();
    await tester.pumpWidget(_app(
      _FakeSource(<Target>[_budisc()]),
      _MemorySink(),
      engineStore: engine,
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('engine-settings-card')), findsOneWidget);
    expect(find.byKey(const Key('engine-settings-save')), findsNothing);
    expect(find.text('Zielordner merken'), findsNothing);
    // Kein SSH-Feld mehr – der Server steht fest.
    expect(find.byKey(const Key('engine-host-field')), findsNothing);
    expect(find.text('Rechner (SSH-Ziel)'), findsNothing);
    expect(engine.saves, 0);

    await tester.enterText(
      find.byKey(const Key('engine-folder-field')),
      'Backup 02',
    );
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();

    expect(engine.saves, 1);
    expect(engine.settings.folder, 'Backup 02');
    expect(
      find.text('Gespeichert: Backup-Name „Backup 02"'),
      findsOneWidget,
    );
  });

  testWidgets('Pfadangabe im Zielordner wird nicht gespeichert',
      (tester) async {
    final engine = _MemoryEngine();
    await tester.pumpWidget(_app(
      _FakeSource(<Target>[_budisc()]),
      _MemorySink(),
      engineStore: engine,
    ));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('engine-folder-field')),
      r'Backup\02',
    );
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();

    expect(engine.saves, 0);
    expect(
      find.text(
        'Bitte nur einen Namen eingeben, keinen Pfad (z. B. „Backup 01").',
      ),
      findsOneWidget,
    );
  });

  testWidgets('leeres Feld fällt auf die Vorgaben zurück', (tester) async {
    final engine = _MemoryEngine()
      ..settings = const EngineSettings(host: 'ANDERER', folder: 'Alt');

    await tester.pumpWidget(_app(
      _FakeSource(<Target>[_budisc()]),
      _MemorySink(),
      engineStore: engine,
    ));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('engine-folder-field')), '');
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();

    expect(engine.saves, 1);
    expect(engine.settings.folder, EngineSettings.defaultFolder);
    expect(engine.settings.host, 'ANDERER');
  });

  testWidgets('Server einrichten: Dialog meldet den neuen Alias',
      (tester) async {
    final fake = _FakeSetup();
    await tester.pumpWidget(_app(
      _FakeSource(<Target>[_budisc()]),
      _MemorySink(),
      engineStore: _MemoryEngine(),
      setupRunner: fake,
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('target-setup')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('setup-dialog')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('setup-host')), '192.168.1.25');
    await tester.enterText(find.byKey(const Key('setup-user')), 'hansp');
    await tester.enterText(find.byKey(const Key('setup-password')), 'geheim');
    await tester.tap(find.byKey(const Key('setup-start')));
    await tester.pumpAndSettle();

    expect(fake.calls, 1);
    expect(fake.lastHost, '192.168.1.25');
    expect(fake.lastUser, 'hansp');
    expect(fake.lastPassword, 'geheim');
    expect(
      find.textContaining('Fertig – die App nutzt jetzt'),
      findsOneWidget,
    );
  });

  testWidgets('Server einrichten: leere Eingaben werden nicht abgeschickt',
      (tester) async {
    final fake = _FakeSetup();
    await tester.pumpWidget(_app(
      _FakeSource(<Target>[_budisc()]),
      _MemorySink(),
      engineStore: _MemoryEngine(),
      setupRunner: fake,
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('target-setup')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('setup-start')));
    await tester.pumpAndSettle();

    expect(fake.calls, 0);
    expect(
      find.text('Bitte Server, Benutzer und Passwort eingeben.'),
      findsOneWidget,
    );
  });
}
