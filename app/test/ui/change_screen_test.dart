import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/diff_file_source.dart';
import 'package:app/data/diff_source.dart';
import 'package:app/data/source_source.dart';
import 'package:app/models/diff.dart';
import 'package:app/models/diff_file.dart';
import 'package:app/models/source.dart';
import 'package:app/ui/change_screen.dart';

class _FakeDiffSource implements DiffSource {
  _FakeDiffSource(this.diffs);

  final List<Diff> diffs;
  int calls = 0;

  @override
  Future<List<Diff>> loadDiffs() async {
    calls++;
    return diffs;
  }
}

/// Scheitert beim ersten Aufruf und liefert danach Daten – für den Retry-Test.
class _FlakyDiffSource implements DiffSource {
  _FlakyDiffSource(this.diffs);

  final List<Diff> diffs;
  int calls = 0;

  @override
  Future<List<Diff>> loadDiffs() async {
    calls++;
    if (calls == 1) {
      throw const FormatException('Mock-Datei kaputt');
    }
    return diffs;
  }
}

class _FakeDiffFileSource implements DiffFileSource {
  _FakeDiffFileSource(this.files);

  final Map<String, DiffFile?> files;

  /// Welche Pfade wann angefragt wurden – der Vergleich darf erst auf Klick
  /// geladen werden.
  final List<String> requested = <String>[];

  /// Welcher Stand und welcher Vorgänger angefragt wurden (Ticket #15).
  String? lastSnapshotId;
  String? lastAgainstSnapshotId;

  @override
  Future<DiffFile?> loadFile(
    String path, {
    String? snapshotId,
    String? againstSnapshotId,
  }) async {
    requested.add(path);
    lastSnapshotId = snapshotId;
    lastAgainstSnapshotId = againstSnapshotId;
    return files[path];
  }
}

class _FakeSourceSource implements SourceSource {
  _FakeSourceSource(this.sources);

  final List<Source> sources;

  @override
  Future<List<Source>> loadSources() async => sources;
}

Source _source(String id, String label) =>
    Source(id: id, kind: SourceKind.local, path: label, label: label);

DiffEntry _entry(
  ChangeKind change,
  String path, {
  int? oldSize,
  int? newSize,
}) =>
    DiffEntry(
      change: change,
      path: path,
      oldSizeBytes: oldSize,
      newSizeBytes: newSize,
      oldModifiedAt:
          change == ChangeKind.added ? null : DateTime.utc(2026, 12, 20, 9, 14),
      newModifiedAt: change == ChangeKind.deleted
          ? null
          : DateTime.utc(2026, 12, 23, 21, 5),
      isText: path.endsWith('.txt'),
    );

Diff _kBackupDiff() => Diff(
      sourceId: 'k-backup',
      fromSnapshotId: '9f8e7d6c',
      toSnapshotId: 'a1b2c3d4',
      newCount: 5,
      changedCount: 3,
      deletedCount: 2,
      entries: <DiffEntry>[
        _entry(ChangeKind.added, '2026/notizen.txt', newSize: 2048),
        _entry(ChangeKind.changed, 'archiv/a.txt', oldSize: 812, newSize: 918),
        _entry(ChangeKind.deleted, 'alt/notiz.txt', oldSize: 340),
      ],
    );

Diff _aiHqDiff() => Diff(
      sourceId: 'k-ai-hq',
      newCount: 2,
      changedCount: 0,
      deletedCount: 0,
      entries: <DiffEntry>[
        _entry(ChangeKind.added, 'projekte/neu.md', newSize: 1024),
      ],
    );

DiffFile _aTxtFile() => DiffFile(
      path: 'archiv/a.txt',
      mode: DiffFileMode.text,
      oldSizeBytes: 812,
      newSizeBytes: 918,
      oldModifiedAt: DateTime.utc(2026, 12, 20, 9, 14),
      newModifiedAt: DateTime.utc(2026, 12, 23, 21, 5),
      context: 5,
      lines: const <DiffLine>[
        DiffLine(op: DiffLineOp.context, text: 'Stand', oldLine: 4, newLine: 4),
        DiffLine(op: DiffLineOp.removed, text: 'alt', oldLine: 5),
        DiffLine(op: DiffLineOp.added, text: 'neu', newLine: 5),
      ],
    );

DiffFile _pdfFile() => DiffFile(
      path: '2026/notizen.txt',
      mode: DiffFileMode.binary,
      newSizeBytes: 2048,
      newModifiedAt: DateTime.utc(2026, 12, 23, 21, 5),
      context: 5,
    );

Future<_FakeDiffFileSource> _pumpScreen(
  WidgetTester tester, {
  required DiffSource diffSource,
  _FakeDiffFileSource? fileSource,
}) async {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final files = fileSource ?? _FakeDiffFileSource(<String, DiffFile?>{});
  await tester.pumpWidget(
    MaterialApp(
      home: ChangeScreen(
        diffSource: diffSource,
        diffFileSource: files,
        sourceSource: _FakeSourceSource(<Source>[
          _source('k-backup', r'K:\BACKUP'),
          _source('k-ai-hq', r'K:\ai-hq'),
        ]),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  return files;
}

void main() {
  testWidgets('drei Gruppen mit korrekten Zahlen', (tester) async {
    await _pumpScreen(tester, diffSource: _FakeDiffSource(<Diff>[_kBackupDiff()]));

    expect(find.text('Neu · 5'), findsOneWidget);
    expect(find.text('Geändert · 3'), findsOneWidget);
    expect(find.text('Gelöscht · 2'), findsOneWidget);
    expect(find.byKey(const Key('change-entry-archiv/a.txt')), findsOneWidget);
    expect(find.byKey(const Key('change-stand')), findsOneWidget);
  });

  testWidgets('Liste zeigt bei einer geänderten Datei beide Stände',
      (tester) async {
    await _pumpScreen(tester, diffSource: _FakeDiffSource(<Diff>[_kBackupDiff()]));

    final old = tester.widget<Text>(
      find.byKey(const Key('change-old-archiv/a.txt')),
    );
    final neu = tester.widget<Text>(
      find.byKey(const Key('change-new-archiv/a.txt')),
    );
    expect(old.data, contains('812 B'));
    expect(neu.data, contains('918 B'));
    // Datum steht in beiden Zeilen (lokal formatiert, deshalb nur die Zahl).
    expect(RegExp(r'\d\d\.\d\d\.\d{4} \d\d:\d\d').hasMatch(old.data!), isTrue);
    expect(RegExp(r'\d\d\.\d\d\.\d{4} \d\d:\d\d').hasMatch(neu.data!), isTrue);

    // Bei „neu" gibt es keinen alten Stand, bei „gelöscht" keinen neuen.
    final oldAdded = tester.widget<Text>(
      find.byKey(const Key('change-old-2026/notizen.txt')),
    );
    expect(oldAdded.data, 'alt: —');
    final newDeleted = tester.widget<Text>(
      find.byKey(const Key('change-new-alt/notiz.txt')),
    );
    expect(newDeleted.data, 'neu: —');
  });

  testWidgets('Filter zeigt nur die gewählte Gruppe', (tester) async {
    await _pumpScreen(tester, diffSource: _FakeDiffSource(<Diff>[_kBackupDiff()]));

    await tester.tap(find.byKey(const Key('change-filter-changed')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Geändert · 3'), findsOneWidget);
    expect(find.text('Neu · 5'), findsNothing);
    expect(find.text('Gelöscht · 2'), findsNothing);
    expect(find.byKey(const Key('change-entry-archiv/a.txt')), findsOneWidget);
    expect(find.byKey(const Key('change-entry-2026/notizen.txt')), findsNothing);

    await tester.tap(find.byKey(const Key('change-filter-all')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Neu · 5'), findsOneWidget);
    expect(find.text('Gelöscht · 2'), findsOneWidget);
  });

  testWidgets('Klick auf eine Textdatei zeigt den Vergleich – erst dann wird '
      'geladen', (tester) async {
    final files = await _pumpScreen(
      tester,
      diffSource: _FakeDiffSource(<Diff>[_kBackupDiff()]),
      fileSource: _FakeDiffFileSource(<String, DiffFile?>{
        'archiv/a.txt': _aTxtFile(),
      }),
    );
    expect(files.requested, isEmpty);

    await tester.tap(find.byKey(const Key('change-entry-archiv/a.txt')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const Key('change-detail-dialog')), findsOneWidget);
    expect(files.requested, <String>['archiv/a.txt']);
    // Ticket #15: der Vergleich bekommt beide Stände mit.
    expect(files.lastSnapshotId, 'a1b2c3d4');
    expect(files.lastAgainstSnapshotId, '9f8e7d6c');
    // Standard seit Ticket #6: zwei Spalten, links alt, rechts neu.
    expect(find.byKey(const Key('change-detail-split')), findsOneWidget);
    expect(find.byKey(const Key('diff-split-label-old')), findsOneWidget);
    expect(find.byKey(const Key('diff-split-label-new')), findsOneWidget);
    expect(find.byKey(const Key('diff-cell-old-1')), findsOneWidget);
    expect(find.byKey(const Key('diff-cell-new-1')), findsOneWidget);
    expect(find.text('alt'), findsOneWidget);
    expect(find.text('neu'), findsOneWidget);
    // Kontext-Zeile steht in beiden Spalten.
    expect(find.text('Stand'), findsNWidgets(2));

    await tester.tap(find.byKey(const Key('change-detail-close')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const Key('change-detail-dialog')), findsNothing);
  });

  testWidgets('Binärdatei zeigt keinen Textvergleich', (tester) async {
    await _pumpScreen(
      tester,
      diffSource: _FakeDiffSource(<Diff>[_kBackupDiff()]),
      fileSource: _FakeDiffFileSource(<String, DiffFile?>{
        '2026/notizen.txt': _pdfFile(),
      }),
    );

    await tester.tap(find.byKey(const Key('change-entry-2026/notizen.txt')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const Key('change-detail-binary')), findsOneWidget);
    expect(find.text('Kein Textvergleich – Binärdatei'), findsOneWidget);
    expect(find.byKey(const Key('change-detail-text')), findsNothing);
    expect(find.byKey(const Key('change-detail-split')), findsNothing);
  });

  testWidgets('Umschalter wechselt zwischen nebeneinander und vereint',
      (tester) async {
    await _pumpScreen(
      tester,
      diffSource: _FakeDiffSource(<Diff>[_kBackupDiff()]),
      fileSource: _FakeDiffFileSource(<String, DiffFile?>{
        'archiv/a.txt': _aTxtFile(),
      }),
    );

    await tester.tap(find.byKey(const Key('change-entry-archiv/a.txt')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const Key('change-detail-split')), findsOneWidget);
    expect(find.byKey(const Key('change-detail-text')), findsNothing);

    await tester.tap(find.byKey(const Key('diff-view-unified')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const Key('change-detail-text')), findsOneWidget);
    expect(find.byKey(const Key('change-detail-line-0')), findsOneWidget);
    expect(find.byKey(const Key('change-detail-split')), findsNothing);
    expect(find.text('Stand'), findsOneWidget);

    await tester.tap(find.byKey(const Key('diff-view-sideBySide')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const Key('change-detail-split')), findsOneWidget);
    expect(find.byKey(const Key('change-detail-text')), findsNothing);
  });

  testWidgets('Datei über 1 MiB zeigt nur Metadaten, keinen Zeilenvergleich',
      (tester) async {
    await _pumpScreen(
      tester,
      diffSource: _FakeDiffSource(<Diff>[_kBackupDiff()]),
      fileSource: _FakeDiffFileSource(<String, DiffFile?>{
        'archiv/a.txt': DiffFile(
          path: 'archiv/a.txt',
          mode: DiffFileMode.text,
          oldSizeBytes: 900000,
          newSizeBytes: DiffFile.maxTextDiffBytes + 1,
          newModifiedAt: DateTime.utc(2026, 12, 23, 21, 5),
          context: 5,
          lines: const <DiffLine>[
            DiffLine(
              op: DiffLineOp.context,
              text: 'Stand',
              oldLine: 4,
              newLine: 4,
            ),
            DiffLine(op: DiffLineOp.removed, text: 'alt', oldLine: 5),
            DiffLine(op: DiffLineOp.added, text: 'neu', newLine: 5),
          ],
        ),
      }),
    );

    await tester.tap(find.byKey(const Key('change-entry-archiv/a.txt')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const Key('change-detail-too-large')), findsOneWidget);
    expect(find.text('Kein Diff, nur Metadaten'), findsOneWidget);
    expect(find.byKey(const Key('change-detail-too-large-reason')),
        findsOneWidget);
    expect(find.byKey(const Key('change-detail-split')), findsNothing);
    expect(find.byKey(const Key('change-detail-text')), findsNothing);
    // Kein Zeilenvergleich – die Zeilen der Antwort werden nicht gezeigt.
    expect(find.text('alt'), findsNothing);
    expect(find.text('neu'), findsNothing);
  });

  testWidgets('fehlender Vergleich wird gemeldet', (tester) async {
    await _pumpScreen(tester, diffSource: _FakeDiffSource(<Diff>[_kBackupDiff()]));

    await tester.tap(find.byKey(const Key('change-entry-archiv/a.txt')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const Key('change-detail-missing')), findsOneWidget);
  });

  testWidgets('500 Einträge laufen über ListView.builder und lassen sich '
      'scrollen', (tester) async {
    final entries = <DiffEntry>[
      for (var index = 0; index < 500; index++)
        DiffEntry(
          change: ChangeKind.changed,
          path: 'datei-$index.txt',
          oldSizeBytes: 100,
          newSizeBytes: 200,
        ),
    ];
    final diff = Diff(
      sourceId: 'k-backup',
      newCount: 0,
      changedCount: 500,
      deletedCount: 0,
      entries: entries,
    );
    await _pumpScreen(tester, diffSource: _FakeDiffSource(<Diff>[diff]));

    final list = tester.widget<ListView>(find.byKey(const Key('change-list')));
    expect(list.childrenDelegate, isA<SliverChildBuilderDelegate>());
    expect(find.byKey(const Key('change-entry-datei-499.txt')), findsNothing);

    final scrollable = find.descendant(
      of: find.byKey(const Key('change-list')),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('change-entry-datei-499.txt')),
      600,
      scrollable: scrollable,
      maxScrolls: 400,
    );

    expect(find.byKey(const Key('change-entry-datei-499.txt')), findsOneWidget);
  });

  testWidgets('Fehlerzustand mit Retry, der dann lädt', (tester) async {
    await _pumpScreen(
      tester,
      diffSource: _FlakyDiffSource(<Diff>[_kBackupDiff()]),
    );

    expect(find.byKey(const Key('changes-error')), findsOneWidget);

    await tester.tap(find.byKey(const Key('changes-retry')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const Key('changes-error')), findsNothing);
    expect(find.text('Neu · 5'), findsOneWidget);
  });

  testWidgets('leerer Zustand, wenn keine Änderungen kommen', (tester) async {
    await _pumpScreen(tester, diffSource: _FakeDiffSource(<Diff>[]));

    expect(find.byKey(const Key('changes-empty')), findsOneWidget);
  });

  testWidgets('Quellen-Auswahl wechselt die Zahlen', (tester) async {
    await _pumpScreen(
      tester,
      diffSource: _FakeDiffSource(<Diff>[_kBackupDiff(), _aiHqDiff()]),
    );

    expect(find.text('Neu · 5'), findsOneWidget);

    await tester.tap(find.byKey(const Key('change-source-select')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text(r'K:\ai-hq').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Neu · 2'), findsOneWidget);
    expect(find.text('Gelöscht · 0'), findsOneWidget);
    expect(find.byKey(const Key('change-entry-projekte/neu.md')), findsOneWidget);
  });

  testWidgets('echte Mock-Dateien: Liste und Klick-Vergleich laden',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: ChangeScreen(
          diffSource: DiffRepository(),
          diffFileSource: DiffFileRepository(),
          sourceSource: SourceRepository(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Zahlen aus assets/mock/diffs.json (k-backup, gekürzt).
    expect(find.text('Neu · 1203'), findsOneWidget);
    expect(find.text('Geändert · 87'), findsOneWidget);
    expect(find.text('Gelöscht · 12'), findsOneWidget);
    expect(find.byKey(const Key('change-truncated')), findsOneWidget);

    await tester.tap(find.byKey(const Key('change-entry-archiv/a.txt')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Zwei Spalten mit den echten Mock-Zeilen: links entfernt, rechts neu.
    expect(find.byKey(const Key('change-detail-split')), findsOneWidget);
    expect(find.text('Bearbeiter: hansp'), findsOneWidget);
    expect(find.text('Bearbeiter: hansp, tohan'), findsOneWidget);
  });
}
