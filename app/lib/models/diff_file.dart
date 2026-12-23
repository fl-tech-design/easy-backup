/// Datenmodell für den Vergleich **einer** Datei (Ticket #4, `docs/api.md` →
/// „Datei-Vergleich (nur auf Klick)").
///
/// Der Vergleich entsteht erst beim Anklicken einer Zeile – nie vorab für die
/// ganze Liste. `lines` sind Ausschnitte (Hunks) mit Kontext, kein vollständiges
/// Abbild der Datei.
library;

/// Wie die Datei verglichen wird.
enum DiffFileMode {
  text('text'),
  binary('binary');

  const DiffFileMode(this.wire);

  /// Wert, wie er im JSON steht.
  final String wire;

  /// Wandelt den JSON-Wert um. Unbekannt → [FormatException].
  static DiffFileMode parse(Object? value) {
    for (final mode in DiffFileMode.values) {
      if (mode.wire == value) {
        return mode;
      }
    }
    throw FormatException('Unbekannte Vergleichsart: $value');
  }
}

/// Art einer Zeile im Vergleich.
enum DiffLineOp {
  /// Unveränderte Zeile (Kontext vor/nach einer Änderung).
  context(' '),

  /// Nur im alten Stand.
  removed('-'),

  /// Nur im neuen Stand.
  added('+');

  const DiffLineOp(this.wire);

  /// Wert, wie er im JSON steht.
  final String wire;

  /// Wandelt den JSON-Wert um. Unbekannt → [FormatException].
  static DiffLineOp parse(Object? value) {
    for (final op in DiffLineOp.values) {
      if (op.wire == value) {
        return op;
      }
    }
    throw FormatException('Unbekannte Zeilenart: $value');
  }
}

/// Eine Zeile im Vergleich – mit Zeilennummer im alten und neuen Stand.
class DiffLine {
  const DiffLine({
    required this.op,
    required this.text,
    this.oldLine,
    this.newLine,
  });

  final DiffLineOp op;
  final String text;

  /// Zeilennummer im alten Stand; `null`, wo die Zeile nicht vorkommt
  /// (bei [DiffLineOp.added]).
  final int? oldLine;

  /// Zeilennummer im neuen Stand; `null`, wo die Zeile nicht vorkommt
  /// (bei [DiffLineOp.removed]).
  final int? newLine;

  factory DiffLine.fromJson(Map<String, dynamic> json) {
    if (!json.containsKey('op')) {
      throw const FormatException('Vergleichs-Zeile ohne "op"');
    }
    final text = json['text'];
    if (text is! String) {
      throw FormatException('Vergleichs-Zeile: "text" muss ein String sein '
          '(war: ${text.runtimeType})');
    }
    return DiffLine(
      op: DiffLineOp.parse(json['op']),
      text: text,
      oldLine: _asLineNumber(json['old_line'], 'old_line'),
      newLine: _asLineNumber(json['new_line'], 'new_line'),
    );
  }

  static int? _asLineNumber(Object? value, String field) {
    if (value == null) {
      return null;
    }
    if (value is int && value >= 1) {
      return value;
    }
    throw FormatException('Vergleichs-Zeile: "$field" muss eine Zeilennummer '
        '≥ 1 sein (war: $value)');
  }
}

/// Der Vergleich einer einzelnen Datei (alt → neu).
class DiffFile {
  const DiffFile({
    required this.path,
    required this.mode,
    this.oldSizeBytes,
    this.newSizeBytes,
    this.oldModifiedAt,
    this.newModifiedAt,
    this.context,
    this.lines = const <DiffLine>[],
    this.truncated = false,
  });

  final String path;
  final DiffFileMode mode;

  /// Stand **vor** der Änderung; `null` bei einer neuen Datei.
  final int? oldSizeBytes;
  final DateTime? oldModifiedAt;

  /// Stand **nach** der Änderung; `null` bei einer gelöschten Datei.
  final int? newSizeBytes;
  final DateTime? newModifiedAt;

  /// Zeilen Kontext vor und nach jeder Änderung (Vorgabe 5).
  final int? context;

  /// Zeilen des Vergleichs; bei [DiffFileMode.binary] leer.
  final List<DiffLine> lines;

  /// `true` = auf 200 Zeilen gekürzt.
  final bool truncated;

  /// Grenze für den Textvergleich (Ticket #6): Dateien **über** 1 MiB werden
  /// nicht zeilenweise gegenübergestellt – die Oberfläche zeigt dann nur die
  /// Metadaten (Größe, Datum) mit dem Hinweis „Kein Diff, nur Metadaten".
  ///
  /// Geprüft wird rein in der Oberfläche, aus den beiden Größen der Antwort.
  /// Der API-Vertrag (`docs/api.md`) bleibt unverändert.
  static const int maxTextDiffBytes = 1024 * 1024;

  /// Gibt es überhaupt einen Textvergleich?
  bool get hasTextComparison => mode == DiffFileMode.text && lines.isNotEmpty;

  /// `true`, wenn ein Stand größer als [maxTextDiffBytes] ist.
  ///
  /// Unbekannte Größen (`null`) zählen nicht als zu groß – es wird nichts
  /// geraten.
  bool get exceedsTextLimit {
    final old = oldSizeBytes;
    final neu = newSizeBytes;
    return (old != null && old > maxTextDiffBytes) ||
        (neu != null && neu > maxTextDiffBytes);
  }

  factory DiffFile.fromJson(Map<String, dynamic> json) {
    final path = _asString(json['path'], 'path');
    if (path == null || path.isEmpty) {
      throw const FormatException('Datei-Vergleich ohne "path"');
    }
    if (!json.containsKey('mode')) {
      throw FormatException('Datei-Vergleich "$path" ohne "mode"');
    }

    final old = json['old'];
    final newState = json['new'];
    if (old != null && old is! Map) {
      throw FormatException('Datei-Vergleich "$path": "old" ist kein Objekt');
    }
    if (newState != null && newState is! Map) {
      throw FormatException('Datei-Vergleich "$path": "new" ist kein Objekt');
    }

    final rawLines = json['lines'];
    final lines = <DiffLine>[];
    if (rawLines != null) {
      if (rawLines is! List) {
        throw FormatException('Datei-Vergleich "$path": "lines" ist keine Liste');
      }
      for (var index = 0; index < rawLines.length; index++) {
        final line = rawLines[index];
        if (line is! Map<String, dynamic>) {
          throw FormatException(
            'Datei-Vergleich "$path": Zeile $index ist kein JSON-Objekt',
          );
        }
        lines.add(DiffLine.fromJson(line));
      }
    }

    return DiffFile(
      path: path,
      mode: DiffFileMode.parse(json['mode']),
      oldSizeBytes:
          old is Map ? _asInt(old['size_bytes'], 'old.size_bytes', path) : null,
      newSizeBytes: newState is Map
          ? _asInt(newState['size_bytes'], 'new.size_bytes', path)
          : null,
      oldModifiedAt: old is Map
          ? _asTime(old['modified_at'], 'old.modified_at', path)
          : null,
      newModifiedAt: newState is Map
          ? _asTime(newState['modified_at'], 'new.modified_at', path)
          : null,
      context: _asInt(json['context'], 'context', path),
      lines: lines,
      truncated: _asBool(json['truncated'], 'truncated', path) ?? false,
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
    throw FormatException('Datei-Vergleich "$path": Feld "$field" muss eine '
        'ganze Zahl sein (war: ${value.runtimeType})');
  }

  static bool? _asBool(Object? value, String field, String path) {
    if (value == null) {
      return null;
    }
    if (value is bool) {
      return value;
    }
    throw FormatException('Datei-Vergleich "$path": Feld "$field" muss '
        'true/false sein (war: ${value.runtimeType})');
  }

  static DateTime? _asTime(Object? value, String field, String path) {
    if (value == null) {
      return null;
    }
    if (value is! String) {
      throw FormatException('Datei-Vergleich "$path": Feld "$field" muss ein '
          'String sein (war: ${value.runtimeType})');
    }
    final parsed = DateTime.tryParse(value);
    if (parsed == null) {
      throw FormatException('Datei-Vergleich "$path": Feld "$field" ist kein '
          'ISO-8601-Zeitstempel: $value');
    }
    return parsed;
  }
}
