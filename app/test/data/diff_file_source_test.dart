import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/diff_file_source.dart';
import 'package:app/models/diff_file.dart';

const String _raw = r'''
  [
    {"path": "archiv/a.txt", "mode": "text", "context": 5,
     "old": {"size_bytes": 812, "modified_at": "2026-12-20T09:14:02Z"},
     "new": {"size_bytes": 918, "modified_at": "2026-12-23T21:05:44Z"},
     "lines": [
       {"op": " ", "old_line": 4, "new_line": 4, "text": "Stand"},
       {"op": "-", "old_line": 5, "new_line": null, "text": "alt"},
       {"op": "+", "old_line": null, "new_line": 5, "text": "neu"}
     ],
     "truncated": false},
    {"path": "2026/neu.pdf", "mode": "binary", "old": null,
     "new": {"size_bytes": 40122, "modified_at": "2026-12-23T21:05:44Z"},
     "lines": [], "truncated": false}
  ]
''';

void main() {
  group('DiffFileRepository.parseFile', () {
    test('findet den Vergleich über den Pfad', () {
      final file = DiffFileRepository.parseFile(_raw, 'archiv/a.txt');

      expect(file, isNotNull);
      expect(file!.mode, DiffFileMode.text);
      expect(file.oldSizeBytes, 812);
      expect(file.newSizeBytes, 918);
      expect(file.lines, hasLength(3));
      expect(file.lines[1].op, DiffLineOp.removed);
    });

    test('Binärdatei kommt ohne Zeilen', () {
      final file = DiffFileRepository.parseFile(_raw, '2026/neu.pdf');

      expect(file!.mode, DiffFileMode.binary);
      expect(file.lines, isEmpty);
      expect(file.oldSizeBytes, isNull);
    });

    test('unbekannter Pfad liefert null (404 PATH_NOT_FOUND)', () {
      expect(DiffFileRepository.parseFile(_raw, 'gibt/es/nicht.txt'), isNull);
    });

    test('Objekt statt Liste ist ein Formatfehler', () {
      expect(
        () => DiffFileRepository.parseFile('{"path": "a.txt"}', 'a.txt'),
        throwsFormatException,
      );
    });

    test('kaputtes JSON ist ein Formatfehler', () {
      expect(
        () => DiffFileRepository.parseFile('[{"path": ', 'a.txt'),
        throwsFormatException,
      );
    });
  });

  group('DiffFileRepository.loadFile', () {
    test('nutzt die injizierte Datenquelle', () async {
      final repository = DiffFileRepository(readJson: () async => _raw);

      final file = await repository.loadFile('archiv/a.txt');

      expect(file!.path, 'archiv/a.txt');
    });

    test('Asset-Pfad zeigt auf die Mock-Datei', () {
      expect(
        DiffFileRepository.defaultAssetPath,
        'assets/mock/diff_files.json',
      );
    });
  });
}
