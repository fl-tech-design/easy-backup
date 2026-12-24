import 'dart:convert';
import 'dart:io';

import 'catalog_source.dart';
import 'engine_settings.dart';

/// Ergebnis des Assistenten „Server einrichten".
class SetupOutcome {
  const SetupOutcome({
    required this.ok,
    this.alias,
    this.steps = const <String>[],
    this.error,
  });

  final bool ok;
  final String? alias;
  final List<String> steps;
  final String? error;
}

/// Richtet den Server-Zugang ein (für Tests austauschbar).
abstract interface class SetupRunner {
  Future<SetupOutcome> run({
    required String host,
    required String user,
    required String password,
    int port,
  });
}

/// Richtet den SSH-Zugang ein: `agent/main.py setup --host … --user … --json`.
///
/// Der Motor (ab 0.6.0) erzeugt den Schlüssel, hinterlegt ihn einmalig mit dem
/// Passwort am Ziel und schreibt `~/.ssh/config`. Das Passwort geht über
/// **stdin** (nicht als Argument – sonst stünde es in der Prozessliste) und
/// wird nirgends gespeichert. Nach Erfolg wird der neue Alias in `engine.json`
/// übernommen (`host`).
class EngineSetupRunner implements SetupRunner {
  EngineSetupRunner({
    EngineSettingsSink? settingsStore,
    String? pythonExecutable,
  })  : settingsStore = settingsStore ?? EngineSettingsStore(),
        pythonExecutable =
            pythonExecutable ?? (Platform.isWindows ? 'python' : 'python3');

  final EngineSettingsSink settingsStore;
  final String pythonExecutable;

  @override
  Future<SetupOutcome> run({
    required String host,
    required String user,
    required String password,
    int port = 22,
  }) async {
    final settings = await settingsStore.load();
    final Process process;
    try {
      process = await Process.start(pythonExecutable, <String>[
        settings.agentPath,
        'setup',
        '--host',
        host,
        '--user',
        user,
        '--port',
        '$port',
        '--password-stdin',
        '--json',
      ]);
    } on ProcessException catch (error) {
      throw CatalogError('Motor nicht aufrufbar: ${error.message}');
    }
    // Passwort über stdin – einmalig, wird nicht gespeichert.
    process.stdin.write('$password\n');
    await process.stdin.close();
    final stdout = await process.stdout.transform(utf8.decoder).join();
    final stderr = await process.stderr.transform(utf8.decoder).join();
    final code = await process.exitCode;
    final decoded = _decode(stdout);
    if (decoded == null) {
      throw CatalogError(
        'Der Motor hat keine lesbare Antwort geliefert: '
        '${stderr.trim().isEmpty ? 'Code $code' : stderr.trim()}',
      );
    }
    final payload = decoded['setup'];
    final steps = payload is Map<String, dynamic>
        ? (payload['steps'] as List<dynamic>? ?? const <dynamic>[])
            .whereType<String>()
            .toList()
        : <String>[];
    final alias = payload is Map<String, dynamic>
        ? payload['alias'] as String?
        : null;
    final ok = decoded['ok'] == true;
    final error = decoded['error'];
    if (ok && alias != null && alias.isNotEmpty) {
      // Der Assistent hat den Alias gerade angelegt – die App arbeitet damit.
      await settingsStore.save(settings.copyWith(host: alias));
    }
    return SetupOutcome(
      ok: ok,
      alias: alias,
      steps: steps,
      error: error is String && error.trim().isNotEmpty ? error : null,
    );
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
