/// Zustandsanzeige einer Quelle – genau die Werte, die das Ticket unter
/// „Status-Karte" verlangt und `docs/api.md` unter `GET /sources/{id}/status`
/// beschreibt.
///
/// Die Werte werden aus dem **neuesten Job der Quelle** abgeleitet
/// (`app/assets/mock/jobs.json`, entspricht `GET /jobs`). Gibt es keinen Job,
/// ist [hasRun] `false` – die UI zeigt dann „Noch keine Sicherung" statt
/// erfundener Nullen.
library;

import 'job.dart';
import 'source.dart';

class SourceStatus {
  const SourceStatus({
    required this.sourceId,
    this.jobId,
    this.mode,
    this.state,
    this.newFiles,
    this.changedFiles,
    this.deletedFiles,
    this.bytesTransferred,
    this.durationMs,
    this.finishedAt,
    this.errorCode,
    this.errorMessage,
    this.lastSnapshotId,
    this.lastRunAt,
  });

  final String sourceId;

  /// Kennung des neuesten Jobs; `null` = noch nie gelaufen.
  final String? jobId;
  final JobMode? mode;
  final JobState? state;

  /// Änderungen gegenüber dem vorherigen Stand (`result` des Jobs).
  final int? newFiles;
  final int? changedFiles;
  final int? deletedFiles;

  /// Wirklich übertragene Bytes.
  final int? bytesTransferred;
  final int? durationMs;
  final DateTime? finishedAt;

  /// Nur bei `state = failed`, z. B. `TARGET_FULL`.
  final String? errorCode;
  final String? errorMessage;

  /// Letzter erfolgreicher Snapshot und Zeitpunkt des letzten Laufs.
  final String? lastSnapshotId;
  final DateTime? lastRunAt;

  /// Gab es schon einen Lauf für diese Quelle?
  bool get hasRun => jobId != null;

  /// Ist der letzte Lauf fehlgeschlagen?
  bool get failed => state == JobState.failed;

  /// Liegen Änderungszahlen vor? (Bei `queued`/`running`/`failed` nicht.)
  bool get hasChanges =>
      newFiles != null || changedFiles != null || deletedFiles != null;

  /// Baut die Anzeige aus dem neuesten Job dieser Quelle.
  factory SourceStatus.fromJobs(Source source, List<Job> jobs) {
    Job? newest;
    for (final job in jobs) {
      if (job.sourceId != source.id) {
        continue;
      }
      if (newest == null || job.startedAt.isAfter(newest.startedAt)) {
        newest = job;
      }
    }
    final result = newest?.result;
    return SourceStatus(
      sourceId: source.id,
      jobId: newest?.id,
      mode: newest?.mode,
      state: newest?.state,
      newFiles: result?.newFiles,
      changedFiles: result?.changedFiles,
      deletedFiles: result?.deletedFiles,
      bytesTransferred: result?.bytesTransferred,
      durationMs: result?.durationMs,
      finishedAt: newest?.finishedAt,
      errorCode: newest?.errorCode,
      errorMessage: newest?.errorMessage,
      // Die Registry kennt den letzten Snapshot; fehlt er dort, gilt der
      // Snapshot aus dem Job-Ergebnis.
      lastSnapshotId: source.lastSnapshotId ?? result?.snapshotId,
      lastRunAt: source.lastRunAt ?? newest?.finishedAt ?? newest?.startedAt,
    );
  }
}
