/// Datenmodell `Job` nach `docs/api.md` („Job (ein Lauf)").
///
/// Ein Job ist ein Trockenlauf oder eine echte Sicherung. Die Trennung läuft
/// ausschließlich über `mode` – ein Trockenlauf erzeugt keinen Snapshot.
library;

/// Art des Laufs.
enum JobMode {
  dryRun('dry_run', 'Trockenlauf'),
  backup('backup', 'Sicherung');

  const JobMode(this.wire, this.label);

  final String wire;

  /// Anzeigetext in der Oberfläche.
  final String label;

  static JobMode parse(Object? value) {
    for (final mode in JobMode.values) {
      if (mode.wire == value) {
        return mode;
      }
    }
    throw FormatException('Unbekannter Job-Modus: $value');
  }
}

/// Zustand eines Laufs.
enum JobState {
  queued('queued', 'in Warteschlange'),
  running('running', 'läuft'),
  done('done', 'fertig'),
  failed('failed', 'fehlgeschlagen'),
  cancelled('cancelled', 'abgebrochen');

  const JobState(this.wire, this.label);

  final String wire;

  /// Anzeigetext in der Oberfläche.
  final String label;

  static JobState parse(Object? value) {
    for (final state in JobState.values) {
      if (state.wire == value) {
        return state;
      }
    }
    throw FormatException('Unbekannter Job-Zustand: $value');
  }
}
/// Ergebnis eines Laufs (`result` bei `state = done`).
class JobResult {
  const JobResult({
    this.snapshotId,
    this.newFiles,
    this.changedFiles,
    this.deletedFiles,
    this.bytesTransferred,
    this.durationMs,
    this.wroteAnything,
  });

  /// Nur bei `mode = backup` gesetzt – ein Trockenlauf erzeugt keinen Snapshot.
  final String? snapshotId;
  final int? newFiles;
  final int? changedFiles;
  final int? deletedFiles;

  /// Wirklich übertragene Bytes, nicht die Quellgröße.
  final int? bytesTransferred;
  final int? durationMs;

  /// Bei `mode = dry_run` immer `false`.
  final bool? wroteAnything;

  static JobResult fromJson(Map<String, dynamic> json, String jobId) {
    return JobResult(
      snapshotId: Job._asString(json['snapshot_id'], 'result.snapshot_id'),
      newFiles: Job._asInt(json['new_files'], 'result.new_files', jobId),
      changedFiles:
          Job._asInt(json['changed_files'], 'result.changed_files', jobId),
      deletedFiles:
          Job._asInt(json['deleted_files'], 'result.deleted_files', jobId),
      bytesTransferred: Job._asInt(
          json['bytes_transferred'], 'result.bytes_transferred', jobId),
      durationMs: Job._asInt(json['duration_ms'], 'result.duration_ms', jobId),
      wroteAnything:
          Job._asBool(json['wrote_anything'], 'result.wrote_anything', jobId),
    );
  }
}
/// Ein Lauf (Trockenlauf oder echte Sicherung).
class Job {
  const Job({
    required this.id,
    required this.sourceId,
    required this.mode,
    required this.state,
    required this.startedAt,
    this.targetId,
    this.phase,
    this.finishedAt,
    this.result,
    this.errorCode,
    this.errorMessage,
  });

  final String id;
  final String sourceId;
  final String? targetId;
  final JobMode mode;
  final JobState state;

  /// `scan`, `compare`, `transfer`, `verify`, `cleanup`; `null` = unbekannt.
  final String? phase;
  final DateTime startedAt;
  final DateTime? finishedAt;
  final JobResult? result;

  /// Nur bei `state = failed` gefüllt (`error.code`), z. B. `TARGET_FULL`.
  final String? errorCode;

  /// Nur bei `state = failed` gefüllt (`error.message`).
  final String? errorMessage;

  factory Job.fromJson(Map<String, dynamic> json) {
    final id = _asString(json['id'], 'id');
    if (id == null || id.isEmpty) {
      throw const FormatException('Job ohne "id"');
    }
    final sourceId = _asString(json['source_id'], 'source_id');
    if (sourceId == null || sourceId.isEmpty) {
      throw FormatException('Job "$id" ohne "source_id"');
    }
    if (!json.containsKey('mode')) {
      throw FormatException('Job "$id" ohne "mode"');
    }
    if (!json.containsKey('state')) {
      throw FormatException('Job "$id" ohne "state"');
    }
    final startedAt = _asTime(json['started_at'], id);
    if (startedAt == null) {
      throw FormatException('Job "$id" ohne "started_at"');
    }

    JobResult? result;
    final resultJson = json['result'];
    if (resultJson != null) {
      if (resultJson is! Map) {
        throw FormatException('Job "$id": "result" ist kein Objekt');
      }
      result = JobResult.fromJson(Map<String, dynamic>.from(resultJson), id);
    }

    String? errorCode;
    String? errorMessage;
    final errorJson = json['error'];
    if (errorJson != null) {
      if (errorJson is! Map) {
        throw FormatException('Job "$id": "error" ist kein Objekt');
      }
      errorCode = _asString(errorJson['code'], 'error.code');
      errorMessage = _asString(errorJson['message'], 'error.message');
    }

    return Job(
      id: id,
      sourceId: sourceId,
      targetId: _asString(json['target_id'], 'target_id'),
      mode: JobMode.parse(json['mode']),
      state: JobState.parse(json['state']),
      phase: _asString(json['phase'], 'phase'),
      startedAt: startedAt,
      finishedAt: _asTime(json['finished_at'], id),
      result: result,
      errorCode: errorCode,
      errorMessage: errorMessage,
    );
  }

  static String? _asString(Object? value, String field) {
    if (value == null) {
      return null;
    }
    if (value is String) {
      return value;
    }
    throw FormatException('Feld "$field" muss ein String sein '
        '(war: ${value.runtimeType})');
  }

  static int? _asInt(Object? value, String field, String jobId) {
    if (value == null) {
      return null;
    }
    if (value is int) {
      return value;
    }
    throw FormatException('Job "$jobId": Feld "$field" muss eine ganze Zahl '
        'sein (war: ${value.runtimeType})');
  }

  static bool? _asBool(Object? value, String field, String jobId) {
    if (value == null) {
      return null;
    }
    if (value is bool) {
      return value;
    }
    throw FormatException('Job "$jobId": Feld "$field" muss true/false/null '
        'sein (war: ${value.runtimeType})');
  }

  static DateTime? _asTime(Object? value, String jobId) {
    if (value == null) {
      return null;
    }
    if (value is! String) {
      throw FormatException('Job "$jobId": Zeitstempel muss ein String sein '
          '(war: ${value.runtimeType})');
    }
    final parsed = DateTime.tryParse(value);
    if (parsed == null) {
      throw FormatException('Job "$jobId": kein ISO-8601-Zeitstempel: $value');
    }
    return parsed;
  }
}

