/// Datenmodell `Source` nach `docs/api.md` („Source (Quelle)").
///
/// Umgesetzte Vertragsregeln – wie bei `Target`:
/// * **Unbekannte Felder werden ignoriert** (vorwärtskompatibel).
/// * **Fehlende Felder werden nicht geraten**: `target_id` `null` heißt
///   „noch nicht zugeordnet" und wird in der Oberfläche als Warnung gezeigt.
/// * Ein unbekannter `kind`-Wert oder ein Feld mit falschem Typ ist ein
///   Datenfehler und wird als [FormatException] gemeldet.
library;

/// Wo die Daten der Quelle liegen (`docs/api.md`, Feld `kind`).
enum SourceKind {
  local('local'),
  remote('remote');

  const SourceKind(this.wire);

  /// Wert, wie er im JSON steht.
  final String wire;

  /// Anzeigetext in der Oberfläche.
  String get label => switch (this) {
        SourceKind.local => 'auf diesem Rechner',
        SourceKind.remote => 'anderer Rechner',
      };

  /// Wandelt den JSON-Wert um. Unbekannt → [FormatException].
  static SourceKind parse(Object? value) {
    for (final kind in SourceKind.values) {
      if (kind.wire == value) {
        return kind;
      }
    }
    throw FormatException('Unbekannte Source-Art: $value');
  }
}

/// Eine Backup-Quelle (Ordner, der gesichert werden soll).
class Source {
  const Source({
    required this.id,
    required this.kind,
    required this.path,
    this.label,
    this.host,
    this.targetId,
    this.enabled = true,
    this.lastSnapshotId,
    this.lastRunAt,
  });

  /// Stabile Kennung, z. B. `k-backup` (nicht der Pfad).
  final String id;

  /// Anzeigename; fehlt er, zeigt die UI den [path].
  final String? label;

  /// `local` = liegt auf dem Ziel-Rechner, `remote` = anderer Rechner.
  final SourceKind kind;

  /// Rechner, auf dem der Ordner liegt (`origin.host`); `null` = unbekannt.
  final String? host;

  /// Ort der Daten (`origin.path`).
  final String path;

  /// Genau ein Ziel-Datenträger; `null` = noch nicht zugeordnet.
  final String? targetId;

  /// Aus = wird nicht gesichert, bleibt aber in der Liste.
  final bool enabled;

  /// Kennung des letzten erfolgreichen Snapshots; `null` = keiner.
  final String? lastSnapshotId;

  /// Zeitpunkt des letzten Laufs; `null` = noch nie gelaufen.
  final DateTime? lastRunAt;

  /// Anzeigename mit Rückfall auf den Pfad.
  String get displayLabel => label ?? path;

  /// Ist die Quelle einem Ziel zugeordnet?
  bool get hasTarget => targetId != null;

  /// Kopie mit anderer Ziel-Zuordnung (`null` = Zuordnung entfernen).
  Source withTargetId(String? targetId) => Source(
        id: id,
        kind: kind,
        path: path,
        label: label,
        host: host,
        targetId: targetId,
        enabled: enabled,
        lastSnapshotId: lastSnapshotId,
        lastRunAt: lastRunAt,
      );

  factory Source.fromJson(Map<String, dynamic> json) {
    final id = _asString(json['id'], 'id');
    if (id == null || id.isEmpty) {
      throw const FormatException('Quelle ohne "id"');
    }
    if (!json.containsKey('kind')) {
      throw FormatException('Quelle "$id" ohne "kind"');
    }
    final origin = json['origin'];
    if (origin is! Map) {
      throw FormatException('Quelle "$id" ohne "origin"-Objekt');
    }
    final path = _asString(origin['path'], 'origin.path');
    if (path == null || path.isEmpty) {
      throw FormatException('Quelle "$id" ohne "origin.path"');
    }

    return Source(
      id: id,
      label: _asString(json['label'], 'label'),
      kind: SourceKind.parse(json['kind']),
      host: _asString(origin['host'], 'origin.host'),
      path: path,
      targetId: _asString(json['target_id'], 'target_id'),
      enabled: _asBool(json['enabled'], 'enabled', id) ?? true,
      lastSnapshotId: _asString(json['last_snapshot_id'], 'last_snapshot_id'),
      lastRunAt: _asTime(json['last_run_at'], id),
    );
  }

  /// Zurück in die Form von `docs/api.md` – für die eigene Ablage
  /// (`sources.json`) und für Tests.
  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'label': label,
        'kind': kind.wire,
        'origin': <String, dynamic>{
          'host': host,
          'path': path,
        },
        'target_id': targetId,
        'enabled': enabled,
        'last_snapshot_id': lastSnapshotId,
        'last_run_at': lastRunAt?.toUtc().toIso8601String(),
      };

  /// Schlägt aus dem Pfad eine stabile Kennung vor (`K:\BACKUP` → `k-backup`)
  /// und hängt bei Bedarf `-2`, `-3` … an, damit sie eindeutig bleibt.
  static String suggestId(String path, Iterable<String> taken) {
    final slug = _slug(path);
    final base = slug.isEmpty ? 'quelle' : slug;
    if (!taken.contains(base)) {
      return base;
    }
    for (var suffix = 2;; suffix++) {
      final candidate = '$base-$suffix';
      if (!taken.contains(candidate)) {
        return candidate;
      }
    }
  }

  /// Kleinschreibung, alles außer `a-z0-9` wird zu `-`, keine Doppel-/Rand-.
  static String _slug(String path) {
    final buffer = StringBuffer();
    for (final rune in path.toLowerCase().runes) {
      final char = String.fromCharCode(rune);
      if (RegExp(r'^[a-z0-9]$').hasMatch(char)) {
        buffer.write(char);
      } else if (buffer.isNotEmpty && !buffer.toString().endsWith('-')) {
        buffer.write('-');
      }
    }
    return buffer.toString().replaceFirst(RegExp(r'-+$'), '');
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

  static bool? _asBool(Object? value, String field, String id) {
    if (value == null) {
      return null;
    }
    if (value is bool) {
      return value;
    }
    throw FormatException('Quelle "$id": Feld "$field" muss true/false/null '
        'sein (war: ${value.runtimeType})');
  }

  static DateTime? _asTime(Object? value, String id) {
    if (value == null) {
      return null;
    }
    if (value is! String) {
      throw FormatException('Quelle "$id": "last_run_at" muss ein String sein '
          '(war: ${value.runtimeType})');
    }
    final parsed = DateTime.tryParse(value);
    if (parsed == null) {
      throw FormatException('Quelle "$id": "last_run_at" ist kein '
          'ISO-8601-Zeitstempel: $value');
    }
    return parsed;
  }
}
