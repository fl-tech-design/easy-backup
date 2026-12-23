import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:app/models/catalog.dart';

const String _json = '''
{
  "repo": "/home/tohan/easy-backup-repo",
  "format_version": 1,
  "sources": [
    {
      "source": "/home/tohan/project_easy_backup/testdata/Testordner1",
      "tag": "testordner1",
      "snapshot_count": 2,
      "last_snapshot": {
        "id": "2026-12-23T205309",
        "time": "2026-12-23T20:53:09+01:00",
        "status": "complete",
        "parent": "2026-12-23T204737",
        "files_total": 2,
        "bytes_total": 420169,
        "new_files": 1,
        "changed_files": 1,
        "deleted_files": 1,
        "blocks_new": 1,
        "bytes_new": 198,
        "duration_ms": 6
      },
      "changes_since_last": { "new": 1, "changed": 1, "deleted": 1 },
      "entries": [
        {
          "change": "changed",
          "path": "Notizen-1.txt",
          "old_size_bytes": 169,
          "new_size_bytes": 198,
          "old_modified_at": "2026-12-23T19:42:03Z",
          "new_modified_at": "2026-12-23T20:41:02Z",
          "is_text": null
        }
      ],
      "truncated": false,
      "entries_unknown": false
    },
    {
      "source": "K:\\\\BACKUP",
      "tag": "backup",
      "snapshot_count": 0,
      "last_snapshot": null,
      "changes_since_last": null,
      "entries": [],
      "truncated": false,
      "entries_unknown": true
    }
  ]
}
''';

Catalog _catalog() =>
    Catalog.fromJson(jsonDecode(_json) as Map<String, dynamic>);

void main() {
  test('Katalog wird mit allen Feldern gelesen', () {
    final catalog = _catalog();
    expect(catalog.repo, '/home/tohan/easy-backup-repo');
    expect(catalog.formatVersion, 1);
    expect(catalog.sources, hasLength(2));

    final first = catalog.sources.first;
    expect(first.tag, 'testordner1');
    expect(first.snapshotCount, 2);
    expect(first.newFiles, 1);
    expect(first.entries, hasLength(1));
    expect(first.entries.first.path, 'Notizen-1.txt');
    expect(first.entries.first.oldSizeBytes, 169);
    expect(first.truncated, isFalse);
    expect(first.entriesUnknown, isFalse);

    final last = first.lastSnapshot!;
    expect(last.id, '2026-12-23T205309');
    expect(last.parent, '2026-12-23T204737');
    expect(last.filesTotal, 2);
    expect(last.bytesNew, 198);
    expect(last.durationMs, 6);
    expect(last.time?.toUtc(), DateTime.utc(2026, 12, 23, 19, 53, 9));
  });

  test('Quelle ohne Snapshot bleibt ohne Zahlen', () {
    final catalog = _catalog();
    final second = catalog.sources[1];
    expect(second.lastSnapshot, isNull);
    expect(second.newFiles, isNull);
    expect(second.entries, isEmpty);
    expect(second.entriesUnknown, isTrue);
  });

  test('forPath vergleicht exakt und ignoriert schließende Trenner', () {
    final catalog = _catalog();
    expect(
      catalog
          .forPath('/home/tohan/project_easy_backup/testdata/Testordner1/')
          ?.tag,
      'testordner1',
    );
    expect(catalog.forPath(r'K:\BACKUP')?.tag, 'backup');
    // Kein Teilpfad, kein anderer Ordner – lieber nichts als falsch.
    expect(catalog.forPath('/home/tohan/project_easy_backup/testdata'), isNull);
    expect(catalog.forPath('/home/tohan'), isNull);
  });

  test('falscher Typ ist ein Datenfehler', () {
    expect(
      () => CatalogSource.fromJson(<String, dynamic>{
        'source': '/a',
        'changes_since_last': <String, dynamic>{'new': -1},
      }),
      throwsFormatException,
    );
    expect(
      () => CatalogSource.fromJson(<String, dynamic>{
        'source': '/a',
        'last_snapshot': <String, dynamic>{'time': '2026-12-23T20:53:09Z'},
      }),
      throwsFormatException,
    );
  });
}
