import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/backup_runner.dart';
import 'package:app/data/engine_settings.dart';
import 'package:app/data/folder_picker.dart';
import 'package:app/data/job_source.dart';
import 'package:app/data/source_source.dart';
import 'package:app/data/source_store.dart';
import 'package:app/data/target_source.dart';
import 'package:app/models/job.dart';
import 'package:app/models/source.dart';
import 'package:app/models/target.dart';
import 'package:app/ui/source_screen.dart';

class _FakeSourceSource implements SourceSource {
  _FakeSourceSource(this.sources);

  final List<Source> sources;
  int calls = 0;

  @override
  Future<List<Source>> loadSources() async {
    calls++;
    return sources;
  }
}

/// Scheitert beim ersten Aufruf und liefert danach Daten – für den Retry-Test.
class _FlakySourceSource implements SourceSource {
  _FlakySourceSource(this.sources);

  final List<Source> sources;
  int calls = 0;

  @override
  Future<List<Source>> loadSources() async {
    calls++;
    if (calls == 1) {
      throw const FormatException('Mock-Datei kaputt');
    }
    return sources;
  }
}

class _FakeJobSource implements JobSource {
  _FakeJobSource(this.jobs);

  final List<Job> jobs;

  @override
  Future<List<Job>> loadJobs() async => jobs;
}

class _FakeTargetSource implements TargetSource {
  _FakeTargetSource(this.targets);

  final List<Target> targets;

  @override
  Future<List<Target>> loadTargets() async => targets;
}

class _MemorySourceSink implements SourceSink {
  _MemorySourceSink([this.stored]);

  List<Source>? stored;
  int saves = 0;

  @override
  Future<List<Source>?> loadSources() async => stored;

  @override
  Future<void> saveSources(List<Source> sources) async {
    saves++;
    stored = sources;
  }
}

class _FakeFolderPicker implements FolderPicker {
  _FakeFolderPicker(this.path);

  final String? path;
  int calls = 0;

  @override
  Future<String?> pickFolder() async {
    calls++;
    return path;
  }
}

Source _kBackup() => const Source(
      id: 'k-backup',
      label: r'K:\BACKUP',
      kind: SourceKind.local,
      host: 'SOUNDSTATION',
      path: r'K:\BACKUP',
      targetId: 'budisc',
      lastSnapshotId: 'a1b2c3d4',
      lastRunAt: null,
    );

Source _kAiHq() => const Source(
      id: 'k-ai-hq',
      label: r'K:\ai-hq',
      kind: SourceKind.local,
      host: 'SOUNDSTATION',
      path: r'K:\ai-hq',
      targetId: 'budisc',
    );

Source _wslHome() => const Source(
      id: 'wsl-home',
      label: 'home (renderstation)',
      kind: SourceKind.remote,
      host: 'renderstation',
      path: '/home/tohan',
      targetId: null,
    );

Target _budisc({String mount = r'E:\'}) => Target(
      id: 'budisc',
      label: 'BUDISC (E:)',
      host: 'SOUNDSTATION',
      mount: mount,
      filesystem: 'NTFS',
      status: TargetStatus.uninitialized,
      checkedAt: DateTime.utc(2026, 12, 23, 16, 9),
    );

Job _doneBackup() => Job(
      id: 'job-1',
      sourceId: 'k-backup',
      mode: JobMode.backup,
      state: JobState.done,
      startedAt: DateTime.utc(2026, 12, 24, 2, 40, 2),
      finishedAt: DateTime.utc(2026, 12, 24, 2, 41, 31),
      result: const JobResult(
        snapshotId: 'a1b2c3d4',
        newFiles: 1203,
        changedFiles: 87,
        deletedFiles: 12,
        bytesTransferred: 2411724800,
        durationMs: 691000,
        wroteAnything: true,
      ),
    );

Job _failedBackup() => Job(
      id: 'job-3',
      sourceId: 'k-ai-hq',
      mode: JobMode.backup,
      state: JobState.failed,
      startedAt: DateTime.utc(2026, 12, 24, 2, 48),
      finishedAt: DateTime.utc(2026, 12, 24, 2, 48, 31),
      errorCode: 'TARGET_FULL',
      errorMessage: 'Ziel BUDISC (E:) meldet keinen freien Platz',
    );

List<Source> _mockSources() => <Source>[_kBackup(), _kAiHq(), _wslHome()];

List<Job> _mockJobs() => <Job>[_doneBackup(), _failedBackup()];

class _CountingJobSource implements JobSource {
  _CountingJobSource(this.jobs);

  final List<Job> jobs;
  int calls = 0;

  @override
  Future<List<Job>> loadJobs() async {
    calls++;
    return jobs;
  }
}

class _FakeSettingsStore implements EngineSettingsSink {
  @override
  Future<EngineSettings> load() async =>
      const EngineSettings(repoPath: '/tmp/repo', agentPath: 'egal');

  @override
  Future<void> save(EngineSettings settings) async {}
}

/// Liefert ein festes Ergebnis – ohne Motor, ohne Platte.
class _FakeRunner implements BackupRunner {
  _FakeRunner({this.ok = true});

  final bool ok;
  int calls = 0;
  String? lastMount;

  @override
  Future<BackupOutcome> run({
    required String sourcePath,
    required EngineSettings settings,
    required String mount,
  }) async {
    calls++;
    lastMount = mount;
    if (!ok) {
      return const BackupOutcome(ok: false, error: 'Motor nicht erreichbar');
    }
    return const BackupOutcome(
      ok: true,
      snapshotId: '2026-12-23T211500',
      files: 3,
      bytes: 420000,
      filesNew: 1,
      filesChanged: 1,
      durationSeconds: 0.05,
    );
  }
}

Future<void> _pump(
  WidgetTester tester, {
  SourceSource? sourceSource,
  JobSource? jobSource,
  List<Target>? targets,
  SourceSink? sink,
  FolderPicker? folderPicker,
  EngineSettingsSink? engineStore,
  BackupRunner? runner,
  VoidCallback? onDataChanged,
}) async {
  tester.view.physicalSize = const Size(1400, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: SourceScreen(
        sourceSource: sourceSource ?? _FakeSourceSource(_mockSources()),
        jobSource: jobSource ?? _FakeJobSource(_mockJobs()),
        targetSource: _FakeTargetSource(targets ?? <Target>[_budisc()]),
        sourceSink: sink ?? _MemorySourceSink(),
        folderPicker: folderPicker ?? _FakeFolderPicker(null),
        engineStore: engineStore,
        backupRunner: runner,
        onDataChanged: onDataChanged,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('zeigt Quellen mit Name, Pfad, Ziel und Status', (tester) async {
    await _pump(tester);

    expect(find.text(r'K:\BACKUP'), findsOneWidget);
    expect(find.text('home (renderstation)'), findsOneWidget);
    expect(find.text('auf diesem Rechner · SOUNDSTATION'), findsNWidgets(2));
    expect(find.textContaining('+1203 neu'), findsOneWidget);
    expect(find.textContaining('11 min 31 s'), findsOneWidget);
    expect(find.textContaining('Letzter Snapshot: a1b2c3d4'), findsOneWidget);
    expect(find.byKey(const Key('sources-loading')), findsNothing);
  });

  testWidgets('fehlgeschlagener Lauf zeigt Fehlercode und Meldung',
      (tester) async {
    await _pump(tester);

    expect(
      find.text('Letzter Lauf fehlgeschlagen: TARGET_FULL'),
      findsOneWidget,
    );
    expect(
      find.text('Ziel BUDISC (E:) meldet keinen freien Platz'),
      findsOneWidget,
    );
  });

  testWidgets('Quelle ohne Ziel zeigt Warnung und „Noch keine Sicherung"',
      (tester) async {
    await _pump(tester);

    expect(find.byKey(const Key('source-no-target-wsl-home')), findsOneWidget);
    expect(
      find.text('Kein Ziel zugeordnet – sichern erst nach Zuordnung'),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('source-status-none-wsl-home')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('source-no-target-k-backup')), findsNothing);
  });

  testWidgets('Trockenlauf/Sichern sind deaktiviert und erklären sich per '
      'Tooltip', (tester) async {
    await _pump(tester);

    final dryRun = tester.widget<OutlinedButton>(
      find.byKey(const Key('source-dry-run-k-backup')),
    );
    final backup = tester.widget<FilledButton>(
      find.byKey(const Key('source-backup-k-backup')),
    );

    expect(dryRun.onPressed, isNull);
    expect(backup.onPressed, isNull);
    // 3 Quellen × 2 Aktionen.
    expect(find.byTooltip('Motor noch nicht angebunden'), findsNWidgets(6));
  });

  testWidgets('Ziel-Zuordnung ändern speichert die Liste', (tester) async {
    final sink = _MemorySourceSink();
    await _pump(tester, sink: sink);

    await tester.tap(find.byKey(const Key('source-target-select-wsl-home')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('BUDISC (E:)').last);
    await tester.pumpAndSettle();

    expect(sink.saves, 1);
    final assigned = sink.stored!.firstWhere((each) => each.id == 'wsl-home');
    expect(assigned.targetId, 'budisc');
    expect(find.byKey(const Key('source-no-target-wsl-home')), findsNothing);
  });
  testWidgets('Quelle hinzufügen per Pfad landet in der Ablage', (tester) async {
    final sink = _MemorySourceSink();
    await _pump(tester, sink: sink);

    await tester.tap(find.byKey(const Key('source-add')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('add-source-path')),
      '/home/tohan/Videos',
    );
    await tester.tap(find.byKey(const Key('add-source-confirm')));
    await tester.pumpAndSettle();

    expect(sink.saves, 1);
    final added = sink.stored!.last;
    expect(added.id, 'home-tohan-videos');
    expect(added.path, '/home/tohan/Videos');
    expect(added.kind, SourceKind.local);
    expect(added.targetId, isNull);
    expect(find.text('/home/tohan/Videos'), findsOneWidget);
    expect(
      find.byKey(const Key('source-no-target-home-tohan-videos')),
      findsOneWidget,
    );
  });

  testWidgets('Quelle entfernen fragt nach und speichert die kürzere Liste',
      (tester) async {
    final sink = _MemorySourceSink();
    await _pump(tester, sink: sink);

    await tester.tap(find.byKey(const Key('source-remove-k-ai-hq')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('remove-source-dialog')), findsOneWidget);

    await tester.tap(find.byKey(const Key('remove-source-confirm')));
    await tester.pumpAndSettle();

    expect(sink.saves, 1);
    expect(
      sink.stored!.map((each) => each.id).toList(),
      <String>['k-backup', 'wsl-home'],
    );
    expect(find.byKey(const Key('source-tile-k-ai-hq')), findsNothing);
    expect(find.byKey(const Key('source-tile-k-backup')), findsOneWidget);
  });

  testWidgets('Quelle entfernen abbrechen lässt die Liste unberührt',
      (tester) async {
    final sink = _MemorySourceSink();
    await _pump(tester, sink: sink);

    await tester.tap(find.byKey(const Key('source-remove-k-backup')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('remove-source-cancel')));
    await tester.pumpAndSettle();

    expect(sink.saves, 0);
    expect(find.byKey(const Key('source-tile-k-backup')), findsOneWidget);
  });

  testWidgets('Dialog „Quelle hinzufügen" hat kein Rechner-Feld',
      (tester) async {
    await _pump(tester);

    await tester.tap(find.byKey(const Key('source-add')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('add-source-host')), findsNothing);
    expect(
      find.text('Rechner (leer = dieser Rechner)'),
      findsNothing,
    );
  });

  testWidgets('Ordner-Dialog füllt den Pfad', (tester) async {
    final picker = _FakeFolderPicker('/home/tohan/Dokumente');
    await _pump(tester, folderPicker: picker);

    await tester.tap(find.byKey(const Key('source-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-source-pick')));
    await tester.pumpAndSettle();

    expect(picker.calls, 1);
    expect(find.text('/home/tohan/Dokumente'), findsOneWidget);
  });

  testWidgets('leerer Pfad wird nicht übernommen', (tester) async {
    final sink = _MemorySourceSink();
    await _pump(tester, sink: sink);

    await tester.tap(find.byKey(const Key('source-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-source-confirm')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('add-source-error')), findsOneWidget);
    expect(sink.saves, 0);
  });

  testWidgets('bekannter Pfad wird abgelehnt', (tester) async {
    final sink = _MemorySourceSink();
    await _pump(tester, sink: sink);

    await tester.tap(find.byKey(const Key('source-add')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('add-source-path')),
      r'K:\BACKUP',
    );
    await tester.tap(find.byKey(const Key('add-source-confirm')));
    await tester.pumpAndSettle();

    expect(find.text('Diese Quelle gibt es schon'), findsOneWidget);
    expect(sink.saves, 0);
  });

  testWidgets('gespeicherte Liste hat Vorrang vor den Mock-Quellen',
      (tester) async {
    final stored = <Source>[
      const Source(id: 'nur-eine', kind: SourceKind.local, path: '/x'),
    ];

    await _pump(tester, sink: _MemorySourceSink(stored));

    expect(find.text('/x'), findsOneWidget);
    expect(find.text(r'K:\BACKUP'), findsNothing);
  });

  testWidgets('leerer Zustand, wenn keine Quellen kommen', (tester) async {
    await _pump(tester, sourceSource: _FakeSourceSource(const <Source>[]));

    expect(find.byKey(const Key('sources-empty')), findsOneWidget);
    expect(find.text('Noch keine Quellen'), findsOneWidget);
  });

  testWidgets('Fehlerzustand mit Retry, der dann lädt', (tester) async {
    final sourceSource = _FlakySourceSource(<Source>[_kBackup()]);

    await _pump(tester, sourceSource: sourceSource);

    expect(find.byKey(const Key('sources-error')), findsOneWidget);
    expect(find.text('Quellen konnten nicht geladen werden'), findsOneWidget);

    await tester.tap(find.byKey(const Key('sources-retry')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('sources-error')), findsNothing);
    expect(find.text(r'K:\BACKUP'), findsOneWidget);
    expect(sourceSource.calls, 2);
  });

  testWidgets('nach einem erfolgreichen Lauf werden die Zahlen neu geladen',
      (tester) async {
    final jobs = _CountingJobSource(_mockJobs());
    final runner = _FakeRunner();
    var notified = 0;

    await _pump(
      tester,
      jobSource: jobs,
      engineStore: _FakeSettingsStore(),
      runner: runner,
      onDataChanged: () => notified++,
    );
    expect(jobs.calls, 1);

    await tester.tap(find.byKey(const Key('source-backup-k-backup')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('backup-run-dialog')), findsOneWidget);

    await tester.tap(find.byKey(const Key('backup-run-close')));
    await tester.pumpAndSettle();

    expect(runner.calls, 1);
    expect(jobs.calls, 2); // ein zweiter Ladevorgang nach dem Sichern
    expect(notified, 1); // der Änderungen-Screen wird benachrichtigt
  });

  testWidgets('fehlgeschlagener Lauf lädt nicht neu', (tester) async {
    final jobs = _CountingJobSource(_mockJobs());
    var notified = 0;

    await _pump(
      tester,
      jobSource: jobs,
      engineStore: _FakeSettingsStore(),
      runner: _FakeRunner(ok: false),
      onDataChanged: () => notified++,
    );

    await tester.tap(find.byKey(const Key('source-backup-k-backup')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('backup-run-close')));
    await tester.pumpAndSettle();

    expect(jobs.calls, 1);
    expect(notified, 0);
  });

  testWidgets('Sichern nutzt das Laufwerk des zugeordneten Ziels',
      (tester) async {
    final runner = _FakeRunner();
    await _pump(
      tester,
      targets: <Target>[_budisc(mount: r'C:\')],
      engineStore: _FakeSettingsStore(),
      runner: runner,
    );

    await tester.tap(find.byKey(const Key('source-backup-k-backup')));
    await tester.pumpAndSettle();

    expect(runner.lastMount, r'C:\');
    expect(
      find.textContaining('aihq01-server-host:/C:/Backup 01'),
      findsOneWidget,
    );
  });

  testWidgets('ohne zugeordnetes Ziel wird nicht gesichert', (tester) async {
    final runner = _FakeRunner();
    await _pump(tester, engineStore: _FakeSettingsStore(), runner: runner);

    await tester.tap(find.byKey(const Key('source-backup-wsl-home')));
    await tester.pumpAndSettle();

    expect(runner.calls, 0);
    expect(
      find.text(
        'Kein Backup-Ziel zugeordnet – bitte bei der Quelle ein Ziel wählen.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('FAT32-Ziel wird mit Klartext abgelehnt', (tester) async {
    final runner = _FakeRunner();
    final readOnly = Target(
      id: 'budisc',
      label: '4 TERA T1 (K:)',
      host: 'SOUNDSTATION',
      mount: r'K:\',
      filesystem: 'FAT32',
      status: TargetStatus.readonly,
      checkedAt: DateTime.utc(2026, 12, 24),
    );
    await _pump(
      tester,
      targets: <Target>[readOnly],
      engineStore: _FakeSettingsStore(),
      runner: runner,
    );

    await tester.tap(find.byKey(const Key('source-backup-k-backup')));
    await tester.pumpAndSettle();

    expect(runner.calls, 0);
    expect(find.textContaining('nicht geeignet'), findsOneWidget);
    expect(find.textContaining('FAT32'), findsOneWidget);
  });
}
