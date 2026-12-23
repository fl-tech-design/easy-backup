import 'dart:convert';
import 'dart:io';

import '../models/diff_file.dart';
import 'catalog_source.dart';
import 'diff_file_source.dart';
import 'engine_settings.dart';

/// Vergleich **einer** Datei aus dem Repo (Ticket #15).
///
/// Ruft `agent/main.py diff-file --repo … --snapshot … --path … --json` auf –
/// genau der Vertrag aus `docs/api.md` („Datei-Vergleich (nur auf Klick)").
/// Gelesen wird nur das Repo, nie die Quelle.
class EngineDiffFileSource implements DiffFileSource {
  EngineDiffFileSource({
    EngineSettingsSink? settingsStore,
    String? pythonExecutable,
  })  : settingsStore = settingsStore ?? EngineSettingsStore(),
        pythonExecutable =
            pythonExecutable ?? (Platform.isWindows ? 'python' : 'python3');

  final EngineSettingsSink settingsStore;
  final String pythonExecutable;

  @override
  Future<DiffFile?> loadFile(
    String path, {
    String? snapshotId,
    String? againstSnapshotId,
  }) async {
    if (snapshotId == null || snapshotId.isEmpty) {
      // Ohne Stand gibt es nichts zu vergleichen – kein Raten.
      return null;
    }
    final settings = await settingsStore.load();
    final ProcessResult result;
    try {
      result = await Process.run(pythonExecutable, <String>[
        settings.agentPath,
        'diff-file',
        '--repo',
        settings.repoPath,
        '--snapshot',
        snapshotId,
        '--path',
        path,
        if (againstSnapshotId != null && againstSnapshotId.isNotEmpty) ...<String>[
          '--against',
          againstSnapshotId,
        ],
        '--json',
      ]);
    } on ProcessException catch (error) {
      throw CatalogError('Motor nicht aufrufbar: ${error.message}');
    }
    final stdout = result.stdout is String ? result.stdout as String : '';
    final decoded = _decode(stdout);
    if (result.exitCode != 0) {
      // Fehlender Pfad ist kein Fehler, sondern „nicht verfügbar".
      if (decoded?['code'] == 'PATH_NOT_FOUND') {
        return null;
      }
      final message = decoded?['error'];
      throw CatalogError(
        message is String && message.trim().isNotEmpty
            ? message
            : 'Der Motor endete mit Code ${result.exitCode}.',
      );
    }
    final payload = decoded?['diff_file'];
    if (decoded == null || payload is! Map<String, dynamic>) {
      throw CatalogError('Antwort ohne "diff_file".');
    }
    try {
      return DiffFile.fromJson(payload);
    } on FormatException catch (error) {
      throw CatalogError(error.message);
    }
  }

  static Map<String, dynamic>? _decode(String raw) {
    if (raw.trim().isEmpty) {
      return null;
    }
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FormatException {
      return null;
    }
  }
}
