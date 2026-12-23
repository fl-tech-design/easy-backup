import 'package:flutter_test/flutter_test.dart';

import 'package:app/models/diff_file.dart';

void main() {
  group('DiffFile.fromJson', () {
    test('liest Textvergleich mit Kontext und alt/neu', () {
      final file = DiffFile.fromJson(<String, dynamic>{
        'path': 'archiv/a.txt',
        'mode': 'text',
        'context': 5,
        'old': <String, dynamic>{
          'size_bytes': 812,
          'modified_at': '2026-12-20T09:14:02Z',
        },
        'new': <String, dynamic>{
          'size_bytes': 918,
          'modified_at': '2026-12-23T21:05:44Z',
        },
        'lines': <dynamic>[
          <String, dynamic>{
            'op': ' ',
            'old_line': 4,
            'new_line': 4,
            'text': 'Stand: 20.12.2026',
          },
          <String, dynamic>{
            'op': '-',
            'old_line': 5,
            'new_line': null,
            'text': 'Bearbeiter: hansp',
          },
          <String, dynamic>{
            'op': '+',
            'old_line': null,
            'new_line': 5,
            'text': 'Bearbeiter: hansp, tohan',
          },
        ],
        'truncated': false,
      });

      expect(file.path, 'archiv/a.txt');
      expect(file.mode, DiffFileMode.text);
      expect(file.context, 5);
      expect(file.oldSizeBytes, 812);
      expect(file.newSizeBytes, 918);
      expect(file.oldModifiedAt, DateTime.utc(2026, 12, 20, 9, 14, 2));
      expect(file.newModifiedAt, DateTime.utc(2026, 12, 23, 21, 5, 44));
      expect(file.truncated, isFalse);
      expect(file.hasTextComparison, isTrue);

      expect(file.lines, hasLength(3));
      expect(file.lines.first.op, DiffLineOp.context);
      expect(file.lines.first.oldLine, 4);
      expect(file.lines.first.newLine, 4);
      expect(file.lines[1].op, DiffLineOp.removed);
      expect(file.lines[1].newLine, isNull);
      expect(file.lines[2].op, DiffLineOp.added);
      expect(file.lines[2].oldLine, isNull);
      expect(file.lines[2].text, 'Bearbeiter: hansp, tohan');
    });

    test('Binärdatei hat keinen Textvergleich', () {
      final file = DiffFile.fromJson(<String, dynamic>{
        'path': '2026/neu.pdf',
        'mode': 'binary',
        'old': null,
        'new': <String, dynamic>{
          'size_bytes': 40122,
          'modified_at': '2026-12-23T21:05:44Z',
        },
        'lines': <dynamic>[],
      });

      expect(file.mode, DiffFileMode.binary);
      expect(file.oldSizeBytes, isNull);
      expect(file.oldModifiedAt, isNull);
      expect(file.newSizeBytes, 40122);
      expect(file.lines, isEmpty);
      expect(file.hasTextComparison, isFalse);
    });

    test('gelöschte Datei hat keinen neuen Stand', () {
      final file = DiffFile.fromJson(<String, dynamic>{
        'path': 'alt/notiz.txt',
        'mode': 'text',
        'old': <String, dynamic>{
          'size_bytes': 340,
          'modified_at': '2025-09-30T12:00:00Z',
        },
        'new': null,
        'lines': <dynamic>[
          <String, dynamic>{
            'op': '-',
            'old_line': 1,
            'new_line': null,
            'text': 'alte Notiz',
          },
        ],
      });

      expect(file.newSizeBytes, isNull);
      expect(file.newModifiedAt, isNull);
      expect(file.oldSizeBytes, 340);
      expect(file.lines.single.op, DiffLineOp.removed);
    });

    test('gekürzte Antwort wird gemeldet', () {
      final file = DiffFile.fromJson(<String, dynamic>{
        'path': 'gross.txt',
        'mode': 'text',
        'lines': <dynamic>[],
        'truncated': true,
      });

      expect(file.truncated, isTrue);
    });

    test('unbekannte Vergleichsart ist ein Formatfehler', () {
      expect(
        () => DiffFile.fromJson(<String, dynamic>{
          'path': 'a.txt',
          'mode': 'bild',
        }),
        throwsFormatException,
      );
    });

    test('unbekannte Zeilenart ist ein Formatfehler', () {
      expect(
        () => DiffFile.fromJson(<String, dynamic>{
          'path': 'a.txt',
          'mode': 'text',
          'lines': <dynamic>[
            <String, dynamic>{'op': '~', 'text': 'x'},
          ],
        }),
        throwsFormatException,
      );
    });

    test('fehlender Text in einer Zeile ist ein Formatfehler', () {
      expect(
        () => DiffFile.fromJson(<String, dynamic>{
          'path': 'a.txt',
          'mode': 'text',
          'lines': <dynamic>[
            <String, dynamic>{'op': '+'},
          ],
        }),
        throwsFormatException,
      );
    });

    test('Zeilennummer 0 ist ein Formatfehler', () {
      expect(
        () => DiffFile.fromJson(<String, dynamic>{
          'path': 'a.txt',
          'mode': 'text',
          'lines': <dynamic>[
            <String, dynamic>{
              'op': ' ',
              'old_line': 0,
              'new_line': 0,
              'text': 'x',
            },
          ],
        }),
        throwsFormatException,
      );
    });
  });

  group('exceedsTextLimit (Ticket #6)', () {
    test('genau 1 MiB ist noch erlaubt', () {
      const file = DiffFile(
        path: 'a.txt',
        mode: DiffFileMode.text,
        oldSizeBytes: 1000,
        newSizeBytes: DiffFile.maxTextDiffBytes,
      );
      expect(file.exceedsTextLimit, isFalse);
    });

    test('ein Byte über 1 MiB ist zu groß', () {
      const file = DiffFile(
        path: 'a.txt',
        mode: DiffFileMode.text,
        newSizeBytes: DiffFile.maxTextDiffBytes + 1,
      );
      expect(file.exceedsTextLimit, isTrue);
    });

    test('auch der alte Stand zählt', () {
      const file = DiffFile(
        path: 'a.txt',
        mode: DiffFileMode.text,
        oldSizeBytes: DiffFile.maxTextDiffBytes + 1,
      );
      expect(file.exceedsTextLimit, isTrue);
    });

    test('unbekannte Größen gelten nicht als zu groß', () {
      const file = DiffFile(path: 'a.txt', mode: DiffFileMode.text);
      expect(file.exceedsTextLimit, isFalse);
    });
  });
}
