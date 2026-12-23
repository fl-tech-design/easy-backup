import 'package:flutter_test/flutter_test.dart';

import 'package:app/models/job.dart';
import 'package:app/models/source.dart';
import 'package:app/models/source_status.dart';

Source _source({
  String id = 'k-backup',
  String? targetId = 'budisc',
  String? lastSnapshotId,
  DateTime? lastRunAt,
}) =>
    Source(
      id: id,
      kind: SourceKind.local,
      path: '/x',
      targetId: targetId,
      lastSnapshotId: lastSnapshotId,
      lastRunAt: lastRunAt,
    );

Job _job({
  String id = 'job-1',
  String sourceId = 'k-backup',
  JobMode mode = JobMode.backup,
  JobState state = JobState.done,
  DateTime? startedAt,
  JobResult? result,
  String? errorCode,
  String? errorMessage,
}) =>
    Job(
      id: id,
      sourceId: sourceId,
      mode: mode,
      state: state,
      startedAt: startedAt ?? DateTime.utc(2026, 12, 24, 2, 40),
      result: result,
      errorCode: errorCode,
      errorMessage: errorMessage,
    );

void main() {
  group('SourceStatus.fromJobs', () {
    test('ohne Job gibt es keinen Lauf – keine erfundenen Nullen', () {
      final status = SourceStatus.fromJobs(_source(), const <Job>[]);

      expect(status.hasRun, isFalse);
      expect(status.newFiles, isNull);
      expect(status.bytesTransferred, isNull);
      expect(status.lastSnapshotId, isNull);
      expect(status.lastRunAt, isNull);
    });

    test('nimmt den neuesten Job der Quelle, nicht fremde Quellen', () {
      final status = SourceStatus.fromJobs(_source(), <Job>[
        _job(
          id: 'alt',
          startedAt: DateTime.utc(2026, 12, 20, 1),
          result: const JobResult(newFiles: 1),
        ),
        _job(
          id: 'fremd',
          sourceId: 'k-ai-hq',
          startedAt: DateTime.utc(2026, 12, 26, 1),
          result: const JobResult(newFiles: 99),
        ),
        _job(
          id: 'neu',
          startedAt: DateTime.utc(2026, 12, 24, 2),
          result: const JobResult(
            snapshotId: 'a1b2c3d4',
            newFiles: 1203,
            changedFiles: 87,
            deletedFiles: 12,
            bytesTransferred: 2411724800,
            durationMs: 691000,
            wroteAnything: true,
          ),
        ),
      ]);

      expect(status.hasRun, isTrue);
      expect(status.jobId, 'neu');
      expect(status.newFiles, 1203);
      expect(status.changedFiles, 87);
      expect(status.deletedFiles, 12);
      expect(status.bytesTransferred, 2411724800);
      expect(status.durationMs, 691000);
      expect(status.hasChanges, isTrue);
      expect(status.failed, isFalse);
      // Ohne Registry-Snapshot gilt der Snapshot aus dem Job-Ergebnis.
      expect(status.lastSnapshotId, 'a1b2c3d4');
    });

    test('der letzte Snapshot der Registry hat Vorrang', () {
      final status = SourceStatus.fromJobs(
        _source(
          lastSnapshotId: 'registry123',
          lastRunAt: DateTime.utc(2026, 12, 24, 3),
        ),
        <Job>[
          _job(
            startedAt: DateTime.utc(2026, 12, 24, 2),
            result: const JobResult(snapshotId: 'aus-dem-job'),
          ),
        ],
      );

      expect(status.lastSnapshotId, 'registry123');
      expect(status.lastRunAt, DateTime.utc(2026, 12, 24, 3));
    });

    test('fehlgeschlagener Lauf trägt den Fehlercode', () {
      final status = SourceStatus.fromJobs(_source(), <Job>[
        _job(
          id: 'kaputt',
          state: JobState.failed,
          errorCode: 'TARGET_FULL',
          errorMessage: 'Ziel ist voll',
        ),
      ]);

      expect(status.failed, isTrue);
      expect(status.state, JobState.failed);
      expect(status.errorCode, 'TARGET_FULL');
      expect(status.errorMessage, 'Ziel ist voll');
      // Ein fehlgeschlagener Lauf meldet keine Änderungszahlen.
      expect(status.hasChanges, isFalse);
    });

    test('Trockenlauf liefert Änderungen ohne Snapshot', () {
      final status = SourceStatus.fromJobs(_source(targetId: null), <Job>[
        _job(
          mode: JobMode.dryRun,
          result: const JobResult(
            newFiles: 14,
            changedFiles: 3,
            deletedFiles: 0,
            bytesTransferred: 0,
            wroteAnything: false,
          ),
        ),
      ]);

      expect(status.mode, JobMode.dryRun);
      expect(status.hasChanges, isTrue);
      expect(status.newFiles, 14);
      expect(status.lastSnapshotId, isNull);
    });
  });
}
