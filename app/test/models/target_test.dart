import 'package:flutter_test/flutter_test.dart';

import 'package:app/models/target.dart';

void main() {
  const fullJson = <String, dynamic>{
    'id': 'budisc',
    'label': 'BUDISC (E:)',
    'host': 'SOUNDSTATION',
    'mount': r'E:\',
    'filesystem': 'NTFS',
    'size_bytes': 2000397791232,
    'free_bytes': 2000227909632,
    'encrypted': null,
    'repo_present': false,
    'status': 'uninitialized',
    'checked_at': '2026-12-23T16:09:00Z',
  };

  group('Target.fromJson', () {
    test('liest alle Felder aus docs/api.md', () {
      final target = Target.fromJson(Map<String, dynamic>.of(fullJson));

      expect(target.id, 'budisc');
      expect(target.label, 'BUDISC (E:)');
      expect(target.host, 'SOUNDSTATION');
      expect(target.mount, r'E:\');
      expect(target.filesystem, 'NTFS');
      expect(target.sizeBytes, 2000397791232);
      expect(target.freeBytes, 2000227909632);
      expect(target.encrypted, isNull);
      expect(target.repoPresent, isFalse);
      expect(target.status, TargetStatus.uninitialized);
      expect(target.checkedAt, DateTime.utc(2026, 12, 23, 16, 9));
    });

    test('unbekannte Zusatzfelder werden ignoriert', () {
      final json = Map<String, dynamic>.of(fullJson)
        ..['zukunft_feld'] = 'egal'
        ..['verschluesselt_detail'] = <String, dynamic>{'x': 1};

      expect(Target.fromJson(json).id, 'budisc');
    });

    test('fehlende Felder bleiben null statt 0', () {
      final target = Target.fromJson(<String, dynamic>{
        'id': 'tera-t2',
        'status': 'readonly',
      });

      expect(target.sizeBytes, isNull);
      expect(target.freeBytes, isNull);
      expect(target.encrypted, isNull);
      expect(target.repoPresent, isNull);
      expect(target.checkedAt, isNull);
      expect(target.displayLabel, 'tera-t2');
    });

    test('fehlende id ist ein Fehler', () {
      expect(
        () => Target.fromJson(<String, dynamic>{'status': 'ok'}),
        throwsFormatException,
      );
    });

    test('fehlender status ist ein Fehler (nicht raten)', () {
      expect(
        () => Target.fromJson(<String, dynamic>{'id': 'x'}),
        throwsFormatException,
      );
    });

    test('unbekannter status ist ein Fehler', () {
      expect(
        () => Target.fromJson(<String, dynamic>{'id': 'x', 'status': 'vielleicht'}),
        throwsFormatException,
      );
    });

    test('falscher Typ für Bytes ist ein Fehler', () {
      final json = Map<String, dynamic>.of(fullJson)
        ..['free_bytes'] = '1,82 TiB';

      expect(() => Target.fromJson(json), throwsFormatException);
    });

    test('negativer freier Platz ist ein Fehler', () {
      final json = Map<String, dynamic>.of(fullJson)..['free_bytes'] = -5;

      expect(() => Target.fromJson(json), throwsFormatException);
    });

    test('error-Objekt wird übernommen', () {
      final json = Map<String, dynamic>.of(fullJson)
        ..['status'] = 'error'
        ..['error'] = <String, dynamic>{
          'code': 'TARGET_FULL',
          'message': 'Ziel voll',
        };

      final target = Target.fromJson(json);
      expect(target.status, TargetStatus.error);
      expect(target.errorCode, 'TARGET_FULL');
      expect(target.errorMessage, 'Ziel voll');
    });
  });

  group('TargetStatus', () {
    test('alle sechs Werte aus dem API-Vertrag sind bekannt', () {
      expect(TargetStatus.parse('ok'), TargetStatus.ok);
      expect(TargetStatus.parse('full'), TargetStatus.full);
      expect(TargetStatus.parse('readonly'), TargetStatus.readonly);
      expect(TargetStatus.parse('missing'), TargetStatus.missing);
      expect(
        TargetStatus.parse('uninitialized'),
        TargetStatus.uninitialized,
      );
      expect(TargetStatus.parse('error'), TargetStatus.error);
    });

    test('Anzeigetexte laut docs/api.md', () {
      expect(TargetStatus.ok.label, 'bereit');
      expect(TargetStatus.full.label, 'Platte voll');
      expect(TargetStatus.readonly.label, 'nur lesbar');
      expect(TargetStatus.missing.label, 'nicht angeschlossen');
      expect(TargetStatus.uninitialized.label, 'kein Repository');
      expect(TargetStatus.error.label, 'Fehler beim Prüfen');
    });
  });
}
