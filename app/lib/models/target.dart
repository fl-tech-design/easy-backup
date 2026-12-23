/// Datenmodell `Target` nach `docs/api.md` („Target (Ziel-Datenträger)").
///
/// Umgesetzte Vertragsregeln:
/// * **Unbekannte Felder werden ignoriert** (vorwärtskompatibel).
/// * **Fehlende Felder werden nicht geraten**: Zahlen bleiben `null`, die
///   Oberfläche zeigt dann „unbekannt" – niemals 0.
/// * Ein unbekannter `status`-Wert oder ein Feld mit falschem Typ ist ein
///   Datenfehler und wird als [FormatException] gemeldet (die Oberfläche
///   zeigt dann ihren Fehlerzustand, statt etwas Falsches anzuzeigen).
library;

/// Zustand eines Ziel-Datenträgers – die sechs Werte aus `docs/api.md`.
enum TargetStatus {
  ok('ok'),
  full('full'),
  readonly('readonly'),
  missing('missing'),
  uninitialized('uninitialized'),
  error('error');

  const TargetStatus(this.wire);

  /// Wert, wie er im JSON steht.
  final String wire;

  /// Anzeigetext in der Oberfläche; die Farben legt die UI fest.
  String get label => switch (this) {
        TargetStatus.ok => 'bereit',
        TargetStatus.full => 'Platte voll',
        TargetStatus.readonly => 'nur lesbar',
        TargetStatus.missing => 'nicht angeschlossen',
        TargetStatus.uninitialized => 'kein Repository',
        TargetStatus.error => 'Fehler beim Prüfen',
      };

  /// Wandelt den JSON-Wert um. Unbekannt → [FormatException].
  static TargetStatus parse(Object? value) {
    for (final status in TargetStatus.values) {
      if (status.wire == value) {
        return status;
      }
    }
    throw FormatException('Unbekannter Target-Status: $value');
  }
}

/// Ein Ziel-Datenträger (Backup-Ziel).
class Target {
  const Target({
    required this.id,
    required this.status,
    this.label,
    this.host,
    this.mount,
    this.filesystem,
    this.sizeBytes,
    this.freeBytes,
    this.encrypted,
    this.repoPresent,
    this.checkedAt,
    this.errorCode,
    this.errorMessage,
  });

  /// Stabile Kennung, z. B. `budisc` (nicht der Anzeigename).
  final String id;

  /// Anzeigename; fehlt er, zeigt die UI die [id].
  final String? label;

  /// Rechner, auf dem die Platte hängt.
  final String? host;

  /// Pfad/Laufwerksbuchstabe des Volumes, z. B. `E:\`.
  final String? mount;

  /// `NTFS`, `FAT32`, `ext4` … wie gemeldet.
  final String? filesystem;

  /// Volumen-Größe in Bytes; `null` = unbekannt.
  final int? sizeBytes;

  /// Freier Platz in Bytes; `null` = unbekannt.
  final int? freeBytes;

  /// `true` = Repo meldet Verschlüsselung, `null` = unbekannt (kein Repo).
  final bool? encrypted;

  /// Liegt dort ein Backup-Repository?
  final bool? repoPresent;

  final TargetStatus status;

  /// Wann zuletzt geprüft; `null` = unbekannt.
  final DateTime? checkedAt;

  /// Nur bei `status == error` gefüllt (`error.code`).
  final String? errorCode;

  /// Nur bei `status == error` gefüllt (`error.message`).
  final String? errorMessage;

  /// Anzeigename mit Rückfall auf die Kennung.
  String get displayLabel => label ?? id;

  factory Target.fromJson(Map<String, dynamic> json) {
    final id = _asString(json['id'], 'id');
    if (id == null || id.isEmpty) {
      throw const FormatException('Target ohne "id"');
    }
    if (!json.containsKey('status')) {
      throw FormatException('Target "$id" ohne "status"');
    }

    final sizeBytes = _asInt(json['size_bytes'], 'size_bytes', id);
    final freeBytes = _asInt(json['free_bytes'], 'free_bytes', id);
    if (sizeBytes != null && sizeBytes < 0) {
      throw FormatException('Target "$id": "size_bytes" ist negativ');
    }
    if (freeBytes != null && freeBytes < 0) {
      throw FormatException('Target "$id": "free_bytes" ist negativ');
    }

    String? errorCode;
    String? errorMessage;
    final errorJson = json['error'];
    if (errorJson != null) {
      if (errorJson is! Map) {
        throw FormatException('Target "$id": "error" ist kein Objekt');
      }
      errorCode = _asString(errorJson['code'], 'error.code');
      errorMessage = _asString(errorJson['message'], 'error.message');
    }

    return Target(
      id: id,
      label: _asString(json['label'], 'label'),
      host: _asString(json['host'], 'host'),
      mount: _asString(json['mount'], 'mount'),
      filesystem: _asString(json['filesystem'], 'filesystem'),
      sizeBytes: sizeBytes,
      freeBytes: freeBytes,
      encrypted: _asBool(json['encrypted'], 'encrypted', id),
      repoPresent: _asBool(json['repo_present'], 'repo_present', id),
      status: TargetStatus.parse(json['status']),
      checkedAt: _asTime(json['checked_at'], id),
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

  static int? _asInt(Object? value, String field, String id) {
    if (value == null) {
      return null;
    }
    if (value is int) {
      return value;
    }
    throw FormatException('Target "$id": Feld "$field" muss eine ganze Zahl '
        'in Bytes sein (war: ${value.runtimeType})');
  }

  static bool? _asBool(Object? value, String field, String id) {
    if (value == null) {
      return null;
    }
    if (value is bool) {
      return value;
    }
    throw FormatException('Target "$id": Feld "$field" muss true/false/null '
        'sein (war: ${value.runtimeType})');
  }

  static DateTime? _asTime(Object? value, String id) {
    if (value == null) {
      return null;
    }
    if (value is! String) {
      throw FormatException('Target "$id": "checked_at" muss ein String sein '
          '(war: ${value.runtimeType})');
    }
    final parsed = DateTime.tryParse(value);
    if (parsed == null) {
      throw FormatException('Target "$id": "checked_at" ist kein ISO-8601-'
          'Zeitstempel: $value');
    }
    return parsed;
  }
}
