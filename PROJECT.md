# Project Brain – Easy Backup

> **Einstiegspunkt für neue Chats.** Der Agent hält diese Datei bei jeder
> Änderung aktuell (Stand, Versionen, Probleme, Issues). Wer hier neu einsteigt:
> erst diese Datei lesen, dann loslegen – der Rest des Repos muss nur bei Bedarf
> nachgeschaut werden. Stand: 2026-12-23, 21:35 (**Änderungen-Screen**: drei
> Gruppen je Quelle, alt/neu je Datei, Klick-Vergleich, GUI **0.4.0**, Issue #4
> CLOSED, Commit `ca5a1f7`). Davor: Dark Mode (Issue #9 CLOSED, Commit `fee458f`),
> Ticket #3 – Quellen-Screen mit Ziel-Zuordnung + Status (Issue #3 CLOSED, Commit
> `e33e283`); Ticket #2 – eigenes Chunk-Format (`docs/format.md` v1).

## Versionen (getrennt!)

| Komponente | Version | Ort |
|---|---|---|
| **Agent** (Backend/CLI) | **0.1.0 geplant** (noch nicht angelegt) | `agent/VERSION` + Konstante in `agent/main.py` |
| **Repo-Format** | **1** | `format_version` in `repo.json` – Spezifikation `docs/format.md` |
| **GUI** (Flutter) | **0.4.0** | `app/pubspec.yaml` + `appVersion` in `app/lib/main.dart` |

Regel: **Jede Änderung an einer Komponente = eigener Versions-Bump**, nie
dieselbe Nummer für Agent und GUI. Bump wird vor dem Build per Button bestätigt.

## Was ist das?

Lokales Backup-System zwischen **Windows 10 (SOUNDSTATION)** und **Linux (WSL,
renderstation)** – sinngemäß „GitHub für die eigenen Dateien": Snapshots
erzeugen, **sehen was sich geändert hat**, einzelne Punkte sichern und
zurückholen, gleiche Bedienung auf beiden Systemen.

Bewusst **nicht**: stilles Auto-Backup, Cloud/Internet-Transport, VM-Knoten,
Windows-Dienste. Gesichert wird nur, was ausgelöst wird.

## Systeme (verifiziert 2026-12-23)

| System | Rolle | Fakten |
|---|---|---|
| **SOUNDSTATION** | Ziel / Repo-Host | Windows 10 Pro 19045, `192.168.1.25`, User `hansp` (Admin) |
| **renderstation** | Client / Entwicklung | WSL Ubuntu, User `tohan` |

- **Zugang SOUNDSTATION:** ausschließlich `ssh aihq01-server-host`
  (Key `~/.ssh/id_ed25519_win11`), **key-only**, Passwort-Login deaktiviert.
  `ssh hansp@192.168.1.25` funktioniert **nicht**.
- **SMB:** `LanmanServer` läuft, aber nur Default-Shares (`C$ E$ K$ L$ ADMIN$ IPC$`);
  Netzwerkprofil **Public** → eingehende Freigaben blockiert.
- **Toolchain:** Flutter 3.47.9 · Dart 3.13.7 · Python 3.12.3 (WSL) / 3.9.13 (Win)
  · Node 26.13 · Rust 1.99 · Git 2.43 (WSL) / 2.39 (Win) · `gh` 2.107
- **Auf Windows fehlt:** `rsync`, `restic`, `kopia`, `node`

## Laufwerke

| LW | Name | FS | Größe | Rolle |
|---|---|---|---|---|
| `E:` | **BUDISC** | **NTFS** | 2 TB, 1,82 TiB frei | **Backup-Ziel** (WD Red, WD20EFRX) |
| `K:` | 4 TERA T1 | FAT32 | 2 TB | Quelle: `BACKUP`, `BU-Data`, `ai-hq`, `homeBACKUP_RSYNC` |
| `L:` | 4 TERA T2 | FAT32 | 891 GiB | Quelle: `Videos` |
| `C:` | – | NTFS | 931 GB | System + Audio (Ableton, NI, VST3) |

- `K:`/`L:` liegen auf **einer** Seagate **ST4000DM000** (30 741 h):
  kumuliert **6107 UDMA-CRC-Fehler** (aktuell konstant), `Load_Cycle_Count` 158 721,
  zusätzlich eine **785-GiB-Partition ohne Laufwerksbuchstaben** (`Index 4`,
  evtl. alte Backups – noch nicht eingesehen).
- WD Red (E:): 20 888 h, SMART **5 = 0, 197 = 0, 198 = 0, 199 = 0**, 31–35 °C.
  Der ursprüngliche Pending-Sektor ist nach dem Schreiben über die Fläche weg.

## Architektur (D5 entschieden – D6 offen)

| Schicht | Stand |
|---|---|
| Transport | SSH/SFTP zu SOUNDSTATION (vorhanden, gehärtet) – **D6 offen** (auch: wo der Motor läuft) |
| Motor | **eigenes Chunk-Format** – feste 1-MiB-Blöcke, SHA-256 je Block, Dedupe, `zlib`, Pack-Dateien, SQLite-Index (D5 entschieden, `docs/format.md`) |
| Repo | `E:\backup-repo` (`format_version: 1`, `enc: none` reserviert) |
| Katalog | Snapshot/Manifest/Index des Motors → `catalog.json` für die GUI |
| Frontend | **Flutter-Desktop** (Windows + Linux), entschieden als D4 – kein Web |

Details: `docs/architektur.md` · `docs/plan.md` (S0–S6) ·
`docs/entscheidungen.md` (ADR) · `docs/system-inventar.md` (Messwerte,
Fallstricke) · `docs/optionen.md` (alle geprüften Lösungswege) ·
**`docs/format.md`** (Repo-Format v1 – der Vertrag für den Motor) ·
**`docs/api.md`** (API-Vertrag v1, Entwurf – Felder, Endpunkte, Fehlercodes,
Mock-Daten).

## Aktueller Stand

- **Ticket #4 umgesetzt (23.12., GUI 0.4.0): Screen „Änderungen"** – baut auf #3
  auf, alles mit Mock-Daten.
  * `lib/models/diff.dart` (`ChangeKind` new/changed/deleted, `DiffEntry` mit
    **alt und neu getrennt**: `oldSizeBytes`/`newSizeBytes` +
    `oldModifiedAt`/`newModifiedAt` + `isText`, `Diff` mit `counts`,
    `entries`, `truncated`), `lib/models/diff_file.dart` (`DiffFileMode`
    text/binary, `DiffLineOp` Kontext/`-`/`+`, `DiffLine` mit alten/neuen
    Zeilennummern, `DiffFile`).
  * `lib/data/diff_source.dart` (`DiffRepository` → `assets/mock/diffs.json`),
    `lib/data/diff_file_source.dart` (`DiffFileRepository` →
    `assets/mock/diff_files.json`, Suchindex `path`, `null` = 404
    `PATH_NOT_FOUND`).
  * `lib/ui/change_screen.dart`: Zustände lädt/Fehler/leer/geladen,
    Quellen-Auswahl, Stand-Zeile (`from → to`), Filter
    (Alle/Neu/Geändert/Gelöscht), **drei Gruppen mit Anzahl** (Zahl aus
    `counts`, `?` wenn unbekannt), Zeile je Datei mit `alt:`/`neu:`
    (Größe + Datum, `—` wo der Stand fehlt) und Symbol.
  * **Vergleich erst auf Klick** (Dialog): lädt nur diese eine Datei über
    `DiffFileSource`; Textdateien zeigen Zeilen alt → neu mit Kontext
    (5 Zeilen), Zeilennummern und `-`/`+` (rot/grün), max. 200 Zeilen mit
    Hinweis „Gekürzt"; Binärdateien zeigen „Kein Textvergleich – Binärdatei"
    plus Größe/Datum; fehlender Vergleich → eigener Hinweis.
  * **Flüssig bei 500 Einträgen:** flache Liste aus Gruppen-Köpfen und
    Einträgen über `ListView.builder` (`SliverChildBuilderDelegate`), im Test
    mit 500 Einträgen bis zum letzten gescrollt.
  * `lib/util/status_colors.dart` um `addedColor`/`removedColor` erweitert
    (dark-fähig). `main.dart`: dritte Navigationsschiene „Änderungen",
    `appVersion = 0.4.0`; `pubspec.yaml` 0.4.0 + zwei neue Assets.
  * **Prüfstand 23.12.:** `flutter analyze` 0 Issues · `flutter test`
    **152 grün** (vorher 110) · neue Tests: `diff_test`,
    `diff_file_test`, `diff_source_test`, `diff_file_source_test`,
    `change_screen_test` (12 Fälle, davon 1 mit den echten Mock-Dateien), `home_shell_test` (+ Änderungen-Weg).
- **`docs/api.md` erweitert (23.12., Ticket #4):** Diff-Eintrag hat jetzt
  `old_size_bytes`/`new_size_bytes`/`old_modified_at`/`new_modified_at`/
  `is_text`; neuer Abschnitt „Datei-Vergleich (nur auf Klick)" mit
  `GET /snapshots/{id}/diff/file?path=…&against=…&context=5` (Vorgabe 5
  Zeilen Kontext, max. 200 Zeilen, `mode: text|binary`, `lines` mit `op`,
  `old_line`, `new_line`); `GET /snapshots/{id}/diff` von „später" auf
  **MVP**; Fehlercode `404 PATH_NOT_FOUND`; Mock-Dateien `diffs.json` und
  `diff_files.json` in der Tabelle.
- **D5 entschieden (23.12.2026, Ticket #2): eigenes Chunk-Format statt
  restic/kopia.** Spezifikation liegt vor: **`docs/format.md`** v1 (feste
  1-MiB-Blöcke, SHA-256 über Originalbytes, Dedupe, `zlib`, Pack-Dateien max.
  1 GiB, SQLite-Index, Snapshots/Manifeste als JSON, `enc`/`chunking`
  reserviert). Sprache: **Python 3.12 im `.venv`, nur Standardbibliothek** –
  keine Installation im System, keine Pakete. Tests mit `unittest`
  (`python -m unittest discover`), **nicht** `pytest`.
- **Gemessen (23.12.):** SHA-256 ≈ 1 786 MB/s (2 TB ≈ 20 min); Flaschenhals ist
  die HDD (~100–150 MB/s), nicht die Sprache. `python3 -m venv` funktioniert in
  WSL, `.venv/` ist bereits in `.gitignore`. Windows hat Python 3.9.13 **als
  Store-App** (pip 23.0.1 vorhanden, 3.9 ist seit 10/2025 ohne Updates).
- Projektbasis steht: `README.md`, `.gitignore`, `docs/*` (Plan, Optionen,
  Systeminventar, Architektur, Entscheidungen, Roadmap, Ticket-Prompt,
  **Startprompt Flutter** (Ticket #1) und **Startprompt Harddisk** (E:/SMART)).
- **`docs/api.md` liegt als Entwurf** – API-Vertrag v1, motor-neutral: Objekte,
  Endpunkte, Fehlercodes, Mock-Daten. Bewusst **nicht** entschieden: Port,
  Authentifizierung, Agent-vs.-direkter-Motor.
- **Ticket #1 fertig und abgeschlossen (23.12., Issue #1 CLOSED, Commit
  `cf7c3d8`):** `app/` ist ein
  Flutter-Projekt (0.1.0, Linux + Windows) mit Start-Screen „Backup-Ziel
  wählen" auf Mock-Daten – keine Fremdpakete. `flutter analyze`: 0 Issues,
  `flutter test`: 36 grün, `flutter build linux --debug` erfolgreich.
- **GUI-Aufbau (Ticket #1):** `lib/models/target.dart` (Target + `TargetStatus`,
  alle Felder aus `docs/api.md`), `lib/data/target_source.dart`
  (`TargetSource`-Schnittstelle + Mock-Repository), `lib/data/selection_store.dart`
  (`SelectionSink` + JSON-Datei, atomar geschrieben), `lib/ui/target_screen.dart`
  (Zustände lädt/Fehler/leer/geladen), `lib/util/format.dart`.
- **Auswahl-Ablage (eigene JSON-Datei, keine DB, kein `shared_preferences`):**
  Linux `~/.config/easy_backup/selection.json`, Windows
  `%APPDATA%\easy_backup\selection.json`, Inhalt `{"target_id":…,"saved_at":…}`.
  Im selben Ordner liegen `sources.json` (Quellen + Zuordnung, #3) und
  `settings.json` (Erscheinungsbild, #9).
- **Dark Mode (23.12., GUI 0.3.0, Issue #9 CLOSED, Commit `fee458f`):** Die App
  startet **dunkel**
  (`darkTheme` + `themeMode`, bewusst **kein** `system`-Modus). Umschalter
  unten in der Navigationsschiene (Mond/Sonne, Tooltip „Hell umschalten" /
  „Dunkel umschalten"); die Wahl liegt in `settings.json`
  (`SettingsStore`, Bauart wie `selection.json`, kaputte Datei → Standard
  dunkel, kein Absturz). Feste Farben sind dark-fähig gemacht:
  `lib/util/status_colors.dart` (`warningColor`/`okColor` wählen je
  Helligkeit `amber.shade400`/`green.shade400` statt `…900`/`…700`).
  Prüfstand: `flutter analyze` 0 Issues · `flutter test` **110 grün** ·
  Linux-Debug-Build erfolgreich und gestartet.
- **Ticket #3 fertig und abgeschlossen (23.12., GUI 0.2.0, Issue #3 CLOSED,
  Commit `e33e283`):** Screen „Quellen" mit Anlegen, Ziel-Zuordnung und
  Status-Karte.
  * `lib/models/source.dart` (`Source`, `SourceKind` local/remote, `toJson`,
    `suggestId` aus dem Pfad), `lib/models/job.dart` (`Job`, `JobMode`,
    `JobState`, `JobResult`), `lib/models/source_status.dart`
    (`SourceStatus.fromJobs` = neuester Job je Quelle).
  * `lib/data/source_source.dart`, `job_source.dart` (Mock-Loader, Muster wie
    `target_source.dart`), `source_store.dart` (`sources.json` im
    Config-Verzeichnis, atomar), `folder_picker.dart`, `config_dir.dart`
    (Ortslogik, jetzt auch von `SelectionStore` genutzt).
  * `lib/ui/source_screen.dart`: Zustände lädt/Fehler/leer/geladen, Status-Karte
    (letzter Snapshot, +neu/geändert/−gelöscht, Dauer, Bytes), Warnung bei
    „nicht zugeordnet", „Trockenlauf"/„Sichern" **deaktiviert** mit Tooltip
    „Motor noch nicht angebunden", Dialog mit Ordner-Dialog **oder** Pfad,
    doppelte Pfade werden abgelehnt.
  * `main.dart`: `HomeShell` mit **Navigationsschiene „Ziele · Quellen"**
    (`IndexedStack`, beide Screens bleiben geladen).
  * **Erstes Fremdpaket im Projekt:** `file_selector ^1.1.0` (offiziell von
    flutter.dev, Windows + Linux nativ, kein `zenity`) – Entscheidung des
    Nutzers am 23.12. Mock-Daten: `app/assets/mock/sources.json` (3 Quellen,
    `wsl-home` ohne Ziel) und `jobs.json` (1 Sicherung `done`, 1 Trockenlauf
    `done`, 1 Lauf `failed` mit `TARGET_FULL`).
  * **Prüfstand 23.12.:** `flutter analyze` 0 Issues · `flutter test` **94
    grün** · `flutter build linux --debug` erfolgreich.
- **Mock-Daten:** `targets.json` (`budisc`, `tera-t2`), **`sources.json`**
  (3 Quellen), **`jobs.json`** (3 Läufe), **`diffs.json`** (Änderungen für
  `k-backup` – `truncated: true`, und `k-ai-hq`) und **`diff_files.json`**
  (7 Datei-Vergleiche, Suche über `path`) – alle im Aufbau identisch zu den
  Live-Antworten aus `docs/api.md`. Es fehlt nur noch `health.json`.
- `agent/` ist weiterhin nicht angelegt und erst nach D5/D6 nötig.
- **Remote existiert**: `origin` = `fl-tech-design/easy-backup`, **public**.
- **Kein Repository auf `E:`** – Volume leer, byte-identisch seit dem
  Quickformat 13:38.
- **Für 24.12. 00:00 ist ein Vollformat von `E:` eingeplant**
  (Task `FormatE_Voll`, `C:\Users\hansp\format-e.bat`). Am 23.12. 17:09
  verifiziert: „Bereit", aktiviert, **nur interaktiv**, `hansp` an der Konsole
  angemeldet, Standby aus → **Repo-Init erst danach**, sonst löscht das
  Format das Repo.
- Offen (Nummern = Fragen in `docs/entscheidungen.md`): **D6** – wie die Daten
  zum Ziel kommen **und wo der Motor läuft** (Transport); D7 (Umfang der
  Quellen), D9 (Retention), D10 (was nicht gesichert wird), D11 (mehrere Geräte,
  #8). Entschieden: **D4** (Flutter, kein Web), **D5** (eigenes Chunk-Format),
  D1–D3, D8.

## Bekannte Probleme / offene Punkte

1. **Vollformat `E:` blieb hängen** (23.12.): 109,95 GB (5,4 %) geschrieben, dann
   dauerhaft 0 B/s (Prozess-I/O-Zähler konstant, `DiskWriteBytesPerSec = 0`,
   keine neuen Disk-Events). Abgebrochen, Neustart, **Quickformat erfolgreich**.
   Ursache ungeklärt: Platte, SATA-Pfad oder Windows-I/O.
2. **Seagate ST4000DM000:** 6107 UDMA-CRC (kumuliert, seit der Hardware-Prüfung
   konstant), Rohwert Attribut 1 steigt bei Zugriffen. Strom wurde auf den
   zweiten Netzteil-Kanal umgelegt, Stecker kontrolliert. Beobachten.
3. **785-GiB-Partition ohne Buchstaben** auf der Seagate (`Index 4`) – vor dem
   Aufräumen einmal einsehen (Buchstabe zuweisen, Inhalt prüfen).
4. **`K:`/`L:` sind FAT32** → keine Dateien > 4 GB, keine ACLs, keine langen
   Pfade. Nur als Quelle nutzen.
5. **SOUNDSTATION-PowerShell hängt** bei `Get-PhysicalDisk`, `Get-Service` (bei
   STOP_PENDING), `Format-Volume`, `Get-ScheduledTask`. Ersatzbefehle in
   `docs/system-inventar.md` → „Hängende Aufrufe".
6. `schtasks /change` verlangt das Windows-Passwort → Task mit `/create /f`
   überschreiben (interaktiv, `/it`).

## Sicherheit

- SSH auf SOUNDSTATION: **nur Publickey**, `PasswordAuthentication`,
  `KbdInteractiveAuthentication`, `ChallengeResponseAuthentication` = `no`.
- Repo ist **public** → keine Passwörter, Tokens, Schlüssel committen
  (`.gitignore` schützt `.env`, `*.key`, `*.pem`).
- Backup-Repository wird **verschlüsselt**; das Passwort liegt in KeePassXC und
  wird nie im Repo oder in Chat-Ausgaben festgehalten.
- Änderungen an SOUNDSTATION werden mit Rückbaubefehl in
  `/home/tohan/backups/soundstation-aenderungen.md` dokumentiert (nicht im Repo).

## Arbeitsweise (aus dem Ticket-Prompt)

- **Niemals raten** – bei Unklarheit Buttons mit 2–5 Optionen und
  „(empfohlen)"-Tag.
- Erst **read-only Bericht**, dann Act-Mode.
- **Keine** Änderungen, Installationen, Löschungen, Commits oder Pushes ohne
  ausdrückliche Freigabe per Button.
- Versionierung je Arbeitsschritt dem Umfang anpassen und bestätigen lassen.
- Dieses `PROJECT.md` nach relevanten Änderungen aktualisieren.

## Übergabe an den nächsten Chat (Stand 23.12., 21:30)

**Zustand:** GUI steht mit vier Screens-Ständen (Ziele #1, Quellen #3,
Änderungen #4, Dark Mode #9), alles mit Mock-Daten, **kein Motor**, **kein
Repo auf `E:`**. `main` == `origin/main`, Arbeitsverzeichnis sauber.

**Loslegen im neuen Chat:**
```bash
cd /home/tohan/project_easy_backup/app
flutter analyze            # muss 0 Issues sein
flutter test               # muss 152 Tests grün sein
flutter build linux --debug
./build/linux/x64/debug/bundle/app   # startet über WSLg auf dem Windows-Desktop
```
- Log beim Start: `> /tmp/easy_backup_app.log 2>&1`; WSLg zeigt
  `libEGL`/`MESA`/`ZINK`-Warnungen – **normal**, kein Fehler.
- Prozess beenden: `pkill -f 'bundle/app'` (Fenster zumachen geht auch).
- Daten der App: `~/.config/easy_backup/` → `selection.json` (Ziel, #1),
  `sources.json` (Quellen + Zuordnung, #3), `settings.json`
  (dunkel/hell, #9). Auf Windows `%APPDATA%\easy_backup\`.
  Löschen dieser Dateien setzt die App auf die Mock-Daten zurück.
- **Test-Fallstrick:** In Widget-Tests **kein** `pumpAndSettle`, wenn echte
  Dateien/Assets geladen werden (Fake-Async wird nie fertig) → `pump()`.
  `EasyBackupApp` nimmt dafür ein `SettingsSink` entgegen; `SourceScreen`
  nimmt alle Quellen (`SourceSource`, `JobSource`, `TargetSource`,
  `SourceSink`, `FolderPicker`) als Parameter.
- Einziges Fremdpaket: `file_selector ^1.1.0` (nur für den Ordner-Dialog,
  hinter `FolderPicker` gekapselt).

**Als Nächstes sinnvoll:** **#6** (grafische Diff-Ansicht, GitHub-Stil) – baut
direkt auf dem Klick-Vergleich aus #4 auf. Alternative
ohne Hardware: **Etappe 1 des Motors** (`agent/`, nach `docs/format.md`,
Python 3.12 im `.venv`, nur Standardbibliothek, Tests mit `unittest`).

**Nicht anfassen, bevor #7 durch ist:** `E:` bleibt leer bis nach dem
Vollformat (24.12. 00:00) und der Freigabe aus #7 – sonst löscht das Format
ein eventuell angelegtes Repo.

## Backlog (GitHub Issues)

**Stand 23.12. 21:35: neun Issues – #1, #2, #3, #4 und #9 CLOSED; #5–#8 offen.**

| # | Titel | Art | Abhängigkeit |
|---|---|---|---|
| **1** | Flutter-App: Gerüst + Start-Screen „Backup-Ziel wählen" (Mock) | Code | keine – **Einstieg**, fertig 23.12. (CLOSED) |
| **3** | Flutter-App: Backup-Ordner (Quelle) wählen + Status (Mock) | Code | #1 – **fertig 23.12.** (GUI 0.2.0, Commit `e33e283`, CLOSED) |
| **4** | Flutter-App: Änderungen anzeigen (alt → neu) je Datei | Code | #3 – **umgesetzt 23.12.** (GUI 0.4.0, Commit `ca5a1f7`, CLOSED) |
| **2** | Motor wählen: restic / kopia / eigenes Verfahren (D5) | Entscheidung | keine – **fertig 23.12.: eigenes Chunk-Format** (Commit `22c1c77`, CLOSED) |
| **5** | Erstes echtes Backup auf `E:` (Repo anlegen + Snapshot) – **eigenes Format**, kein `restic init` | Code/System | #7 + #2 |
| **7** | Harddisk `E:` nach dem Vollformat prüfen und freigeben | Hardware | Nachtlauf 24.12. 00:00 |
| **6** | Flutter-App: grafische Diff-Ansicht (GitHub-Stil) | Code, Prio 2 | #4 |
| **8** | Konzept: mehrere Geräte auf denselben Stand (D11) | Konzept | nach #2 |
| **9** | GUI: Dark Mode (Standard dunkel, umschaltbar auf hell) | Code | nach #1/#3 – **fertig 23.12.** (GUI 0.3.0, Commit `fee458f`, CLOSED) |

**Sofort startbar (ohne Hardware):** Etappe 1 des Motors (`agent/`, nach
`docs/format.md`), #6, #8.
**Erst nach 24.12. 00:00:** #7, danach #5.

**Noch kein Issue (bewusst klein, gehört in den Harddisk-Chat):**

- 785-GiB-Partition der Seagate (`Index 4`) einsehen
- Vollformat-Ursache eingrenzen (SATA-Tausch, Lauf mit Logging)
