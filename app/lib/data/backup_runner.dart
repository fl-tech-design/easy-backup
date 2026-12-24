import 'dart:convert';
import 'dart:io';

import 'engine_settings.dart';

/// Ergebnis eines echten Sicherungslaufs (Ticket #5).
///
/// Der Motor antwortet mit `--json`; hier wird daraus genau das, was die
/// Oberfläche braucht. Fehler werden **nicht** verschluckt: `ok = false` und
/// `error` gefüllt, damit die Anzeige den Grund nennt.
class BackupOutcome {
  const BackupOutcome({
    required this.ok,
    this.snapshotId,
    this.files = 0,
    this.bytes = 0,
    this.blocksNew = 0,
    this.bytesNew = 0,
    this.durationSeconds = 0,
    this.filesNew = 0,
    this.filesChanged = 0,
    this.filesDeleted = 0,
    this.transferredFiles = 0,
    this.transferredBytes = 0,
    this.remote,
    this.error,
  });

  final bool ok;
  final String? snapshotId;
  final int files;
  final int bytes;
  final int blocksNew;
  final int bytesNew;
  final double durationSeconds;
  final int filesNew;
  final int filesChanged;
  final int filesDeleted;
  final int transferredFiles;
  final int transferredBytes;

  /// `host:/E:/Backup 01`, wenn übertragen wurde.
  final String? remote;

  /// Klartext des Fehlers; `null` bei Erfolg.
  final String? error;

  /// Kurzfassung für die Anzeige.
  List<String> get lines {
    if (!ok) {
      return <String>['Sicherung fehlgeschlagen', error ?? 'ohne Begründung'];
    }
    return <String>[
      'Snapshot ${snapshotId ?? '?'} – complete',
      '$files Dateien · $bytes Bytes · $blocksNew neue Blöcke',
      '+$filesNew neu · $filesChanged geändert · −$filesDeleted gelöscht',
      'Dauer ${durationSeconds.toStringAsFixed(2)} s',
      if (remote != null)
        'Übertragen: $transferredFiles Dateien ($transferredBytes Bytes) → $remote',
    ];
  }
}

/// Führt einen Sicherungslauf aus (Motor als Unterprozess).
abstract interface class BackupRunner {
  Future<BackupOutcome> run({
    required String sourcePath,
    required EngineSettings settings,
    required String mount,
  });
}

/// Ruft `agent/main.py` auf: `init` (falls nötig) und `backup --remote …`.
class EngineBackupRunner implements BackupRunner {
  EngineBackupRunner({String? pythonExecutable})
      : pythonExecutable =
            pythonExecutable ?? (Platform.isWindows ? 'python' : 'python3');

  final String pythonExecutable;

  @override
  Future<BackupOutcome> run({
    required String sourcePath,
    required EngineSettings settings,
    required String mount,
  }) async {
    if (EngineSettings.driveLetterOf(mount).isEmpty) {
      return const BackupOutcome(
        ok: false,
        error: 'Das gewählte Ziel meldet kein Laufwerk – nichts gesichert.',
      );
    }
    final repoFile = File(
      '${settings.repoPath}${Platform.pathSeparator}repo.json',
    );
    if (!await repoFile.exists()) {
      final init = await _call(<String>[
        settings.agentPath,
        'init',
        '--repo',
        settings.repoPath,
        '--json',
      ]);
      if (init.exitCode != 0) {
        return _failure(init);
      }
    }
    final result = await _call(<String>[
      settings.agentPath,
      'backup',
      '--repo',
      settings.repoPath,
      '--source',
      sourcePath,
      '--tag',
      tagFor(sourcePath),
      '--remote',
      settings.remoteTargetFor(mount),
      '--json',
    ]);
    if (result.exitCode != 0) {
      return _failure(result);
    }
    final decoded = _decode(result.stdout);
    if (decoded == null) {
      return BackupOutcome(
        ok: false,
        error: 'Der Motor hat keine lesbare Antwort geliefert.',
      );
    }
    final snapshot = decoded['snapshot'];
    final stats = snapshot is Map<String, dynamic>
        ? snapshot['stats']
        : const <String, dynamic>{};
    final transfer = decoded['transfer'];
    return BackupOutcome(
      ok: decoded['ok'] == true,
      snapshotId: snapshot is Map<String, dynamic>
          ? snapshot['id'] as String?
          : null,
      files: _int(stats, 'files'),
      bytes: _int(stats, 'bytes'),
      blocksNew: _int(stats, 'blocks_new'),
      bytesNew: _int(stats, 'bytes_new'),
      durationSeconds: _number(stats, 'duration_s'),
      filesNew: _int(stats, 'files_new'),
      filesChanged: _int(stats, 'files_changed'),
      filesDeleted: _int(stats, 'files_deleted'),
      transferredFiles: _int(transfer, 'files'),
      transferredBytes: _int(transfer, 'bytes'),
      remote: transfer is Map<String, dynamic>
          ? transfer['remote'] as String?
          : null,
      error: decoded['error'] as String?,
    );
  }

  /// Kurzname aus dem Ordnernamen – nur Buchstaben, Ziffern und `-`.
  static String tagFor(String path) {
    final name = path.split(Platform.pathSeparator).where((part) => part.isNotEmpty);
    final base = name.isEmpty ? 'quelle' : name.last;
    final cleaned = base
        .toLowerCase()
        .replaceAll(RegExp('[^a-z0-9]+'), '-')
        .replaceAll(RegExp('^-+|-+\$'), '');
    return cleaned.isEmpty ? 'quelle' : cleaned;
  }

  Future<ProcessResult> _call(List<String> arguments) {
    return Process.run(pythonExecutable, arguments);
  }

  BackupOutcome _failure(ProcessResult result) {
    final decoded = _decode(result.stdout);
    final message = decoded?['error'] as String?;
    final cleaned = message ??
        (result.stderr as String).trim().split('\n').first;
    return BackupOutcome(
      ok: false,
      error: cleaned.isEmpty ? 'Der Motor endete mit Code ${result.exitCode}.' : cleaned,
    );
  }

  static Map<String, dynamic>? _decode(Object? raw) {
    if (raw is! String || raw.trim().isEmpty) {
      return null;
    }
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  static int _int(Object? source, String key) {
    if (source is Map<String, dynamic>) {
      final value = source[key];
      if (value is int) {
        return value;
      }
      if (value is num) {
        return value.toInt();
      }
    }
    return 0;
  }

  static double _number(Object? source, String key) {
    if (source is Map<String, dynamic>) {
      final value = source[key];
      if (value is num) {
        return value.toDouble();
      }
    }
    return 0;
  }
}
