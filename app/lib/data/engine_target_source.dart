import 'dart:convert';
import 'dart:io';

import '../models/target.dart';
import 'catalog_source.dart';
import 'engine_settings.dart';
import 'target_source.dart';

/// Ziele kommen vom Ziel-Rechner: `agent/main.py targets --host … --folder …`.
///
/// Der Motor (ab 0.5.0) liest die lokalen Laufwerke am Ziel per `wmic` und
/// prüft je Laufwerk, ob im Zielordner ein Repo liegt (`repo.json`). Die
/// Antwort ist dieselbe Struktur wie `GET /targets` in `docs/api.md`.
class EngineTargetSource implements TargetSource {
  EngineTargetSource({
    EngineSettingsSink? settingsStore,
    String? pythonExecutable,
  })  : settingsStore = settingsStore ?? EngineSettingsStore(),
        pythonExecutable =
            pythonExecutable ?? (Platform.isWindows ? 'python' : 'python3');

  final EngineSettingsSink settingsStore;
  final String pythonExecutable;

  @override
  Future<List<Target>> loadTargets() async {
    final settings = await settingsStore.load();
    final ProcessResult result;
    try {
      result = await Process.run(pythonExecutable, <String>[
        settings.agentPath,
        'targets',
        '--host',
        settings.host,
        '--folder',
        settings.folder,
        '--json',
      ]);
    } on ProcessException catch (error) {
      throw CatalogError('Motor nicht aufrufbar: ${error.message}');
    }
    final stdout = result.stdout is String ? result.stdout as String : '';
    final decoded = _decode(stdout);
    if (result.exitCode != 0) {
      final message = decoded?['error'];
      throw CatalogError(
        message is String && message.trim().isNotEmpty
            ? message
            : 'Der Motor endete mit Code ${result.exitCode}.',
      );
    }
    final list = decoded?['targets'];
    if (decoded == null || list is! List) {
      throw CatalogError('Antwort ohne "targets".');
    }
    final targets = <Target>[];
    for (final entry in list) {
      if (entry is! Map<String, dynamic>) {
        throw CatalogError('Eintrag in "targets" ist kein Objekt.');
      }
      try {
        targets.add(Target.fromJson(entry));
      } on FormatException catch (error) {
        throw CatalogError(error.message);
      }
    }
    return targets;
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
