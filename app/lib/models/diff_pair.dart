/// Paarung der Vergleichszeilen für die Ansicht **nebeneinander**
/// (Ticket #6, „grafische Diff-Ansicht").
///
/// Der API-Vertrag (`docs/api.md` → „Datei-Vergleich") liefert eine flache
/// Liste von Zeilen mit `op`, `old_line` und `new_line`. Für zwei Spalten
/// müssen die Zeilen eines Änderungs-Blocks (alle `-` und `+` zwischen zwei
/// Kontext-Zeilen) einander zugeordnet werden – das passiert hier, **ohne**
/// den Vertrag zu ändern und ohne Widget (dadurch prüfbar).
library;

import 'diff_file.dart';

/// Eine Zeile der Ansicht nebeneinander: links alt, rechts neu.
///
/// Mindestens eine Seite ist gesetzt; bei reinen Kontext-Zeilen sind beide
/// Seiten dasselbe [DiffLine]-Objekt.
class DiffPairRow {
  const DiffPairRow({this.oldLine, this.newLine})
    : assert(oldLine != null || newLine != null);

  /// Zeile im alten Stand; `null`, wenn rechts etwas Neues beginnt.
  final DiffLine? oldLine;

  /// Zeile im neuen Stand; `null`, wenn links etwas entfernt wurde.
  final DiffLine? newLine;

  /// Unveränderte Zeile – links und rechts gleich.
  bool get isContext => oldLine?.op == DiffLineOp.context;

  /// Inhalt links (leer, wenn es links keine Zeile gibt).
  String get oldText => oldLine?.text ?? '';

  /// Inhalt rechts (leer, wenn es rechts keine Zeile gibt).
  String get newText => newLine?.text ?? '';

  @override
  String toString() => 'DiffPairRow(${oldLine?.oldLine}, ${newLine?.newLine})';
}

/// Paart die Zeilen eines Datei-Vergleichs für die Ansicht nebeneinander.
///
/// Regel: Kontext-Zeilen stehen allein. Alles zwischen zwei Kontext-Zeilen
/// (`-` und `+`) ist **ein** Änderungs-Block; darin werden die entfernten und
/// die hinzugefügten Zeilen in ihrer Reihenfolge **paarweise** gegenübergestellt
/// (1. `-` mit 1. `+`, 2. `-` mit 2. `+`, …). Was übrig bleibt, bekommt eine
/// Zeile mit nur einer Seite.
///
/// Die Reihenfolge innerhalb des Blocks ist egal – `+` vor `-` wird genauso
/// gepaart. Die Zahl der Ergebnis-Zeilen ist damit
/// `Kontext-Zeilen + max(entfernt, hinzugefügt)` je Block.
List<DiffPairRow> pairDiffLines(List<DiffLine> lines) {
  final rows = <DiffPairRow>[];
  var index = 0;
  while (index < lines.length) {
    final line = lines[index];
    if (line.op == DiffLineOp.context) {
      rows.add(DiffPairRow(oldLine: line, newLine: line));
      index++;
      continue;
    }

    // Änderungs-Block: alles bis zur nächsten Kontext-Zeile.
    final removed = <DiffLine>[];
    final added = <DiffLine>[];
    while (index < lines.length && lines[index].op != DiffLineOp.context) {
      final each = lines[index];
      if (each.op == DiffLineOp.removed) {
        removed.add(each);
      } else {
        added.add(each);
      }
      index++;
    }

    final pairs = removed.length > added.length ? removed.length : added.length;
    for (var position = 0; position < pairs; position++) {
      rows.add(
        DiffPairRow(
          oldLine: position < removed.length ? removed[position] : null,
          newLine: position < added.length ? added[position] : null,
        ),
      );
    }
  }
  return rows;
}
