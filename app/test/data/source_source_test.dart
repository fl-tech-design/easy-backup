import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/source_source.dart';
import 'package:app/models/source.dart';

void main() {
  group('SourceRepository.parseSources', () {
    test('liest die drei Mock-Quellen', () {
      final sources = SourceRepository.parseSources(r'''
        [
          {"id": "k-backup", "label": "K:\\BACKUP", "kind": "local",
           "origin": {"host": "SOUNDSTATION", "path": "K:\\BACKUP"},
           "target_id": "budisc", "enabled": true,
           "last_snapshot_id": "a1b2c3d4",
           "last_run_at": "2026-12-24T02:41:31Z"},
          {"id": "k-ai-hq", "kind": "local",
           "origin": {"path": "K:\\ai-hq"}, "target_id": "budisc"},
          {"id": "wsl-home", "kind": "remote",
           "origin": {"host": "renderstation", "path": "/home/tohan"},
           "target_id": null}
        ]
      ''');

      expect(sources, hasLength(3));
      expect(sources.first.id, 'k-backup');
      expect(sources.first.targetId, 'budisc');
      expect(sources[1].label, isNull);
      expect(sources.last.kind, SourceKind.remote);
      expect(sources.last.hasTarget, isFalse);
    });

    test('kaputtes JSON ist ein Formatfehler', () {
      expect(
        () => SourceRepository.parseSources('{kein json'),
        throwsFormatException,
      );
    });

    test('Objekt statt Liste ist ein Formatfehler', () {
      expect(
        () => SourceRepository.parseSources('{"sources": []}'),
        throwsFormatException,
      );
    });

    test('Eintrag mit falschem Typ ist ein Formatfehler', () {
      expect(
        () => SourceRepository.parseSources('["k-backup"]'),
        throwsFormatException,
      );
    });

    test('Eintrag ohne Pfad ist ein Formatfehler', () {
      expect(
        () => SourceRepository.parseSources(
          '[{"id": "x", "kind": "local", "origin": {}}]',
        ),
        throwsFormatException,
      );
    });
  });

  group('SourceRepository.loadSources', () {
    test('nutzt die injizierte Datenquelle', () async {
      var calls = 0;
      final repository = SourceRepository(
        readJson: () async {
          calls++;
          return '[{"id": "x", "kind": "local", '
              '"origin": {"path": "/x"}}]';
        },
      );

      final sources = await repository.loadSources();

      expect(calls, 1);
      expect(sources.single.id, 'x');
      expect(sources.single.targetId, isNull);
    });

    test('Asset-Pfad zeigt auf die Mock-Datei', () {
      expect(
        SourceRepository.defaultAssetPath,
        'assets/mock/sources.json',
      );
    });
  });
}
