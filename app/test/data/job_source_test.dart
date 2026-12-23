import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/job_source.dart';
import 'package:app/models/job.dart';

void main() {
  group('JobRepository.parseJobs', () {
    test('liest Trockenlauf, Sicherung und Fehlerfall', () {
      final jobs = JobRepository.parseJobs(r'''
        [
          {"id": "job-1", "source_id": "k-backup", "target_id": "budisc",
           "mode": "backup", "state": "done", "phase": null,
           "started_at": "2026-12-24T02:40:02Z",
           "finished_at": "2026-12-24T02:41:31Z", "progress": null,
           "result": {"snapshot_id": "a1b2c3d4", "new_files": 1203,
                      "changed_files": 87, "deleted_files": 12,
                      "bytes_transferred": 2411724800,
                      "duration_ms": 691000, "wrote_anything": true},
           "error": null},
          {"id": "job-2", "source_id": "k-ai-hq", "mode": "dry_run",
           "state": "done", "started_at": "2026-12-24T02:45:10Z",
           "result": {"snapshot_id": null, "new_files": 14,
                      "changed_files": 3, "deleted_files": 0,
                      "bytes_transferred": 0, "duration_ms": 42000,
                      "wrote_anything": false}},
          {"id": "job-3", "source_id": "k-ai-hq", "mode": "backup",
           "state": "failed", "started_at": "2026-12-24T02:48:00Z",
           "result": null,
           "error": {"code": "TARGET_FULL", "message": "Ziel ist voll"}}
        ]
      ''');

      expect(jobs, hasLength(3));
      expect(jobs.first.mode, JobMode.backup);
      expect(jobs.first.state, JobState.done);
      expect(jobs.first.result?.snapshotId, 'a1b2c3d4');
      expect(jobs.first.result?.bytesTransferred, 2411724800);
      expect(jobs.first.finishedAt, DateTime.utc(2026, 12, 24, 2, 41, 31));

      expect(jobs[1].mode, JobMode.dryRun);
      expect(jobs[1].result?.snapshotId, isNull);
      expect(jobs[1].result?.wroteAnything, isFalse);

      expect(jobs.last.state, JobState.failed);
      expect(jobs.last.result, isNull);
      expect(jobs.last.errorCode, 'TARGET_FULL');
      expect(jobs.last.errorMessage, 'Ziel ist voll');
    });

    test('ohne source_id ist ein Formatfehler', () {
      expect(
        () => JobRepository.parseJobs(
          '[{"id": "job-1", "mode": "backup", "state": "done", '
          '"started_at": "2026-12-24T02:40:02Z"}]',
        ),
        throwsFormatException,
      );
    });

    test('unbekannter Modus ist ein Formatfehler', () {
      expect(
        () => JobRepository.parseJobs(
          '[{"id": "job-1", "source_id": "x", "mode": "sync", '
          '"state": "done", "started_at": "2026-12-24T02:40:02Z"}]',
        ),
        throwsFormatException,
      );
    });

    test('unbekannter Zustand ist ein Formatfehler', () {
      expect(
        () => JobRepository.parseJobs(
          '[{"id": "job-1", "source_id": "x", "mode": "backup", '
          '"state": "explodiert", "started_at": "2026-12-24T02:40:02Z"}]',
        ),
        throwsFormatException,
      );
    });

    test('Objekt statt Liste ist ein Formatfehler', () {
      expect(
        () => JobRepository.parseJobs('{"jobs": []}'),
        throwsFormatException,
      );
    });
  });

  group('JobRepository.loadJobs', () {
    test('nutzt die injizierte Datenquelle', () async {
      final repository = JobRepository(
        readJson: () async => '[{"id": "job-1", "source_id": "x", '
            '"mode": "backup", "state": "queued", '
            '"started_at": "2026-12-24T02:40:02Z"}]',
      );

      final jobs = await repository.loadJobs();

      expect(jobs.single.id, 'job-1');
      expect(jobs.single.state, JobState.queued);
    });

    test('Asset-Pfad zeigt auf die Mock-Datei', () {
      expect(JobRepository.defaultAssetPath, 'assets/mock/jobs.json');
    });
  });
}
