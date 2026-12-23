/// Datenmodell für die Änderungsliste (Ticket #4, `docs/api.md` → „Diff
/// (Änderungen zwischen zwei Ständen)").
///
/// Umgesetzte Vertragsregeln – wie bei `Source` und `Job`:
/// * **Unbekannte Felder werden ignoriert** (vorwärtskompatibel).
/// * **Fehlende Felder werden nicht geraten**: `old_*` ist bei `new` `null`,
///   `new_*` bei `deleted` – die Oberfläche zeigt dann „—".
/// * Ein unbekannter `change`-Wert oder ein Feld mit falschem Typ ist ein
///   Datenfehler und wird als [FormatException] gemeldet.
library;

/// Art der Änderung einer Datei.
enum ChangeKind {
  added('new', 'Neu'),
  changed('changed', 'Geändert'),
  deleted('deleted', 'Gelöscht');

  const ChangeKind(this.wire, this.label);

  /// Wert, wie er im JSON steht.
  final String wire;

  /// Anzeigetext in der Oberfläche.
  final String label;

  /// Wandelt den JSON-Wert um. Unbekannt → [FormatException].
  static ChangeKind parse(Object? value) {
    for (final kind in ChangeKind.values) {
      if (kind.wire == value) {
        return kind;
      }
    }
    throw FormatException('Unbekannte Änderungsart: $value');
  }
}

/// Eine Datei in der Änderungsliste – mit **alt** und **neu** getrennt.
class DiffEntry {
  const DiffEntry({
    required this.change,
    required this.path,
    this.oldSizeBytes,
    this.newSizeBytes,
    this.oldModifiedAt,
    this.newModifiedAt,
    this.isText,
  });

  final ChangeKind change;

  /// Pfad relativ zur Quelle, immer mit `/` als Trenner.
  final String path;

  /// Stand **vor** der Änderung; `null` bei [ChangeKind.added].
  final int? oldSizeBytes;
  final DateTime? oldModifiedAt;

  /// Stand **nach** der Änderung; `null` bei [ChangeKind.deleted].
  final int? newSizeBytes;
  final DateTime? newModifiedAt;

  /// `true` = Textdatei (Vorschau möglich); `null` = unbekannt.
  final bool? isText;

  factory DiffEntry.fromJson(Map<String, dynamic> json) {
    final path = _asString(json['path'], 'path');
    if (path == null || path.isEmpty) {
      throw const FormatException('Diff-Eintrag ohne "path"');
    }
    if (!json.containsKey('change')) {
      throw FormatException('Diff-Eintrag "$path" ohne "change"');
    }
    return DiffEntry(
      change: ChangeKind.parse(json['change']),
      path: path,
      oldSizeBytes: _asInt(json['old_size_bytes'], 'old_size_bytes', path),
      newSizeBytes: _asInt(json['new_size_bytes'], 'new_size_bytes', path),
      oldModifiedAt: _asTime(json['old_modified_at'], 'old_modified_at', path),
      newModifiedAt: _asTime(json['new_modified_at'], 'new_modified_at', path),
      isText: _asBool(json['is_text'], 'is_text', path),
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

  static int? _asInt(Object? value, String field, String path) {
    if (value == null) {
      return null;
    }
    if (value is int) {
      return value;
    }
    throw FormatException('Diff-Eintrag "$path": Feld "$field" muss eine ganze '
        'Zahl sein (war: ${value.runtimeType})');
  }

  static bool? _asBool(Object? value, String field, String path) {
    if (value == null) {
      return null;
    }
    if (value is bool) {
      return value;
    }
    throw FormatException('Diff-Eintrag "$path": Feld "$field" muss '
        'true/false/null sein (war: ${value.runtimeType})');
  }

  static DateTime? _asTime(Object? value, String field, String path) {
    if (value == null) {
      return null;
    }
    if (value is! String) {
      throw FormatException('Diff-Eintrag "$path": Feld "$field" muss ein '
          'String sein (war: ${value.runtimeType})');
    }
    final parsed = DateTime.tryParse(value);
    if (parsed == null) {
      throw FormatException('Diff-Eintrag "$path": Feld "$field" ist kein '
          'ISO-8601-Zeitstempel: $value');
    }
    return parsed;
  }
}

/// Die Änderungen einer Quelle zwischen zwei Ständen.
class Diff {
  const Diff({
    required this.sourceId,
    this.fromSnapshotId,
    this.toSnapshotId,
    this.newCount,
    this.changedCount,
    this.deletedCount,
    this.entries = const <DiffEntry>[],
    this.truncated = false,
  });

  final String sourceId;

  /// Stand, gegen den verglichen wird; `null` = erster Snapshot der Quelle.
  final String? fromSnapshotId;

  /// Stand, auf den verglichen wird.
  final String? toSnapshotId;

  /// Zahlen aus `counts` – sie bleiben vollständig, auch wenn [entries]
  /// gekürzt ist. `null` = unbekannt (nie 0 raten).
  final int? newCount;
  final int? changedCount;
  final int? deletedCount;

  /// Die Datei-Einträge (`entries`), ggf. gekürzt ([truncated]).
  final List<DiffEntry> entries;

  /// `true` = [entries] ist gekürzt, `counts` bleibt vollständig.
  final bool truncated;

  /// Zahl der Gruppe; `null` = unbekannt.
  int? countOf(ChangeKind kind) => switch (kind) {
        ChangeKind.added => newCount,
        ChangeKind.changed => changedCount,
        ChangeKind.deleted => deletedCount,
      };

  /// Einträge einer Gruppe in der Reihenfolge der Antwort.
  List<DiffEntry> entriesOf(ChangeKind kind) => <DiffEntry>[
        for (final entry in entries)
          if (entry.change == kind) entry,
      ];

  /// Summe der bekannten Gruppen-Zahlen; `null`, wenn eine Zahl fehlt.
  int? get totalCount {
    if (newCount == null || changedCount == null || deletedCount == null) {
      return null;
    }
    return newCount! + changedCount! + deletedCount!;
  }

  factory Diff.fromJson(Map<String, dynamic> json) {
    final sourceId = _asString(json['source_id'], 'source_id');
    if (sourceId == null || sourceId.isEmpty) {
      throw const FormatException('Diff ohne "source_id"');
    }

    int? newCount;
    int? changedCount;
    int? deletedCount;
    final counts = json['counts'];
    if (counts != null) {
      if (counts is! Map) {
        throw FormatException('Diff "$sourceId": "counts" ist kein Objekt');
      }
      newCount = _asCount(counts['new'], 'counts.new', sourceId);
      changedCount = _asCount(counts['changed'], 'counts.changed', sourceId);
      deletedCount = _asCount(counts['deleted'], 'counts.deleted', sourceId);
    }

    final rawEntries = json['entries'];
    final entries = <DiffEntry>[];
    if (rawEntries != null) {
      if (rawEntries is! List) {
        throw FormatException('Diff "$sourceId": "entries" ist keine Liste');
      }
      for (var index = 0; index < rawEntries.length; index++) {
        final entry = rawEntries[index];
        if (entry is! Map<String, dynamic>) {
          throw FormatException(
            'Diff "$sourceId": Eintrag $index ist kein JSON-Objekt',
          );
        }
        entries.add(DiffEntry.fromJson(entry));
      }
    }

    return Diff(
      sourceId: sourceId,
      fromSnapshotId: _asString(json['from_snapshot_id'], 'from_snapshot_id'),
      toSnapshotId: _asString(json['to_snapshot_id'], 'to_snapshot_id'),
      newCount: newCount,
      changedCount: changedCount,
      deletedCount: deletedCount,
      entries: entries,
      truncated: _asBool(json['truncated'], 'truncated', sourceId) ?? false,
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

  static int? _asCount(Object? value, String field, String sourceId) {
    if (value == null) {
      return null;
    }
    if (value is int && value >= 0) {
      return value;
    }
    throw FormatException('Diff "$sourceId": Feld "$field" muss eine ganze '
        'Zahl ≥ 0 sein (war: $value)');
  }

  static bool? _asBool(Object? value, String field, String sourceId) {
    if (value == null) {
      return null;
    }
    if (value is bool) {
      return value;
    }
    throw FormatException('Diff "$sourceId": Feld "$field" muss true/false '
        'sein (war: ${value.runtimeType})');
  }
}
