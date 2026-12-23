import 'package:flutter_test/flutter_test.dart';

import 'package:app/models/diff_file.dart';
import 'package:app/models/diff_pair.dart';

DiffLine _context(String text, int oldLine, int newLine) => DiffLine(
  op: DiffLineOp.context,
  text: text,
  oldLine: oldLine,
  newLine: newLine,
);

DiffLine _removed(String text, int line) =>
    DiffLine(op: DiffLineOp.removed, text: text, oldLine: line);

DiffLine _added(String text, int line) =>
    DiffLine(op: DiffLineOp.added, text: text, newLine: line);

void main() {
  group('pairDiffLines', () {
    test('leere Liste ergibt keine Zeilen', () {
      expect(pairDiffLines(const <DiffLine>[]), isEmpty);
    });

    test('Kontext-Zeilen stehen allein und beidseitig', () {
      final rows = pairDiffLines(<DiffLine>[_context('Stand', 4, 4)]);

      expect(rows, hasLength(1));
      expect(rows.single.isContext, isTrue);
      expect(rows.single.oldText, 'Stand');
      expect(rows.single.newText, 'Stand');
      expect(rows.single.oldLine, same(rows.single.newLine));
    });

    test('entfernt und hinzugefügt werden paarweise gegenübergestellt', () {
      final rows = pairDiffLines(<DiffLine>[
        _context('Stand', 4, 4),
        _removed('alt', 5),
        _added('neu', 5),
        _context('Dateien:', 6, 6),
      ]);

      expect(rows, hasLength(3));
      expect(rows[1].oldText, 'alt');
      expect(rows[1].newText, 'neu');
      expect(rows[1].isContext, isFalse);
      expect(rows[1].oldLine?.oldLine, 5);
      expect(rows[1].newLine?.newLine, 5);
      expect(rows[2].isContext, isTrue);
    });

    test('mehr entfernt als hinzugefügt: die Rest-Zeile hat nur links', () {
      final rows = pairDiffLines(<DiffLine>[
        _removed('a', 1),
        _removed('b', 2),
        _removed('c', 3),
        _added('A', 1),
      ]);

      expect(rows, hasLength(3));
      expect(rows[0].newText, 'A');
      expect(rows[1].oldText, 'b');
      expect(rows[1].newLine, isNull);
      expect(rows[2].oldText, 'c');
      expect(rows[2].newLine, isNull);
    });

    test('mehr hinzugefügt als entfernt: die Rest-Zeile hat nur rechts', () {
      final rows = pairDiffLines(<DiffLine>[
        _removed('a', 1),
        _added('A', 1),
        _added('B', 2),
      ]);

      expect(rows, hasLength(2));
      expect(rows[0].oldText, 'a');
      expect(rows[0].newText, 'A');
      expect(rows[1].oldLine, isNull);
      expect(rows[1].newText, 'B');
    });

    test('nur hinzugefügt (neue Datei) ergibt einseitige Zeilen', () {
      final rows = pairDiffLines(<DiffLine>[
        _added('Zeile 1', 1),
        _added('Zeile 2', 2),
      ]);

      expect(rows, hasLength(2));
      expect(rows.every((row) => row.oldLine == null), isTrue);
      expect(rows.every((row) => row.isContext), isFalse);
      expect(rows.first.newText, 'Zeile 1');
    });

    test('zwei getrennte Änderungs-Blöcke bleiben getrennt', () {
      final rows = pairDiffLines(<DiffLine>[
        _removed('alt-1', 1),
        _added('neu-1', 1),
        _context('Mitte', 2, 2),
        _removed('alt-3', 3),
        _added('neu-3', 3),
      ]);

      expect(rows, hasLength(3));
      expect(rows[1].isContext, isTrue);
      expect(rows[2].oldText, 'alt-3');
      expect(rows[2].newText, 'neu-3');
    });

    test('Reihenfolge im Block ist egal: `+` vor `-` wird auch gepaart', () {
      final rows = pairDiffLines(<DiffLine>[
        _added('neu', 9),
        _removed('alt', 9),
      ]);

      expect(rows, hasLength(1));
      expect(rows.single.oldText, 'alt');
      expect(rows.single.newText, 'neu');
    });
  });
}
