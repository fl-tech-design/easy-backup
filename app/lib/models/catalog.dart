/// Datenmodell für den Katalog des Motors (Ticket #11).
///
/// Der Katalog ist die Antwort von `agent/main.py catalog --json`: je Quelle
/// der letzte `complete`-Snapshot mit Zahlen (`docs/api.md` →
/// `GET /sources/{id}/status`) und die Änderungsliste aus den Manifesten
/// (`GET /snapshots/{id}/diff`).
///
/// Regeln wie bei den übrigen Modellen:
/// * **Unbekannte Felder werden ignoriert** (vorwärtskompatibel).
/// * **Fehlende Felder werden nicht geraten**: `null` heißt „unbekannt" und
///   wird in der Oberfläche als „?" bzw. „unbekannt" gezeigt.
/// * Falsche Typen sind ein Datenfehler → [FormatException].
library;

import 'diff.dart';

/// Der letzte vollständige Snapshot einer Quelle.
class CatalogSnapshot {
  const CatalogSnapshot({
    required this.id,
    this.time,
    this.status,
    this.parent,
    this.filesTotal,
    this.bytesTotal,
    this.newFiles,
    this.changedFiles,
    this.deletedFiles,
    this.blocksNew,
    this.bytesNew,
    this.durationMs,
  });

  final String id;

  /// Zeitpunkt der Sicherung (ISO-8601 mit Zonenangabe).
  final DateTime? time;
  final String? status;

  /// Vorheriger Snapshot derselben Quelle; `null` = erster.
  final String? parent;

  final int? filesTotal;
  final int? bytesTotal;
  final int? newFiles;
  final int? changedFiles;
  final int? deletedFiles;
  final int? blocksNew;

  /// Im Lauf **neu geschriebene** Bytes (nicht die Quellgröße).
  final int? bytesNew;
  final int? durationMs;

  factory CatalogSnapshot.fromJson(Map<String, dynamic> json) {
    final id = _asString(json['id'], 'last_snapshot.id');
    if (id == null || id.isEmpty) {
      throw const FormatException('Katalog: Snapshot ohne "id"');
    }
    return CatalogSnapshot(
      id: id,
      time: _asTime(json['time'], 'last_snapshot.time'),
      status: _asString(json['status'], 'last_snapshot.status'),
      parent: _asString(json['parent'], 'last_snapshot.parent'),
      filesTotal: _asInt(json['files_total'], 'last_snapshot.files_total'),
      bytesTotal: _asInt(json['bytes_total'], 'last_snapshot.bytes_total'),
      newFiles: _asInt(json['new_files'], 'last_snapshot.new_files'),
      changedFiles: _asInt(json['changed_files'], 'last_snapshot.changed_files'),
      deletedFiles: _asInt(json['deleted_files'], 'last_snapshot.deleted_files'),
      blocksNew: _asInt(json['blocks_new'], 'last_snapshot.blocks_new'),
      bytesNew: _asInt(json['bytes_new'], 'last_snapshot.bytes_new'),
      durationMs: _asInt(json['duration_ms'], 'last_snapshot.duration_ms'),
    );
  }
}

/// Eine Quelle im Katalog – erkannt am **exakten** Pfad, wie er im Repo steht.
class CatalogSource {
  const CatalogSource({
    required this.source,
    this.tag,
    this.snapshotCount = 0,
    this.lastSnapshot,
    this.newFiles,
    this.changedFiles,
    this.deletedFiles,
    this.entries = const <DiffEntry>[],
    this.truncated = false,
    this.entriesUnknown = false,
  });

  /// Quellpfad, wie ihn der Motor gespeichert hat.
  final String source;
  final String? tag;
  final int snapshotCount;
  final CatalogSnapshot? lastSnapshot;

  /// Zahlen des letzten Laufs (`changes_since_last`); `null` = unbekannt.
  final int? newFiles;
  final int? changedFiles;
  final int? deletedFiles;

  /// Änderungen des letzten Laufs aus den Manifesten (ggf. gekürzt).
  final List<DiffEntry> entries;

  /// `true` = [entries] ist gekürzt; die Zahlen bleiben vollständig.
  final bool truncated;

  /// `true` = die Manifeste waren nicht lesbar – es wird nichts erfunden.
  final bool entriesUnknown;

  factory CatalogSource.fromJson(Map<String, dynamic> json) {
    final source = _asString(json['source'], 'source');
    if (source == null || source.isEmpty) {
      throw const FormatException('Katalog: Eintrag ohne "source"');
    }
    final lastJson = json['last_snapshot'];
    CatalogSnapshot? last;
    if (lastJson != null) {
      if (lastJson is! Map<String, dynamic>) {
        throw FormatException('Katalog "$source": "last_snapshot" ist kein Objekt');
      }
      last = CatalogSnapshot.fromJson(lastJson);
    }

    int? newFiles;
    int? changedFiles;
    int? deletedFiles;
    final changes = json['changes_since_last'];
    if (changes != null) {
      if (changes is! Map) {
        throw FormatException('Katalog "$source": "changes_since_last" ist kein Objekt');
      }
      newFiles = _asCount(changes['new'], 'changes_since_last.new', source);
      changedFiles = _asCount(changes['changed'], 'changes_since_last.changed', source);
      deletedFiles = _asCount(changes['deleted'], 'changes_since_last.deleted', source);
    }

    final rawEntries = json['entries'];
    final entries = <DiffEntry>[];
    if (rawEntries != null) {
      if (rawEntries is! List) {
        throw FormatException('Katalog "$source": "entries" ist keine Liste');
      }
      for (var index = 0; index < rawEntries.length; index++) {
        final entry = rawEntries[index];
        if (entry is! Map<String, dynamic>) {
          throw FormatException(
            'Katalog "$source": Eintrag $index ist kein JSON-Objekt',
          );
        }
        entries.add(DiffEntry.fromJson(entry));
      }
    }

    return CatalogSource(
      source: source,
      tag: _asString(json['tag'], 'tag'),
      snapshotCount: _asInt(json['snapshot_count'], 'snapshot_count') ?? 0,
      lastSnapshot: last,
      newFiles: newFiles,
      changedFiles: changedFiles,
      deletedFiles: deletedFiles,
      entries: entries,
      truncated: _asBool(json['truncated'], 'truncated') ?? false,
      entriesUnknown: _asBool(json['entries_unknown'], 'entries_unknown') ?? false,
    );
  }
}


/// Der ganze Katalog: alle Quellen, die im Repo vorkommen.
class Catalog {
  const Catalog({
    this.repo,
    this.formatVersion,
    this.sources = const <CatalogSource>[],
  });

  /// Pfad des gelesenen Repos; `null` = unbekannt.
  final String? repo;
  final int? formatVersion;
  final List<CatalogSource> sources;

  /// Katalog ohne Inhalt – z. B. wenn es noch kein Repo gibt.
  static const Catalog empty = Catalog();

  /// Eintrag zu einem Quellpfad – **exakter** Vergleich, kein Raten.
  CatalogSource? forPath(String path) {
    final wanted = _trimSeparators(path);
    for (final entry in sources) {
      if (_trimSeparators(entry.source) == wanted) {
        return entry;
      }
    }
    return null;
  }

  factory Catalog.fromJson(Map<String, dynamic> json) {
    final rawSources = json['sources'];
    final sources = <CatalogSource>[];
    if (rawSources != null) {
      if (rawSources is! List) {
        throw const FormatException('Katalog: "sources" ist keine Liste');
      }
      for (var index = 0; index < rawSources.length; index++) {
        final entry = rawSources[index];
        if (entry is! Map<String, dynamic>) {
          throw FormatException('Katalog: Quelle $index ist kein JSON-Objekt');
        }
        sources.add(CatalogSource.fromJson(entry));
      }
    }
    return Catalog(
      repo: _asString(json['repo'], 'repo'),
      formatVersion: _asInt(json['format_version'], 'format_version'),
      sources: sources,
    );
  }
}

/// Schließende Trenner entfernen – `/a/b/` und `/a/b` sind derselbe Ordner.
String _trimSeparators(String path) {
  var trimmed = path;
  while (trimmed.length > 1 &&
      (trimmed.endsWith('/') || trimmed.endsWith('\\'))) {
    trimmed = trimmed.substring(0, trimmed.length - 1);
  }
  return trimmed;
}

String? _asString(Object? value, String field) {
  if (value == null) {
    return null;
  }
  if (value is String) {
    return value;
  }
  throw FormatException('Katalog: Feld "$field" muss ein String sein '
      '(war: ${value.runtimeType})');
}

int? _asInt(Object? value, String field) {
  if (value == null) {
    return null;
  }
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  throw FormatException('Katalog: Feld "$field" muss eine ganze Zahl sein '
      '(war: ${value.runtimeType})');
}

int? _asCount(Object? value, String field, String source) {
  if (value == null) {
    return null;
  }
  if (value is int && value >= 0) {
    return value;
  }
  throw FormatException('Katalog "$source": Feld "$field" muss eine ganze '
      'Zahl ≥ 0 sein (war: $value)');
}

bool? _asBool(Object? value, String field) {
  if (value == null) {
    return null;
  }
  if (value is bool) {
    return value;
  }
  throw FormatException('Katalog: Feld "$field" muss true/false sein '
      '(war: ${value.runtimeType})');
}

DateTime? _asTime(Object? value, String field) {
  if (value == null) {
    return null;
  }
  if (value is! String) {
    throw FormatException('Katalog: Feld "$field" muss ein String sein '
        '(war: ${value.runtimeType})');
  }
  final parsed = DateTime.tryParse(value);
  if (parsed == null) {
    throw FormatException('Katalog: Feld "$field" ist kein '
        'ISO-8601-Zeitstempel: $value');
  }
  return parsed;
}
