import 'package:flutter_test/flutter_test.dart';

import 'package:app/util/format.dart';

void main() {
  group('formatBytes', () {
    test('null und negative Werte gelten als unbekannt (nicht 0)', () {
      expect(formatBytes(null), 'unbekannt');
      expect(formatBytes(-1), 'unbekannt');
    });

    test('Bytes ohne Einheitenwechsel', () {
      expect(formatBytes(0), '0 B');
      expect(formatBytes(512), '512 B');
    });

    test('rechnet dezimal mit 1024 und deutschem Komma', () {
      expect(formatBytes(1024), '1 KiB');
      expect(formatBytes(1500), '1,46 KiB');
      expect(formatBytes(2000397791232), '1,82 TiB');
      expect(formatBytes(956703965184), '891 GiB');
    });
  });

  group('formatTimestamp', () {
    test('null → unbekannt', () {
      expect(formatTimestamp(null), 'unbekannt');
    });

    test('formatiert lokal als TT.MM.JJJJ HH:MM', () {
      expect(
        formatTimestamp(DateTime(2026, 12, 23, 16, 9)),
        '23.12.2026 16:09',
      );
    });
  });
  group('formatDuration', () {
    test('null und negative Werte gelten als unbekannt (nicht 0 s)', () {
      expect(formatDuration(null), 'unbekannt');
      expect(formatDuration(-5), 'unbekannt');
    });

    test('Sekunden, Minuten und Stunden', () {
      expect(formatDuration(0), '0 s');
      expect(formatDuration(42000), '42 s');
      expect(formatDuration(691000), '11 min 31 s');
      expect(formatDuration(3600000), '1 h 0 min');
      expect(formatDuration(5400000), '1 h 30 min');
    });
  });
}
