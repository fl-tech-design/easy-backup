import 'package:flutter_test/flutter_test.dart';

import 'package:app/models/diff.dart';

void main() {
  group('Diff.fromJson', () {
    test('liest Gruppen-Zahlen und alt/neu je Datei', () {
      final diff = Diff.fromJson(<String, dynamic>{
        'source_id': 'k-backup',
        'from_snapshot_id': '9f8e7d6c',
        'to_snapshot_id': 'a1b2c3d4',
        'counts': <String, dynamic>{'new': 1203, 'changed': 87, 'deleted': 12},
        'entries': <dynamic>[
          <String, dynamic>{
            'change': 'changed',
            'path': 'archiv/a.txt',
            'is_text': true,
            'old_size_bytes': 812,
            'new_size_bytes': 918,
            'old_modified_at': '2026-12-20T09:14:02Z',
            'new_modified_at': '2026-12-23T21:05:44Z',
          },
          <String, dynamic>{
            'change': 'new',
            'path': '2026/neu.pdf',
            'is_text': false,
            'old_size_bytes': null,
            'new_size_bytes': 40122,
            'old_modified_at': null,
            'new_modified_at': '2026-12-23T21:05:44Z',
          },
        ],
        'truncated': true,
      });

      expect(diff.sourceId, 'k-backup');
      expect(diff.fromSnapshotId, '9f8e7d6c');
      expect(diff.toSnapshotId, 'a1b2c3d4');
      expect(diff.newCount, 1203);
      expect(diff.changedCount, 87);
      expect(diff.deletedCount, 12);
      expect(diff.totalCount, 1302);
      expect(diff.truncated, isTrue);

      final changed = diff.entries.first;
      expect(changed.change, ChangeKind.changed);
      expect(changed.path, 'archiv/a.txt');
      expect(changed.oldSizeBytes, 812);
      expect(changed.newSizeBytes, 918);
      expect(changed.oldModifiedAt, DateTime.utc(2026, 12, 20, 9, 14, 2));
      expect(changed.newModifiedAt, DateTime.utc(2026, 12, 23, 21, 5, 44));
      expect(changed.isText, isTrue);

      final added = diff.entries.last;
      expect(added.change, ChangeKind.added);
      expect(added.oldSizeBytes, isNull);
      expect(added.oldModifiedAt, isNull);
      expect(added.newSizeBytes, 40122);
    });

    test('entriesOf liefert nur die Einträge der Gruppe', () {
      final diff = Diff.fromJson(<String, dynamic>{
        'source_id': 'k-backup',
        'counts': <String, dynamic>{'new': 1, 'changed': 1, 'deleted': 1},
        'entries': <dynamic>[
          <String, dynamic>{'change': 'new', 'path': 'a.txt'},
          <String, dynamic>{'change': 'changed', 'path': 'b.txt'},
          <String, dynamic>{'change': 'deleted', 'path': 'c.txt'},
        ],
      });

      expect(diff.entriesOf(ChangeKind.added).single.path, 'a.txt');
      expect(diff.entriesOf(ChangeKind.changed).single.path, 'b.txt');
      expect(diff.entriesOf(ChangeKind.deleted).single.path, 'c.txt');
      expect(diff.countOf(ChangeKind.added), 1);
      expect(diff.countOf(ChangeKind.deleted), 1);
    });

    test('unbekannte Felder werden ignoriert', () {
      final diff = Diff.fromJson(<String, dynamic>{
        'source_id': 'k-backup',
        'künftiges_feld': 42,
        'entries': <dynamic>[
          <String, dynamic>{
            'change': 'changed',
            'path': 'a.txt',
            'later': 'egal',
          },
        ],
      });

      expect(diff.entries.single.path, 'a.txt');
      expect(diff.truncated, isFalse);
    });

    test('fehlende counts bleiben null – nicht 0', () {
      final diff = Diff.fromJson(<String, dynamic>{'source_id': 'k-backup'});

      expect(diff.newCount, isNull);
      expect(diff.changedCount, isNull);
      expect(diff.deletedCount, isNull);
      expect(diff.countOf(ChangeKind.added), isNull);
      expect(diff.totalCount, isNull);
      expect(diff.entries, isEmpty);
    });

    test('unbekannte Änderungsart ist ein Formatfehler', () {
      expect(
        () => Diff.fromJson(<String, dynamic>{
          'source_id': 'k-backup',
          'entries': <dynamic>[
            <String, dynamic>{'change': 'verschoben', 'path': 'a.txt'},
          ],
        }),
        throwsFormatException,
      );
    });

    test('fehlende source_id ist ein Formatfehler', () {
      expect(
        () => Diff.fromJson(<String, dynamic>{
          'entries': <dynamic>[],
        }),
        throwsFormatException,
      );
    });

    test('Eintrag ohne path ist ein Formatfehler', () {
      expect(
        () => Diff.fromJson(<String, dynamic>{
          'source_id': 'k-backup',
          'entries': <dynamic>[
            <String, dynamic>{'change': 'new'},
          ],
        }),
        throwsFormatException,
      );
    });

    test('negative Zahl in counts ist ein Formatfehler', () {
      expect(
        () => Diff.fromJson(<String, dynamic>{
          'source_id': 'k-backup',
          'counts': <String, dynamic>{'new': -1},
        }),
        throwsFormatException,
      );
    });

    test('falscher Typ in old_size_bytes ist ein Formatfehler', () {
      expect(
        () => Diff.fromJson(<String, dynamic>{
          'source_id': 'k-backup',
          'entries': <dynamic>[
            <String, dynamic>{
              'change': 'changed',
              'path': 'a.txt',
              'old_size_bytes': '812',
            },
          ],
        }),
        throwsFormatException,
      );
    });
  });
}
