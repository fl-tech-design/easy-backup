# Format v1 – eigenes Chunk-Repository

> **Status:** Entwurf, wartet auf Freigabe durch den Nutzer.
> **Gilt für:** Motor (Python 3.12, nur Standardbibliothek), CLI, GUI-Katalog.
> **Sprache:** absichtlich sprachneutral beschrieben – das Format überlebt einen
> Wechsel der Programmiersprache ohne Neu-Sicherung der Daten.
> Stand: 2026-12-23 · Ticket #2 (D5)

## 1. Zweck und Geltungsbereich

Diese Datei legt fest, **wie die Daten auf dem Zielvolume `E:` liegen**. Sie ist
die einzige Wahrheit für alle Programme, die das Repository lesen oder schreiben
(Motor, CLI, GUI, Prüfwerkzeug). Der Code wird gegen diese Datei gebaut, nicht
umgekehrt.

**Kompatibilitätsregeln**

1. `format_version` steht in jeder Datei, die das Format berührt.
2. **Leser müssen unbekannte Felder ignorieren** (nicht abbrechen).
3. Rein additive Felder ändern `format_version` **nicht** (Minor-Erweiterung).
4. Alles, was die *Bedeutung* bestehender Felder ändert (andere Blockbildung,
   anderer Hash, andere Kompression), **erhöht** `format_version`.
5. Ein Repo mit unbekannter `format_version` wird **nicht beschrieben**, nur
   gemeldet: „Repo-Version N wird von diesem Motor nicht unterstützt."

## 2. Grundbegriffe

| Begriff | Bedeutung |
|---|---|
| **Block** (Chunk) | Ein Stück Dateiinhalt, in v1 fest **1 MiB** (letzter Block kürzer). |
| **Block-ID** | `SHA-256` über die **Originalbytes** des Blocks, hexadezimal (64 Zeichen). |
| **Pack** | Eine Datei, die viele Blöcke hintereinander enthält (max. 1 GiB). |
| **Index** | Zuordnung Block-ID → (Pack, Offset, Länge, Flags). Abfragbar, wiederherstellbar. |
| **Datei-Manifest** | Liste aller Dateien einer Sicherung mit ihren Block-IDs in Reihenfolge. |
| **Snapshot** | Zeitpunkt + Verweis auf ein Manifest + Statistik. Das ist der „Commit". |
| **Repo** | Das Wurzelverzeichnis auf `E:` mit allen oben genannten Teilen. |

**Das Prinzip in einem Satz:** Eine Datei wird in Blöcke zerlegt, jeder Block wird
gehasht, ein bereits bekannter Block wird **nicht erneut gespeichert** – nur
referenziert. Deshalb kostet eine 3-GB-Videodatei mit 10 MB Änderung nur 10 MB
zusätzlichen Platz, nicht 3 GB.

## 3. Verzeichnisstruktur

Alle Pfade sind **relativ zum Repo-Wurzelverzeichnis**. Dadurch ist das Format
unabhängig davon, ob das Repo als `E:\backup-repo` (Windows) oder über einen
Mount/Pfad von Linux aus angesprochen wird – das Format ist **transportneutral**;
**D6 (Transport)** ist inzwischen **entschieden** (SSH/SFTP,
`docs/entscheidungen.md`) und ändert am Format nichts.

```
<repo>/
  repo.json                  Format-Metadaten, einmal beim Init geschrieben
  repo.lock                  Sperrdatei: nur ein schreibender Prozess gleichzeitig
  packs/
    0001.pack                Blöcke, 4-stellige laufende Nummer
    0002.pack
  index/
    index.db                 SQLite: Block-ID -> Ort im Pack (Cache, rekonstruierbar)
  snapshots/
    2026-12-23T180000.json   ein JSON je Sicherung
  manifests/
    <manifest_id>.json       Dateilisten (getrennt, weil sie groß werden)
  cache/
    K_BACKUP.json            letzter Scan je Quelle -> schneller Diff
  logs/
    jobs.jsonl               eine Zeile je Lauf (Start, Ende, Dauer, Fehler)
```

**Regel:** Es wird **nur innerhalb von `<repo>`** geschrieben (plus dem vom
Nutzer angegebenen Restore-Ziel). Keine temporären Dateien außerhalb, keine
Änderung an den Quellen – die Quellen werden ausschließlich gelesen.

## 4. `repo.json`

Wird beim `init` **einmal** geschrieben und danach nicht mehr verändert
(außer `motor_version`).

```json
{
  "format_version": 1,
  "kind": "easybackup-repo",
  "block_size": 1048576,
  "hash": "sha256",
  "compression": ["raw", "deflate"],
  "enc": "none",
  "pack_max_bytes": 1073741824,
  "created_at": "2026-12-23T18:00:00+01:00",
  "motor_version": "0.1.0"
}
```

| Feld | Bedeutung | v1 fest |
|---|---|---|
| `format_version` | Version dieses Dokuments | `1` |
| `kind` | Kennung, damit kein fremdes Verzeichnis überschrieben wird | `easybackup-repo` |
| `block_size` | Blockgröße in Bytes | `1048576` (1 MiB) |
| `hash` | Hash-Verfahren für Block-IDs | `sha256` |
| `compression` | erlaubte Werte im Flag eines Records | `raw`, `deflate` |
| `enc` | Verschlüsselung | `none` – **Feld ist für später reserviert** |
| `pack_max_bytes` | ab dieser Größe wird ein neues Pack begonnen | 1 GiB |
| `motor_version` | schreibendes Programm | `agent/VERSION` |

**Warum `enc: none` schon jetzt im Format steht:** Verschlüsselung lässt sich
später einbauen, ohne das Format zu brechen – pro Record gibt es ein Flag. Wird
`enc` jemals von `none` auf etwas anderes gesetzt, gilt das als neue
`format_version`, weil alte Leser die Daten dann nicht mehr deuten können.

**Blockgröße 1 MiB – Begründung:** Bei 2 TB Datenmenge entstehen rund
2 Mio Blöcke. Ein Index-Eintrag kostet ~40 Byte, also ~80 MB im Arbeitsspeicher
– das passt auf dieser Maschine (7 GB, davon 5 GB frei). Kleinere Blöcke würden
das Dedupe feiner machen, aber Index und Pack-Verwaltung aufblähen; größere
Blöcke verschenken Dedupe (jede Änderung zieht einen ganzen Block nach).

## 5. Blockbildung

1. Eine Datei wird ab Offset 0 in Stücke von genau `block_size` geteilt.
2. Der **letzte** Block ist kürzer (Rest).
3. Datei ≤ `block_size` → genau ein Block. Datei mit 0 Byte → **null** Blöcke,
   aber ein Eintrag im Manifest (sonst wäre sie beim Restore unsichtbar).
4. Die Blockgrenzen hängen **nur von der Position** ab, nicht vom Inhalt.

**Warum in v1 keine inhaltsabhängigen Grenzen (CDC):** Verfahren wie
*Content-Defined Chunking* (restic, borg) wählen die Grenzen anhand des Inhalts.
Das ist nur dann überlegen, wenn jemand **am Dateianfang** Daten einfügt oder
löscht – dann verschiebt sich alles und feste Blöcke werden unbrauchbar. Bei
Fotos, Videos, Musik und Dokumenten passiert das praktisch nie; bei Logdateien
oder Datenbank-Dumps, die vorne rotieren, schon.

Der Aufwand für CDC ist vielfach höher (Rolling-Hash über jedes Byte → in reinem
Python nicht schnell genug), der Nutzen im geplanten Anwendungsfall klein.
Deshalb: **feste Blöcke in v1, CDC als mögliche v2** – dann über ein neues Feld
`chunking: "fixed" | "fastcdc"` in `repo.json`, festgelegt **beim Init**. Ein
bestehendes Repo behält sein Verfahren; beide Varianten können parallel
existieren.

## 6. Block-ID und Hashen

1. `block_id = SHA-256(Originalbytes des Blocks)`, hexadezimal, klein, 64 Zeichen.
2. **Reihenfolge ist bindend:** Block lesen → **hashen** → prüfen, ob die ID im
   Index bekannt ist → **nur wenn unbekannt**: komprimieren → in Pack schreiben
   → in Index eintragen.
3. **Begründung der Reihenfolge:** Der Hash läuft über die Originalbytes, nie
   über komprimierte. Kompression ist nicht stabil (anderer Level, andere
   Bibliotheksversion → andere Bytes). Würde man komprimierte Bytes hashen,
   wäre nach jeder Änderung an der Kompression **das gesamte Repo „neu"** und
   das Dedupe zerstört.
4. Zusätzlich wird je Datei ein **Datei-Hash** (`SHA-256` über die ganze Datei)
   im Manifest gespeichert. Er ist die Prüfsumme für den Restore-Test.
5. Hash-Kollisionen werden als praktisch ausgeschlossen behandelt (2^-128).
   Eine Kollision würde bedeuten: falscher Inhalt wird als „schon vorhanden"
   erkannt und nicht gespeichert.

## 7. Pack-Dateien

Ein Pack ist eine Aneinanderreihung von Records ohne Kopf- oder Fußzeile.
Der Name ist eine 4-stellige laufende Nummer: `0001.pack`, `0002.pack`, …

**Record-Format (Little Endian):**

```
[4 Byte] Länge des Payloads (ohne diese 5 Byte Kopf)
[1 Byte] Flags        Bit 0 = 1 -> Payload ist deflate-komprimiert
                               0 -> Payload ist roh
[Länge]  Payload
```

- Erreicht ein Pack `pack_max_bytes` (1 GiB), wird es geschlossen und die
  nächste Nummer begonnen.
- **Commit-Regel (wichtig für Stromausfall/Abbruch):** Ein Pack wird erst
  benutzt, wenn es vollständig geschrieben, geflusht und per `fsync` auf die
  Platte gebracht wurde. **Erst danach** werden die zugehörigen Index-Einträge
  geschrieben und committet. **Erst danach** wird der Snapshot geschrieben.
  Reihenfolge: `Pack → fsync → Index-Commit → Snapshot`.
- Ein **abgeschnittener Record** am Pack-Ende ist ein erwarteter Fehlerfall: Er
  wird ignoriert. Maßgeblich ist der Index; beim Neuaufbau des Index wird ein
  unvollständiger letzter Record verworfen (siehe § 9 und § 15).
- Blöcke werden **niemals** nachträglich verändert oder überschrieben – ein Pack
  ist nach dem Schließen unveränderlich („append only"). Nur `prune` (§ 14)
  erzeugt neue Packs und löscht alte.

## 8. Kompression

Verfahren: `zlib` (deflate) aus der Standardbibliothek, Standard-Level 6.

**Regel pro Block:**

1. Block komprimieren.
2. Ist das Ergebnis **kleiner als 90 %** der Originalgröße → als `deflate`
   speichern (Flag-Bit 0 = 1).
3. Sonst → **roh** speichern (Flag-Bit 0 = 0). Kompression, die nichts bringt,
   kostet nur Rechenzeit beim Schreiben **und** beim Lesen.

**Dateitypen, bei denen gar nicht erst komprimiert wird** (bereits komprimiert,
Ersparnis 0–2 %): `jpg jpeg png webp heic gif mp4 mov mkv avi m4v mp3 m4a aac
ogg opus flac zip 7z rar gz bz2 xz pdf docx xlsx pptx`.

Die Liste ist eine **Abkürzung**, keine Sicherheitsgrenze: Sie spart Rechenzeit.
Die Regel aus Punkt 2 gilt immer und würde dieselben Dateien ohnehin roh
speichern.

**Erwartete Ersparnis (Richtwerte):** Text, JSON, Logs, Quellcode, CSV:
3–10×. WAV: 10–30 %. Bereits komprimierte Medien: 0 %. Deshalb ist die
Gesamtersparnis bei einem Medien-Backup klein – der Platzgewinn kommt hier
**vom Dedupe**, nicht von der Kompression.

**Prüfbarkeit:** Im Index steht neben `length` (Länge im Pack) auch `ulen`
(Original-Länge). Nach dem Dekomprimieren muss die Länge `ulen` betragen – sonst
gilt der Block als beschädigt (§ 15).

## 9. Index (SQLite)

Der Index ist ein **Cache**, nicht die Wahrheit. Die Wahrheit sind die Packs
(Inhalt) und die Snapshots/Manifeste (Struktur). Der Index ist jederzeit aus den
Packs **rekonstruierbar** – das ist die wichtigste Ausfallabsicherung.

```sql
CREATE TABLE chunks (
  block_id TEXT PRIMARY KEY,   -- 64 hex
  pack     TEXT NOT NULL,      -- "0001.pack"
  offset   INTEGER NOT NULL,   -- Byte-Position des Record-Kopfes
  length   INTEGER NOT NULL,   -- Payload-Länge im Pack
  ulen     INTEGER NOT NULL,   -- Original-Länge nach Dekompression
  flags    INTEGER NOT NULL    -- Bit 0 = deflate
);
CREATE INDEX chunks_pack ON chunks(pack);

CREATE TABLE packs (
  name       TEXT PRIMARY KEY,
  bytes      INTEGER NOT NULL,
  blocks     INTEGER NOT NULL,
  sealed     INTEGER NOT NULL,   -- 1 = vollständig geschrieben und fsync't
  created_at TEXT NOT NULL
);

CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
-- meta: schema_version, last_snapshot, last_prune
```

**Einstellungen:** `journal_mode=WAL`, `synchronous=FULL` (der Index darf bei
Stromausfall nicht „optimistisch" sein), `PRAGMA foreign_keys=ON`.

**Neuaufbau (`index rebuild`):** Alle Packs der Reihe nach öffnen, Records
lesen, Payload dekomprimieren, `SHA-256` **neu berechnen**, Eintrag schreiben.
Ein unvollständiger letzter Record wird dabei verworfen. Dauer bei 2 TB: einige
Stunden (die Platte limitiert) – deshalb ist der Rebuild ein **Notfallweg**, kein
Normalbetrieb.

**Sperre:** `repo.lock` enthält PID, Hostname und Startzeit des schreibenden
Prozesses. Existiert die Datei und läuft der Prozess noch → Abbruch mit klarer
Meldung („Repo ist gesperrt durch …"). Läuft er nicht mehr → Sperre gilt als
verwaist und darf übernommen werden (mit Hinweis im Log).

## 10. Datei-Manifest

Ein Manifest beschreibt **eine Sicherung einer Quelle**: welche Dateien mit
welchen Blöcken. Es liegt separat unter `manifests/`, weil es bei Millionen
Dateien sehr groß wird – der Snapshot (§ 11) bleibt dadurch klein und schnell
lesbar.

```json
{
  "format_version": 1,
  "manifest_id": "m-2026-12-23T180000-k-backup",
  "source": "K:\\BACKUP",
  "created_at": "2026-12-23T18:00:00+01:00",
  "file_count": 12345,
  "total_bytes": 987654321,
  "files": [
    {
      "p": "urlaub/foto.jpg",
      "s": 4823001,
      "m": "2026-12-20T14:03:11Z",
      "a": 33188,
      "h": "3f9a…",
      "b": ["9c2e…", "41bb…", "7d03…", "aa19…", "5f6c…"]
    }
  ]
}
```

| Feld | Bedeutung |
|---|---|
| `p` | Pfad **relativ zur Quelle**, Trenner immer `/` (plattformneutral) |
| `s` | Größe in Bytes |
| `m` | mtime, UTC, ISO 8601 mit `Z` |
| `a` | Attribut-/Moduswert (POSIX-Modus oder Windows-Attribute) |
| `h` | Datei-Hash (SHA-256 über die ganze Datei) |
| `b` | Block-IDs in **Reihenfolge** (leer bei 0-Byte-Datei) |

**Regeln**

1. Pfade werden so gespeichert, wie sie im Dateisystem stehen – **keine**
   Umwandlung der Groß-/Kleinschreibung. Der Vergleich ist case-sensitiv.
   *Grenzfall, bewusst so:* Auf NTFS sind `Foto.jpg` und `foto.jpg` dieselbe
   Datei; auf Linux nicht. Ein Wechsel der Quelle zwischen den Systemen kann
   deshalb einen scheinbaren „gelöscht + neu" erzeugen.
2. Symlinks werden **nicht** verfolgt, sondern als eigener Eintrag mit Ziel
   gespeichert (Feld `l`). Kreiselnde Verzeichnisse sind damit ausgeschlossen.
3. Das Manifest selbst wird zusätzlich als Block gespeichert (gleiches
   Verfahren) – so kann auch die Struktur dedupliziert werden.
4. Ein Manifest ist nach dem Schreiben unveränderlich.

## 11. Snapshot

Ein Snapshot ist der „Commit": Er sagt, **wann** welche Quelle mit welchem
Manifest gesichert wurde.

```json
{
  "format_version": 1,
  "id": "2026-12-23T180000",
  "time": "2026-12-23T18:00:00+01:00",
  "source": "K:\\BACKUP",
  "tag": "quelle-k-backup",
  "parent": "2026-12-16T180000",
  "manifest": "m-2026-12-23T180000-k-backup",
  "filter": {"include": [], "exclude": ["$RECYCLE.BIN", "System Volume Information"]},
  "stats": {
    "files": 12345,
    "bytes": 987654321,
    "files_new": 12,
    "files_changed": 3,
    "files_deleted": 1,
    "blocks_new": 42,
    "bytes_new": 1234567,
    "duration_s": 96
  },
  "status": "complete"
}
```

| Feld | Bedeutung |
|---|---|
| `id` | Zeitstempel, sekundengenau, lokale Zeit – **eindeutig**; existiert die ID schon, wird die Sicherung abgelehnt (kein Überschreiben) |
| `parent` | vorheriger Snapshot **derselben Quelle** oder `null` |
| `manifest` | Verweis auf `manifests/<manifest_id>.json` |
| `status` | `complete` oder `aborted` |
| `stats` | nur Information für die GUI; **keine** Rechengrundlage |

**Regeln**

1. Ein Snapshot wird **zuletzt** geschrieben (nach Packs und Index) und ist dann
   unveränderlich.
2. `status: aborted` entsteht, wenn ein Lauf abgebrochen wurde. Solche Snapshots
   zählen **nicht** als gültige Sicherung und sind **nie** Basis für einen Diff
   oder für `prune`-Entscheidungen.
3. Snapshots **teilen** Blöcke. Zwei Sicherungen derselben unveränderten Quelle
   kosten daher fast keinen Platz (nur ein neues Manifest + Snapshot).
4. Mehrere Quellen dürfen denselben Zeitstempel nicht doppelt belegen – die ID
   wird bei Kollision um eine laufende Nummer ergänzt (`…-2`).

## 12. Diff-Regeln („was hat sich geändert?")

Verglichen werden **zwei Manifeste** (meist: letzter Snapshot der Quelle gegen
den neuen Scan).

**Vorgehen je Pfad**

1. Pfad nur im neuen Manifest → **neu**
2. Pfad nur im alten Manifest → **gelöscht**
3. Pfad in beiden:
   - `s` (Größe) **und** `m` (mtime) gleich → **unverändert** (kein Hashen, schnell)
   - sonst: `h` (Datei-Hash) vergleichen → gleich = unverändert, ungleich = **geändert**
4. Ergebnis ist eine Liste mit vier Ausprägungen: `neu`, `geändert`, `gelöscht`,
   `unverändert` – genau das, was die GUI in #4 anzeigen soll.

**Bewusster Grenzfall:** Ändert sich der Inhalt, aber Größe **und** mtime bleiben
gleich, wird die Änderung **nicht** erkannt. Das ist eine Entscheidung für Tempo:
sonst müsste bei jedem Lauf alles neu gehasht werden (bei 2 TB rund 20 Minuten
reine Rechenzeit plus 4–6 Stunden Plattenlesen). Wer es genau wissen will, nutzt
`--force` (alles hashen) oder `verify` (§ 15). Der Grenzfall wird in der GUI
nicht verschwiegen, sondern als Option „gründlich prüfen" angeboten.

**Bezugsgröße:** Der Diff läuft immer gegen den **letzten `complete`-Snapshot
derselben Quelle**. Gibt es keinen, ist alles „neu".

**Vorab-Anzeige (GUI):** `--dry-run` führt den Scan und den Diff aus, schreibt
aber **nichts** ins Repo. Das ist die Grundlage für „zeig mir erst, was sich
ändern würde".

## 13. Restore

```
restore --snapshot <id> [--path <relativer/pfad>] --target <zielordner> [--verify] [--force]
```

**Ablauf**

1. Manifest des Snapshots laden.
2. Passende Einträge wählen (einzelne Datei, ein Ordner oder alles).
3. Zielordner prüfen: existiert die Datei schon und `--force` fehlt → **überspringen
   und melden**, nie stillschweigend überschreiben.
4. Blöcke in Reihenfolge lesen, bei Flag `deflate` dekomprimieren, Länge gegen
   `ulen` prüfen, schreiben.
5. **Pflichtprüfung:** Größe und Datei-Hash `h` gegen die geschriebene Datei
   vergleichen. Weicht etwas ab → Datei wird als `<name>.corrupt` abgelegt und
   der Restore endet mit Fehler (kein „scheinbar erfolgreicher" Restore).
6. mtime und Modus/Attribute setzen, soweit das Zielsystem es kann (FAT32-Ziel
   kann keine Rechte – dann Hinweis im Log).
7. Ergebnis je Datei in `logs/jobs.jsonl` festhalten.

**Verbote:** Das Repo ist **nie** Restore-Ziel. Ein Restore schreibt niemals in
Packs, Index oder Snapshots.

## 14. Retention und `prune`

Die **Policy** (wie viele Snapshots bleiben) ist Entscheidung **D9** und hier
absichtlich offen. Dieses Kapitel legt nur die **Mechanik** fest.

1. `retention --dry-run` zeigt an, welche Snapshots nach der gewählten Regel
   wegfallen würden, ohne etwas zu löschen.
2. Löschen eines Snapshots entfernt nur `snapshots/<id>.json` und das zugehörige
   Manifest – **keine** Blöcke.
3. `prune` zählt danach, welche Blöcke von **keinem** verbleibenden Snapshot mehr
   referenziert werden („tote Blöcke").
4. Packs mit vielen toten Blöcken werden **neu geschrieben** (nur lebende Blöcke),
   alte Packs erst danach gelöscht. Reihenfolge: neu schreiben → `fsync` →
   Index aktualisieren → altes Pack löschen.
5. Ein Pack, in dem fast alles lebt, bleibt unangetastet (Umschreiben kostet
   mehr, als es bringt). Richtwert: neu schreiben ab > 50 % toten Blöcken.
6. `prune` läuft **nie** gleichzeitig mit einem Backup (Repo-Sperre, § 9).

## 15. Fehlerfälle

Grundregel: **Ein Fehler wird gemeldet, nie verschwiegen.** Ein Restore, der
„durchläuft" und beschädigte Daten liefert, ist der schlimmste Fall.

| Fall | Verhalten |
|---|---|
| Teilrecord am Pack-Ende | ignorieren; beim `index rebuild` abschneiden |
| Pack-Datei fehlt | betroffene Blöcke als **fehlend** melden; `verify` endet mit Fehler; Restore bricht für diese Datei ab |
| Index fehlt oder beschädigt | aus Packs rekonstruieren (`index rebuild`), vorher Hinweis |
| Snapshot `status: aborted` | nicht als Diff-Basis, nicht als „Sicherung vorhanden" zählen |
| Block im Index, Daten im Pack nicht lesbar | Fehler bei `verify`, Restore bricht ab – **kein** Ersatz durch Nullen |
| Dekomprimierte Länge ≠ `ulen` | Block beschädigt → Fehler, betroffene Dateien auflisten |
| Datei-Hash nach Restore ≠ `h` | Datei als `.corrupt` ablegen, Fehler, Exit-Code ≠ 0 |
| Abbruch mitten im Sichern (Strom/`kill`) | verwaiste Blöcke ohne Snapshot – harmlos, werden von `prune` erfasst; Repo bleibt benutzbar |
| Platte voll | **vor** dem Lauf `shutil.disk_usage` prüfen und während des Laufs bei jedem Pack-Wechsel; Abbruch mit klarer Meldung, kein halber Snapshot |
| Repo gesperrt (`repo.lock` mit lebendem Prozess) | Abbruch mit Namen/PID des Sperrenden |
| `format_version` unbekannt | Abbruch, Repo wird **nicht** beschrieben |

**Exit-Codes (für Skripte/GUI):** `0` = alles gut · `1` = Warnungen (z. B. Datei
übersprungen) · `2` = Fehler (nichts geschrieben bzw. Restore unvollständig) ·
`3` = Repo gesperrt oder nicht unterstützt.

## 16. Nicht-Ziele von v1

Bewusst **nicht** enthalten – jedes davon wäre ein eigenes Ticket:

- **Verschlüsselung** – Feld `enc` ist reserviert, Einbau später ohne Bruch.
- **Inhaltsabhängige Blockgrenzen (CDC)** – als v2 über `chunking` vorgesehen.
- **Netzwerk/Transport** – wie die Bytes auf das Ziel kommen, regelt **D6**
  (entschieden: SSH/SFTP, `docs/entscheidungen.md`); das Format selbst ist
  transportneutral (§ 3).
- **Mehrere gleichzeitig schreibende Clients** – v1 hat eine Sperrdatei.
- **Kompression mit zstd** – wäre ein Paket, v1 bleibt bei `zlib` (Standard).
- **Paralleles Schreiben in mehrere Packs** – v1 schreibt sequenziell.
- **GUI** – sie liest Snapshot/Manifest/Index, schreibt nie ins Repo.

## 17. Abnahmekriterien für Etappe 1 (Code)

Der Motor gilt erst als fertig, wenn **alle** Punkte belegt sind:

1. **Roundtrip:** Testordner mit ~200 Dateien (0 Byte, genau 1 MiB, > 1 MiB,
   Umlaute/Unicode-Namen, verschachtelte Ordner, eine Datei mit lauter Nullen)
   sichern → Quelle löschen → Restore → **alle Datei-Hashes gleich**.
2. **Leerlauf:** zweiter Lauf ohne Änderung → **0 neue Blöcke**, Dauer deutlich
   kürzer als der erste Lauf.
3. **Änderung:** eine Datei mitten im Inhalt ändern → nur die betroffenen Blöcke
   sind neu (Prüfung über `stats.blocks_new`).
4. **`verify`:** alle Blöcke lesbar, alle Hashes stimmen; manipulierter Block
   wird **erkannt** (Test durch gezieltes Verfälschen eines Bytes im Pack).
5. **Abbruch:** Prozess mitten im Lauf beenden → Repo bleibt benutzbar, kein
   `complete`-Snapshot, nächster Lauf funktioniert.
6. **Index-Verlust:** `index/index.db` löschen → `index rebuild` → `verify` grün.
7. **Diff:** neu / geändert / gelöscht werden korrekt erkannt, inklusive
   `--dry-run` ohne Schreibzugriff.
8. **Restore-Sicherheit:** ohne `--force` wird eine vorhandene Datei nicht
   überschrieben; Repo ist nie Ziel.
9. **Nur Standardbibliothek:** `agent/` importiert ausschließlich Module, die
   ohne Installation vorhanden sind (Nachweis: Lauf in frischer `.venv`).
10. **Tests laufen ohne Installation:** `python -m unittest discover` in
    `agent/tests/` – **kein `pytest`**, weil das ein Paket wäre.

## 18. Versionierung

| Was | Wo | Start |
|---|---|---|
| **Format** | `format_version` in `repo.json` und in jeder JSON-Datei | `1` |
| **Motor** | `agent/VERSION` (Konstante in `agent/main.py`) | `0.1.0` bei der ersten Codezeile |
| **GUI** | `app/pubspec.yaml` | `0.1.0` (bereits gesetzt, Ticket #1) |

Format und Motorversion sind **getrennt**: Der Motor darf neue Versionen
bekommen, ohne dass sich das Format ändert. Umgekehrt gilt: Steigt
`format_version`, muss der Motor das im `--version`-Ausgabe und in
`repo.json` (`motor_version`) widerspiegeln.

---

## Offene Punkte, die dieses Format absichtlich nicht entscheidet

| Punkt | Warum hier offen | Wo es entschieden wird |
|---|---|---|
| **D6** Transport/Wo läuft der Motor | Format ist transportneutral (§ 3) | **entschieden:** SSH/SFTP, Motor im Client (`docs/entscheidungen.md`) |
| **D7** Umfang der Quellen | `filter.include/exclude` ist vorbereitet | D7 |
| **D9** Retention-Policy | Mechanik steht (§ 14), Zahlen fehlen | D9 |
| **D10** Was nicht gesichert wird | `filter.exclude` ist vorbereitet | D10 |
| **Verschlüsselung** | Feld `enc` reserviert (§ 4) | späteres Ticket |
| **CDC** | Feld `chunking` reserviert (§ 5) | v2, nur bei Bedarf |
