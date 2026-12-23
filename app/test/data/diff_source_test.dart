import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/diff_source.dart';
import 'package:app/models/diff.dart';

void main() {
  group('DiffRepository.parseDiffs', () {
    test('liest zwei Quellen mit Gruppen-Zahlen', () {
      final diffs = DiffRepository.parseDiffs(r'''
        [
          {"source_id": "k-backup", "from_snapshot_id": "9f8e7d6c",
           "to_snapshot_id": "a1b2c3d4",
           "counts": {"new": 1203, "changed": 87, "deleted": 12},
           "entries": [
             {"change": "changed", "path": "archiv/a.txt", "is_text": true,
              "old_size_bytes": 812, "new_size_bytes": 918,
              "old_modified_at": "2026-12-20T09:14:02Z",
              "new_modified_at": "2026-12-23T21:05:44Z"}
           ],
           "truncated": true},
          {"source_id": "k-ai-hq",
           "counts": {"new": 2, "changed": 2, "deleted": 0},
           "entries": [], "truncated": false}
        ]
      ''');

      expect(diffs, hasLength(2));
      expect(diffs.first.sourceId, 'k-backup');
      expect(diffs.first.totalCount, 1302);
      expect(diffs.first.truncated, isTrue);
      expect(diffs.first.entries.single.oldSizeBytes, 812);
      expect(diffs.first.entries.single.change, ChangeKind.changed);

      expect(diffs.last.sourceId, 'k-ai-hq');
      expect(diffs.last.deletedCount, 0);
      expect(diffs.last.entries, isEmpty);
    });

    test('Objekt statt Liste ist ein Formatfehler', () {
      expect(
        () => DiffRepository.parseDiffs('{"source_id": "k-backup"}'),
        throwsFormatException,
      );
    });

    test('kaputtes JSON ist ein Formatfehler', () {
      expect(
        () => DiffRepository.parseDiffs('[{"source_id": '),
        throwsFormatException,
      );
    });

    test('Eintrag ohne source_id ist ein Formatfehler', () {
      expect(
        () => DiffRepository.parseDiffs('[{"counts": {"new": 1}}]'),
        throwsFormatException,
      );
    });
  });

  group('DiffRepository.loadDiffs', () {
    test('nutzt die injizierte Datenquelle', () async {
      final repository = DiffRepository(
        readJson: () async => '[{"source_id": "k-backup", '
            '"counts": {"new": 1, "changed": 0, "deleted": 0}}]',
      );

      final diffs = await repository.loadDiffs();

      expect(diffs.single.sourceId, 'k-backup');
      expect(diffs.single.newCount, 1);
    });

    test('Asset-Pfad zeigt auf die Mock-Datei', () {
      expect(DiffRepository.defaultAssetPath, 'assets/mock/diffs.json');
    });
  });
}
