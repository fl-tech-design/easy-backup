import 'dart:convert';
import 'dart:io';

import 'config_dir.dart';

/// Einstellungen für den Motor: wohin gesichert wird und wo er liegt.
///
/// Bewusst eine eigene kleine JSON-Datei (`engine.json`) im Config-Ordner –
/// gleiche Bauart wie `selection.json`, `sources.json` und `settings.json`,
/// kein Fremdpaket. Fehlt die Datei, gelten die Vorgaben unten.
class EngineSettings {
  const EngineSettings({
    this.host = defaultHost,
    this.folder = defaultFolder,
    this.repoPath = '',
    this.agentPath = '',
  });

  /// SSH-Ziel (Alias aus `~/.ssh/config`), auf dem das Backup-Laufwerk hängt.
  static const String defaultHost = 'aihq01-server-host';

  /// Unterordner auf dem Ziel, den die Sicherung anlegt (z. B. „Backup 01").
  static const String defaultFolder = 'Backup 01';

  /// Rechner aus `~/.ssh/config`, erreichbar per Key (kein Passwort).
  final String host;

  /// Name des Repo-Ordners auf dem Ziel; wird beim Sichern angelegt.
  final String folder;

  /// Ablage des lokalen Repos (Staging). Leer = Vorgabe des Speichers.
  final String repoPath;

  /// Pfad zu `agent/main.py`. Leer = Vorgabe des Speichers.
  final String agentPath;

  EngineSettings copyWith({
    String? host,
    String? folder,
    String? repoPath,
    String? agentPath,
  }) {
    return EngineSettings(
      host: host ?? this.host,
      folder: folder ?? this.folder,
      repoPath: repoPath ?? this.repoPath,
      agentPath: agentPath ?? this.agentPath,
    );
  }

  /// Ziel, wie der Motor es erwartet: `host:/E:/Backup 01`.
  ///
  /// Die **Platte kommt aus dem gewählten Ziel** (`mount`, z. B. `E:\` oder
  /// `C:`) – nicht aus einer festen Annahme: die App muss auf jedem Rechner
  /// mit jedem Laufwerksbuchstaben laufen.
  String remoteTargetFor(String mount) =>
      '$host:/${driveLetterOf(mount)}:/$folder';

  /// `E:\` → `E`. Unbekannt/leer → leerer String (der Aufrufer meldet es).
  static String driveLetterOf(String mount) {
    final match = RegExp(r'^([A-Za-z]):').firstMatch(mount.trim());
    return match == null ? '' : match.group(1)!.toUpperCase();
  }

  factory EngineSettings.fromJson(Map<String, dynamic> json) {
    return EngineSettings(
      host: _text(json['host']) ?? defaultHost,
      folder: _text(json['folder']) ?? defaultFolder,
      repoPath: _text(json['repo_path']) ?? '',
      agentPath: _text(json['agent_path']) ?? '',
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'host': host,
        'folder': folder,
        'repo_path': repoPath,
        'agent_path': agentPath,
        'saved_at': DateTime.now().toUtc().toIso8601String(),
      };

  static String? _text(Object? value) {
    if (value is String && value.trim().isNotEmpty) {
      return value.trim();
    }
    return null;
  }
}

/// Lesen und Schreiben der Motor-Einstellungen.
abstract interface class EngineSettingsSink {
  Future<EngineSettings> load();

  Future<void> save(EngineSettings settings);
}

/// Datei-basierter Speicher (`engine.json`).
class EngineSettingsStore implements EngineSettingsSink {
  EngineSettingsStore({File? file}) : file = file ?? configFile(fileName);

  static const String fileName = 'engine.json';

  final File file;

  /// Lokales Repo (Staging) – im Config-Ordner, damit App und Motor denselben
  /// Pfad finden. Der Motor legt es beim ersten Sichern an.
  String get defaultRepoPath =>
      '${file.parent.path}${Platform.pathSeparator}repo';

  /// Vorgabe für `agent/main.py`: die Umgebungsvariable
  /// `EASY_BACKUP_AGENT` gewinnt, sonst der Entwicklungsort.
  String get defaultAgentPath {
    final fromEnv = Platform.environment['EASY_BACKUP_AGENT'];
    if (fromEnv != null && fromEnv.isNotEmpty) {
      return fromEnv;
    }
    return '/home/tohan/project_easy_backup/agent/main.py';
  }

  EngineSettings _withDefaults(EngineSettings settings) {
    return settings.copyWith(
      repoPath: settings.repoPath.isEmpty ? defaultRepoPath : settings.repoPath,
      agentPath: settings.agentPath.isEmpty ? defaultAgentPath : settings.agentPath,
    );
  }

  @override
  Future<EngineSettings> load() async {
    if (!await file.exists()) {
      return _withDefaults(const EngineSettings());
    }
    final raw = await file.readAsString();
    if (raw.trim().isEmpty) {
      return _withDefaults(const EngineSettings());
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      // Kaputte Datei = Vorgaben. Nicht reparieren, nicht raten.
      return _withDefaults(const EngineSettings());
    }
    if (decoded is! Map<String, dynamic>) {
      return _withDefaults(const EngineSettings());
    }
    return _withDefaults(EngineSettings.fromJson(decoded));
  }

  @override
  Future<void> save(EngineSettings settings) async {
    final payload = jsonEncode(settings.toJson());
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(payload, flush: true);
    await temp.rename(file.path);
  }
}
