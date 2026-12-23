import 'package:flutter_test/flutter_test.dart';

import 'package:app/models/source.dart';

void main() {
  group('Source.fromJson', () {
    test('liest eine zugeordnete Quelle vollständig', () {
      final source = Source.fromJson(<String, dynamic>{
        'id': 'k-backup',
        'label': r'K:\BACKUP',
        'kind': 'local',
        'origin': <String, dynamic>{
          'host': 'SOUNDSTATION',
          'path': r'K:\BACKUP',
        },
        'target_id': 'budisc',
        'enabled': true,
        'last_snapshot_id': 'a1b2c3d4',
        'last_run_at': '2026-12-24T02:41:31Z',
      });

      expect(source.id, 'k-backup');
      expect(source.label, r'K:\BACKUP');
      expect(source.kind, SourceKind.local);
      expect(source.host, 'SOUNDSTATION');
      expect(source.path, r'K:\BACKUP');
      expect(source.targetId, 'budisc');
      expect(source.hasTarget, isTrue);
      expect(source.enabled, isTrue);
      expect(source.lastSnapshotId, 'a1b2c3d4');
      expect(source.lastRunAt, DateTime.utc(2026, 12, 24, 2, 41, 31));
    });

    test('target_id null heißt „nicht zugeordnet"', () {
      final source = Source.fromJson(<String, dynamic>{
        'id': 'wsl-home',
        'kind': 'remote',
        'origin': <String, dynamic>{'path': '/home/tohan'},
        'target_id': null,
      });

      expect(source.targetId, isNull);
      expect(source.hasTarget, isFalse);
      expect(source.lastRunAt, isNull);
      expect(source.lastSnapshotId, isNull);
      // Ohne label zeigt die UI den Pfad.
      expect(source.displayLabel, '/home/tohan');
    });

    test('unbekannte Felder werden ignoriert', () {
      final source = Source.fromJson(<String, dynamic>{
        'id': 'k-ai-hq',
        'kind': 'local',
        'origin': <String, dynamic>{'path': r'K:\ai-hq'},
        'filter': <String>['*.tmp'],
        'transport': 'ssh',
      });

      expect(source.id, 'k-ai-hq');
      expect(source.enabled, isTrue, reason: 'fehlendes enabled gilt als an');
    });

    test('ohne id ist ein Formatfehler', () {
      expect(
        () => Source.fromJson(<String, dynamic>{
          'kind': 'local',
          'origin': <String, dynamic>{'path': '/x'},
        }),
        throwsFormatException,
      );
    });

    test('ohne kind ist ein Formatfehler', () {
      expect(
        () => Source.fromJson(<String, dynamic>{
          'id': 'x',
          'origin': <String, dynamic>{'path': '/x'},
        }),
        throwsFormatException,
      );
    });

    test('ohne origin.path ist ein Formatfehler', () {
      expect(
        () => Source.fromJson(<String, dynamic>{
          'id': 'x',
          'kind': 'local',
          'origin': <String, dynamic>{},
        }),
        throwsFormatException,
      );
    });

    test('unbekannte Art ist ein Formatfehler', () {
      expect(
        () => Source.fromJson(<String, dynamic>{
          'id': 'x',
          'kind': 'cloud',
          'origin': <String, dynamic>{'path': '/x'},
        }),
        throwsFormatException,
      );
    });

    test('falscher Typ in enabled ist ein Formatfehler', () {
      expect(
        () => Source.fromJson(<String, dynamic>{
          'id': 'x',
          'kind': 'local',
          'origin': <String, dynamic>{'path': '/x'},
          'enabled': 'ja',
        }),
        throwsFormatException,
      );
    });
  });

  group('Source.toJson', () {
    test('Rundreise erhält alle Felder', () {
      final original = Source(
        id: 'k-backup',
        label: r'K:\BACKUP',
        kind: SourceKind.remote,
        host: 'SOUNDSTATION',
        path: r'K:\BACKUP',
        targetId: 'budisc',
        enabled: false,
        lastSnapshotId: 'a1b2c3d4',
        lastRunAt: DateTime.utc(2026, 12, 24, 2, 41, 31),
      );

      final again = Source.fromJson(original.toJson());

      expect(again.id, original.id);
      expect(again.label, original.label);
      expect(again.kind, original.kind);
      expect(again.host, original.host);
      expect(again.path, original.path);
      expect(again.targetId, original.targetId);
      expect(again.enabled, original.enabled);
      expect(again.lastSnapshotId, original.lastSnapshotId);
      expect(again.lastRunAt, original.lastRunAt);
    });
  });

  group('Source.withTargetId', () {
    test('ändert nur die Zuordnung', () {
      const source = Source(
        id: 'wsl-home',
        kind: SourceKind.remote,
        path: '/home/tohan',
        host: 'renderstation',
      );

      final assigned = source.withTargetId('budisc');
      final cleared = assigned.withTargetId(null);

      expect(assigned.targetId, 'budisc');
      expect(assigned.path, source.path);
      expect(assigned.host, source.host);
      expect(cleared.targetId, isNull);
    });
  });

  group('Source.suggestId', () {
    test('leitet die Kennung aus dem Pfad ab', () {
      expect(Source.suggestId(r'K:\BACKUP', const <String>[]), 'k-backup');
      expect(Source.suggestId('/home/tohan', const <String>[]), 'home-tohan');
    });

    test('hängt bei Kollision -2, -3 … an', () {
      expect(Source.suggestId(r'K:\BACKUP', <String>['k-backup']), 'k-backup-2');
      expect(
        Source.suggestId(r'K:\BACKUP', <String>['k-backup', 'k-backup-2']),
        'k-backup-3',
      );
    });

    test('Pfad ohne Buchstaben/Ziffern ergibt „quelle"', () {
      expect(Source.suggestId('///', const <String>[]), 'quelle');
    });
  });
}
