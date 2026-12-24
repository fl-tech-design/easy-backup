# Plan (konkret)

Ziel: **MVP in kleinen Schritten** – jeder Schritt ist allein nützlich und
rückbaubar. Reihenfolge nach `roadmap.md`; Entscheidungen in `entscheidungen.md`.

## Zielbild (MVP nach Schritt 1–4)

1. Auf `E:` liegt ein Snapshot-Repository.
2. Ein Befehl/ein Klick sichert eine definierte Quelle (z. B. `K:\BACKUP`).
3. Man sieht: **wann** gesichert wurde, **was sich geändert hat**, **was drin ist**.
4. Einzelne Punkte lassen sich zurückholen.
5. Dieselbe Bedienung auf Windows und Linux.

## Datenmodell (Vorschlag, noch nicht festgelegt)

| Objekt | Inhalt |
|---|---|
| `sources.json` | Registry: Name, Pfad/URL, Transport, Filter, Ziel-Subpfad |
| Snapshot | vom Motor erzeugt (ID, Zeit, Quelle, Größe, Dateizahl) |
| `catalog.json` | Index: Snapshot-ID → Quelle → Kurzstatistik (für die GUI lesbar) |
| Job-Log | eine Zeile je Lauf: Start/Ende, Dauer, übertragen, Fehler |

Damit bleibt die GUI unabhängig vom Motor: sie liest `catalog.json`, nicht das
Repo-Format.

## Technische Wahl (Empfehlung – Freigabe nötig)

| Baustein | Empfehlung | Warum |
|---|---|---|
| Motor | **eigenes Chunk-Format** (Python 3.12, `.venv`, nur Standardbibliothek) – entschieden D5 | keine Installationen, Format selbst beherrschbar, Dedupe über 1-MiB-Blöcke, Spezifikation in `docs/format.md` |
| Transport | SSH/SFTP zu SOUNDSTATION | schon gehärtet, key-only, keine Firewall-Änderung |
| Repo | `E:\backup-repo` | NTFS, 1,82 TiB, leer |
| Quelle 1 | Windows: `K:\BACKUP`, `K:\BU-Data`, `K:\ai-hq`, `K:\homeBACKUP_RSYNC` | lokal, kein Transport nötig |
| Quelle 2 | Linux: ausgewählte Ordner im WSL-Home | per SFTP, nur was wirklich gebraucht wird |
| GUI | **Flutter-Desktop** (Windows + Linux), entschieden als D4 | ein Code, gleiche Optik, später Android; **keine Web-GUI** |

## Schritte

### S0 · Vorbereitung (heute, ~10 min)

- [x] Entscheidung **D5 (Motor)** – entschieden: eigenes Chunk-Format (`docs/format.md`)
- [x] Entscheidung D6 (Transport) – entschieden: SSH/SFTP über System-OpenSSH
      (Engine im Client, Repo lokal aufbauen, dann `sftp`-Push)
- [ ] Verschlüsselung entscheiden (v1: `enc: none`, Feld im Format reserviert)
- [ ] Klären: welche Quellen in welcher Reihenfolge (D7)

### S1 · Repo auf `E:` initialisieren (ca. 10 min) — ✅ 23.12.2026

```bash
cd agent && python3 -m venv .venv      # nur im Projektordner, nichts im System
.venv/bin/python main.py init --repo <repo-pfad>
```

Erzeugt `repo.json`, `packs/`, `index/`, `snapshots/`, `manifests/`, `cache/`,
`logs/` genau nach `docs/format.md`. Prüfen: `repo.json` lesen, `index/index.db`
existiert, `verify` meldet ein leeres, gültiges Repo.

**Ergebnis:** Staging-Repo `/home/tohan/easy-backup-repo` (Client) angelegt,
`sftp`-Push nach **`E:\Backup 01`** (SOUNDSTATION). `verify` auf dem leeren Repo
grün. `.venv` (Python 3.12.3) im Projektordner, `unittest` dort **20/20 grün**
(Stand S1; heute **39/39**) → Abnahmekriterium „nur Standardbibliothek" belegt.

**Voraussetzung Vollformat:** bewusst **nicht** eingehalten – der Nutzer hat am
23.12. entschieden, sofort auf `E:` zu testen; der Nachtlauf 24.12. 00:00 löscht
`E:\Backup 01` wieder. (`E:` war als NTFS nutzbar, `fsutil` geprüft.)

### S2 · Erster Snapshot (ca. 20 min) — ✅ 23.12.2026

```bash
python main.py backup --repo <repo-pfad> --source <quelle> --tag <tag> --remote host:/E:/Backup 01
python main.py snapshots --repo <repo-pfad>
python main.py diff --repo <repo-pfad> --source <quelle>
python main.py verify --repo <repo-pfad>
```

**Ergebnis (Quelle `testdata/Testordner1`, 2 Textdateien, 410 KiB):**

| Messwert | Wert |
|---|---|
| Dateien / Bytes | 2 / 410,3 KiB |
| Dauer (lokal) | 0,02 s |
| Pack-Größe | 420 169 B → **11 602 B** (deflate) |
| `blocks_new` 1. Lauf | 2 |
| `blocks_new` 2. Lauf | **0** (Leerlauf bestätigt) |
| Transport | 10 Dateien / 49 KB nach `E:\Backup 01` (Motor 0.1.0: immer das ganze Repo) |
| Durchsatz WLAN | 1,9 MB/s hoch / 2,9 MB/s runter → Ticket #10 |
| Delta-Push (Motor 0.2.0) | nur Dateien mit anderer Größe; Ziel-Liste per `sftp ls -l`, Messwert in `logs/jobs.jsonl` |
| Fehlerliste | keine |

Damit ist die Machbarkeit bewiesen – ohne GUI (und zusätzlich mit GUI 0.5.0,
Schaltfläche „Sichern").


### S3 · Zweite Quelle (30–60 min)

- Windows: `K:\BU-Data`, `K:\ai-hq`, `K:\homeBACKUP_RSYNC` als eigene Tags.
- Linux-Home: per SFTP – Quelle auf dem Client lesen und Blöcke zum Ziel
  schreiben, oder Quelle als Mount. **Zu entscheiden** (D6, Transport-Detail).

### S4 · Katalog + CLI „was ist neu?" (1 Tag)

- Skript, das `snapshots/` und `manifests/` des eigenen Repos liest und
  `catalog.json` schreibt (Felder nach `docs/api.md`).
- CLI-Ausgabe: Quelle · letzter Snapshot · +neu/+geändert/−gelöscht · Größe.

### S5 · Flutter-App-Gerüst (Tickets #1, #3, #4)

- `app/` anlegen, Mock-Daten nach `docs/api.md`
- Screens: Backup-Ziel → Quellen → Änderungen (alt → neu)
- `cd app && flutter analyze && flutter test`, Version in `app/pubspec.yaml`

### S6 · Echte Anbindung + Diff-Ansicht (Tickets #5, #6)

- Gegenseite nach `docs/api.md` mit Daten aus dem Motor (Ticket #2/#5)
- grafische Diff-Ansicht im GitHub-Stil (Prio 2)

## Reihenfolge-Hinweis (Stand 24.12.2026)

Für **24.12. 00:00** war ein **Vollformat von `E:`** eingeplant (Task
`FormatE_Voll`, siehe `/home/tohan/backups/soundstation-aenderungen.md`).
Ein Vollformat löscht das Volume → **Repo-Init erst nach diesem Lauf**
(S1 verschiebt sich auf „nach dem Nachtlauf"). Bis dahin können Code, Tests und
Spezifikation fertig sein, aber kein Repository auf `E:` angelegt werden.

**Ergebnis 24.12.:** Der Task formtierte um 00:00 nicht (Skript blieb bei
`pause`); der Nutzer startete die Vollformatierung **manuell** – sie lief
**vollständig durch** (Ende **05:14:10**, Ntfs-Id 98 „Volume E: ist
fehlerfrei", keine Disk-Fehler, SMART 5/197/198/199 = 0). `E:` ist
**NTFS/BUDISC, leer, 1,82 TiB frei** ⇒ **freigegeben**, das alte
`E:\Backup 01` ist gelöscht. Task und Skript wurden entfernt (Ticket #7
**CLOSED**). **S1 ist damit frei: Repo `E:\Backup 01` neu anlegen.**

## Risiken / offene Punkte

| Risiko | Gegenmaßnahme |
|---|---|
| Vollformat lief am 23.12. nicht durch (Hänger bei 5,4 %) | **24.12. erledigt:** zweiter, manueller Lauf lief vollständig durch (`E:` leer, NTFS, SMART 5/197/198/199 = 0, keine Disk-Fehler) – Ursache des Hängers bleibt ungeklärt, trat nicht wieder auf |
| Seagate ST4000DM000: **6107 UDMA-CRC-Fehler** (kumuliert, aktuell konstant) | Kabel/Port prüfen, danach Zähler beobachten |
| Seagate `Load_Cycle_Count` 158 716 in 30 741 h | APM/Idle-Parken prüfen, bevor sie als Backup-Ziel dauerhaft läuft |
| `K:`/`L:` sind FAT32 | nur als Quelle nutzen; Ziel bleibt NTFS |
| Unbenutzte 785-GiB-Partition auf der Seagate (`Index 4`) | vor dem Aufräumen einmal einsehen (Buchstabe zuweisen, Inhalt prüfen) |
| Hängende PowerShell-Aufrufe auf SOUNDSTATION | siehe `system-inventar.md` → „Hängende Aufrufe" |
| Eigenbau-Motor: ein Restore-Fehler fällt erst im Ernstfall auf | Abnahmekriterien in `docs/format.md` § 17 sind Pflicht (Roundtrip, `verify`, manipulierter Block), **bevor** das erste echte Backup läuft |

## Nicht in diesem Plan

Cloud, Internet-Transport, Dauer-Snapshots, VM-Knoten, Windows-Dienste,
Verschlüsselungs-Rotation.
