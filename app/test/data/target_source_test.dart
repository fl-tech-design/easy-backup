import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/target_source.dart';
import 'package:app/models/target.dart';

void main() {
  group('TargetRepository.parseTargets', () {
    test('liest die zwei Mock-Ziele', () {
      final targets = TargetRepository.parseTargets(r'''
        [
          {"id": "budisc", "label": "BUDISC (E:)", "filesystem": "NTFS",
           "size_bytes": 2000397791232, "free_bytes": 2000227909632,
           "encrypted": null, "repo_present": false,
           "status": "uninitialized"},
          {"id": "tera-t2", "label": "4 TERA T2 (L:)", "filesystem": "FAT32",
           "size_bytes": 956703965184, "free_bytes": 214748364800,
           "encrypted": false, "repo_present": false, "status": "readonly"}
        ]
      ''');

      expect(targets, hasLength(2));
      expect(targets.first.id, 'budisc');
      expect(targets.first.status, TargetStatus.uninitialized);
      expect(targets.last.id, 'tera-t2');
      expect(targets.last.status, TargetStatus.readonly);
      expect(targets.last.filesystem, 'FAT32');
    });

    test('kaputtes JSON ist ein Formatfehler', () {
      expect(
        () => TargetRepository.parseTargets('{kein json'),
        throwsFormatException,
      );
    });

    test('Objekt statt Liste ist ein Formatfehler', () {
      expect(
        () => TargetRepository.parseTargets('{"targets": []}'),
        throwsFormatException,
      );
    });

    test('Eintrag mit falschem Typ ist ein Formatfehler', () {
      expect(
        () => TargetRepository.parseTargets('["budisc"]'),
        throwsFormatException,
      );
    });
  });

  group('TargetRepository.loadTargets', () {
    test('nutzt die injizierte Datenquelle', () async {
      var calls = 0;
      final repository = TargetRepository(
        readJson: () async {
          calls++;
          return '[{"id": "budisc", "status": "ok"}]';
        },
      );

      final targets = await repository.loadTargets();

      expect(calls, 1);
      expect(targets.single.id, 'budisc');
      expect(targets.single.status, TargetStatus.ok);
    });

    test('Asset-Pfad zeigt auf die Mock-Datei', () {
      expect(
        TargetRepository.defaultAssetPath,
        'assets/mock/targets.json',
      );
    });
  });
}
