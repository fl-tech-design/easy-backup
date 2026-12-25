# Project Brain – Easy Backup

> **Einstiegspunkt für neue Chats.** Kurz und aktuell, **ohne Ticketspiegel**.
> Tickets, Status und Verlauf stehen auf **Gitea**:
> `gitea-issue list easy-backup` · Board: `gitea-issue board easy-backup`.
> Chronologie, Messwerte und Abnahmen: **`docs/historie.md`**.
> **Pflegeregel:** Diese Datei wird nur bei **technischen** Änderungen aktualisiert
> (Stand, Versionen, Systeme, Fallstricke, Probleme). Tickets nur als Nummer + Status,
> Details in Gitea. Stand: **2026-12-25**.

## Was ist das

Lokales Backup-System zwischen **Windows 10 (SOUNDSTATION)** und **Linux (WSL,
renderstation)** – sinngemäß „GitHub für die eigenen Dateien": Snapshots erzeugen,
sehen was sich geändert hat, einzelne Punkte sichern und zurückholen, gleiche
Bedienung auf beiden Systemen. Bewusst **nicht**: stilles Auto-Backup (D3),
Cloud/Internet-Transport, VM-Knoten, Windows-Dienste – gesichert wird nur, was
ausgelöst wird. Überblick/Einstieg: `README.md`.

## Systeme (verifiziert 2026-12-23)

| System | Rolle | Fakten |
|---|---|---|
| **SOUNDSTATION** | Ziel / Repo-Host | Windows 10 Pro 19045, `192.168.1.25`, User `hansp` (Admin) |
| **renderstation** | Client / Entwicklung | WSL Ubuntu, User `tohan` |

- **Zugang SOUNDSTATION:** nur `ssh aihq01-server-host` (Key `~/.ssh/id_ed25519_win11`),
  key-only; `ssh hansp@192.168.1.25` funktioniert **nicht**.
- **SSH-Session zum Windows-Rechner nicht offen lassen** – solange sie läuft, landen
  alle Agenten-Befehle dort.
- **SMB** ist zu: `LanmanServer` läuft, aber nur Default-Shares (`C$ E$ K$ L$ ADMIN$ IPC$`),
  Netzwerkprofil **Public** → eingehende Freigaben blockiert; Port 445 nicht erreichbar,
  Firewall in allen Profilen aktiv, kein CIFS in WSL; ICMP blockiert.
- **Toolchain:** Flutter 3.47.9 · Dart 3.13.7 · Python 3.12.3 (WSL) / 3.9.13 (Win) ·
  Node 26.13 · Rust 1.99 · Git 2.43 (WSL) / 2.39 (Win) · `gh` 2.107
- **Auf Windows fehlt:** `rsync`, `restic`, `kopia`, `node` – vorhanden: Git 2.39
  (`ssh.exe`), PowerShell 5.1, `robocopy`, `sshd`.

## Laufwerke

| LW | Name | FS | Größe | Rolle |
|---|---|---|---|---|
| `E:` | **BUDISC** | **NTFS** | 2 TB, **1,82 TiB frei** | **Backup-Ziel** (WD Red WD20EFRX) |
| `K:` | 4 TERA T1 | FAT32 | 2 TB | Quelle: `BACKUP`, `BU-Data`, `ai-hq`, `homeBACKUP_RSYNC` |
| `L:` | 4 TERA T2 | FAT32 | 891 GiB | Quelle: `Videos` |
| `C:` | – | NTFS | 931 GB | System + Audio (Ableton, NI, VST3) |

- **`E:`** ist seit **24.12. 05:14:10 vollformatiert** (#7 CLOSED); SMART
  **5/197/198/199 = 0**, 20 909 h, 29 °C, PredictFailure False. Seit **24.12. 16:02**
  liegt wieder ein Repo darauf: **`E:\Backup 01`** (1 Snapshot `Conan`, 2 Packs,
  1,1 GB, 1,80 TiB frei).
- **`K:`/`L:`** liegen auf **einer** Seagate ST4000DM000 (30 741 h): kumuliert
  **6107 UDMA-CRC** (aktuell konstant), `Load_Cycle_Count` 158 721, dazu eine
  **785-GiB-Partition ohne Laufwerksbuchstaben** (`Index 4`, noch nicht eingesehen).
- **`K:`/`L:` sind FAT32** → keine Dateien > 4 GB, keine ACLs, keine langen Pfade:
  nur als Quelle nutzen. FAT32-`mtime` ist unzuverlässig – Hashes entscheiden.

## Versionen (getrennt!)

| Komponente | Version | Ort |
|---|---|---|
| **Agent** (Backend/CLI) | **0.6.0** | `agent/VERSION` + Konstante in `agent/main.py` |
| **Repo-Format** | **1** | `format_version` in `repo.json` – Spezifikation `docs/format.md` |
| **GUI** (Flutter) | **0.11.0** | `app/pubspec.yaml` + `appVersion` in `app/lib/main.dart` |

Regel: **Jede Änderung an einer Komponente = eigener Versions-Bump**, nie dieselbe
Nummer für Agent und GUI. Bump wird vor dem Build per Button bestätigt.

## Architektur in fünf Zeilen (D5 entschieden, D6 entschieden, D11 entschieden)

- **Motor** `agent/` (Python 3.12 im `.venv`, **nur Standardbibliothek**): eigenes
  Chunk-Format v1 nach `docs/format.md` – 1-MiB-Blöcke, SHA-256, Dedupe, `zlib`,
  Packs (max. 1 GiB), SQLite-Index, Snapshots/Manifeste als JSON.
- **Transport** (D6): SSH/SFTP über System-OpenSSH – Repo lokal aufbauen, dann
  `sftp`-Push nach `host:/E:/<Zielordner>`; Delta-Push über Größenvergleich.
- **Repo:** `E:\Backup 01` auf SOUNDSTATION (`format_version: 1`, `enc: none` reserviert).
- **Katalog:** `catalog`-Befehl liest nur `snapshots/` + `manifests/` (schreibt nichts);
  die GUI ruft ihn als Unterprozess mit `--json`.
- **GUI** `app/`: Flutter-Desktop für Windows + Linux (D4), **keine** Web-GUI.

Doku: `docs/architektur.md` · `docs/plan.md` (S0–S6) · `docs/entscheidungen.md` (ADR) ·
`docs/format.md` (Repo-Format v1) · `docs/api.md` (API-Vertrag v1) ·
`docs/system-inventar.md` (Messwerte, Fallstricke) · `docs/optionen.md` ·
`docs/roadmap.md` · **`docs/historie.md`** (Ticket-Chronologie, 1:1 ausgelagert).

## Aktueller Stand (was jetzt gilt)

- **Motor 0.6.0** (`agent/`): `init`, `backup`, `diff`, `diff-file`, `catalog`,
  `restore`, `verify`, `push`, `index`, `targets`, `setup` – **83 `unittest`-Tests grün**.
- **Transport:** SSH/SFTP (D6) mit **Delta-Push** (Motor 0.2.0, #10 Schritt 3).
- **GUI 0.11.0:** Screens **Quellen · Ziele · Änderungen** (Quellen zuoberst,
  dort startet die App); echte Repo-Daten statt Mock (#11 CLOSED),
  Datei-Vergleich auf Klick (#15 CLOSED), Dark Mode (#9), **Quelle entfernen**
  mit Rückfrage, kein Rechner-Feld mehr im Dialog; **Ziele kommen vom Ziel**
  (Motor-Befehl `targets`, Scan per `wmic`, FAT32 = `readonly`); **die Platte
  kommt aus dem zugeordneten Ziel** (kein festes `E:` mehr – `remoteTargetFor`),
  Sichern ohne/ mit untauglichem Ziel wird mit Klartext abgelehnt; Karte
  **„Backup-Name"** statt „Zielordner/SSH-Ziel" (speichert automatisch);
  **Assistent „Server einrichten"** (Motor `setup`: Schlüssel erzeugen, am Ziel
  hinterlegen, `~/.ssh/config`); 209 Tests grün.
- **Repo steht wieder (24.12. 16:02):** aktives Repo ist **`~/.config/easy_backup/repo`**
  (App-Standard) – 2609 Blöcke, 2 Packs, 1 Snapshot `complete`, `verify` OK –
  per `sftp` nach **`E:\Backup 01`** gepusht (7 Dateien, 1,02 GiB, 5 min).
  Staging-Repo `/home/tohan/easy-backup-repo` bleibt für Tests.
- **Quellen (24.12.):** `home_main/Bibliothek` (44 GB, 8113 Dateien) und
  `home_main/Bilder/Conan` (22 MB, Snapshot `complete`), Ziel `budisc`.
- **Größtes offenes Problem (#25):** der Lauf über **Bibliothek** bricht nach dem
  ersten Pack ab (15:47, `packs/0001.pack` = 1 GiB, 2578 Blöcke) – danach kein
  Snapshot, kein Manifest, keine `jobs.jsonl`-Zeile. Die 2578 Blöcke hängen an
  keinem Snapshot (Waisen, schon mit nach `E:` gepusht). Der Motor schreibt bei
  Fehler keinen `failed`-Snapshot, die Ursache ist daher offen. Über `/mnt/d` (9p)
  läuft es ~1 GiB je 6 min.
- **Altlasten entfernt (24.12.):** Task `FormatE_Voll` und `C:\Users\hansp\format-e.bat`
  sind gelöscht; dokumentiert in `/home/tohan/backups/soundstation-aenderungen.md`.
- **Abschluss 24.12.2026 (Nutzer: „die App sieht gar nicht schlecht aus"):**
  **#22** (Ziele-Scan/Auto-Speichern) und **#23** (Assistent, Laufwerk aus dem
  Ziel, Backup-Name) sind **CLOSED**; **#34** ist vorgemerkt (weiteres Gerät
  im Heimnetz als Backup-Server testen – die App ist dafür schon gebaut).
  Bewusst offen: Status-Texte „nur lesbar"/„kein Repository", der deaktivierte
  „Trockenlauf"-Knopf, der Name „Agent" für den Motor.
- `main == origin/main`, Arbeitsbaum sauber.

## Fallstricke (sonst scheitert es)

- **SOUNDSTATION-PowerShell hängt** bei `Get-PhysicalDisk`, `Get-Service` (bei
  STOP_PENDING), `Format-Volume`, `Get-ScheduledTask` → stattdessen `tasklist`,
  `sc.exe query`, `wmic`, `fsutil`, `schtasks /query`; PowerShell-Ausgaben mit
  `-OutputFormat Text` in eine Datei umleiten (`docs/system-inventar.md` → „Hängende Aufrufe").
- **Windows-OpenSSH:** Admin-Konten brauchen `C:\ProgramData\ssh\administrators_authorized_keys`,
  ACL nur für `*S-1-5-32-544` und `*S-1-5-18` (deutsches Windows: SIDs statt Namen).
- `schtasks /change` verlangt das Windows-Passwort → Task mit `/create /f` überschreiben (interaktiv, `/it`).
- **Laufwerke am Ziel** (`targets`-Befehl) kommen über
  `wmic logicaldisk get caption,volumename,filesystem,size,freespace,drivetype /format:csv`
  (CSV mit Kopfzeile, Zeilenenden `\r\r\n`); nur `DriveType` 3 = lokale Platte.
  Repo-Erkennung je Laufwerk: `cmd /c if exist "<LW>\<Zielordner>\repo.json"`.
- **Tests:** `python3 -m unittest discover -s tests -t .` (**kein** `pytest`, **kein** `paramiko`);
  in Widget-Tests **kein** `pumpAndSettle`, wenn echte Dateien/Assets geladen werden → `pump()`.
- Einziges Fremdpaket der App: `file_selector ^1.1.0` (nur Ordner-Dialog, hinter `FolderPicker`).

## Offene Entscheidungen

**D7** Umfang der Quellen · **D9** Retention · **D10** was nicht gesichert wird ·
**Frage 4 aus #8** (Mobilgeräte) · **Verschlüsselung** (`enc: none` reserviert,
Ticket #32). Entschieden: **D1–D6, D8, D11** – Details in `docs/entscheidungen.md`.

## Nächste Schritte (Reihenfolge = Ticketnummer, 24.12. neu geordnet)

1. **#25** Bibliothek-Abbruch nach 1 GiB: Ursache finden (stderr mitschneiden),
   beheben, Waisen aufräumen.
2. **#26** `home_main` auf `E:` sichern (erster großer Lauf; mehrere Stunden).
3. **#27** Restore vom Ziel beweisen · **#28** Kompressionsquote messen.
4. **#29** Vorschau/Datamanager · **#30** Bildvergleich · **#31** Manifest als Block.
5. **#32** Verschlüsselungskonzept · **#33** Offline-Kopie · **#34** zweites Gerät.
6. **#35** Konzept 3D-Vergleich · **D11-Sync-Code** (Drei-Wege-Vergleich +
   Konfliktkopie) – Ticket noch nicht angelegt · **D7/D10** (Umfang/Ausnahmen von
   `home_main`, `.rsync_exclude_backup`) vor dem großen Lauf klären.

## Tickets

Tickets, Status und Diskussion stehen auf **Gitea** (fl-tech-design/easy-backup):
`gitea-issue list easy-backup` · `gitea-issue show easy-backup <nr>` ·
Board `gitea-issue board easy-backup` (ToDo / In Arbeit / Erledigt) ·
Web `http://192.168.1.25:3000/fl-tech-design/easy-backup/issues/<nr>`.
GitHub ist nur noch Zweitkopie – kein `gh issue` mehr benutzen.
Hier stehen **keine** Tickettexte und keine Backlog-Tabelle.

**Reihenfolge = Abarbeitungsreihenfolge:** die **tiefste offene Nummer** ist das
nächste Ticket (**#25 → #35**, Stand 24.12.2026). Am 24.12. wurden die alten
Issues (#10, #12–#14, #16–#20, #24) mit Verweis geschlossen und durch kurze,
neu nummerierte ersetzt; die Langfassungen bleiben dort lesbar.

## Arbeitsregeln

- **Niemals raten** – bei Unklarheit Buttons mit 2–5 Optionen und „(empfohlen)"-Tag
  (vorher `sag approval_required`).
- Erst **read-only Bericht**, dann Act-Mode.
- **Keine** Änderungen, Installationen, Löschungen, Commits oder Pushes ohne
  ausdrückliche Freigabe per Button.
- **Jede Änderung an einer Komponente = eigener Versions-Bump**, vor dem Build per
  Button bestätigt.
- Änderungen an SOUNDSTATION mit Rückbaubefehl in
  `/home/tohan/backups/soundstation-aenderungen.md` (nicht im Repo).
- Repo ist **public** → keine Passwörter, Tokens, Schlüssel committen; das
  Backup-Passwort liegt in KeePassXC.

## Loslegen

```bash
cd /home/tohan/project_easy_backup/agent
python3 -m unittest discover -s tests -t .        # 83 Tests, müssen grün sein
python3 main.py catalog --repo /home/tohan/easy-backup-repo
python3 main.py diff-file --repo /home/tohan/easy-backup-repo --snapshot <id> --path Notizen-1.txt

cd ../app
flutter analyze            # 0 Issues
flutter test               # 209 Tests, müssen grün sein
flutter build linux --debug
./build/linux/x64/debug/bundle/app > /tmp/easy_backup_app.log 2>&1   # WSLg, libEGL/MESA-Warnungen sind normal
pkill -f 'bundle/app'      # beenden
```

- **Echter Lauf:** `python3 agent/main.py backup --repo ~/.config/easy_backup/repo
  --source <quelle> --tag <tag> --remote 'aihq01-server-host:/E:/Backup 01'`, danach `verify`.
  (Das **aktive** Repo der App ist `~/.config/easy_backup/repo`; `/home/tohan/easy-backup-repo`
  ist nur noch das Staging-Repo für Tests.)
- **Daten der App** (`~/.config/easy_backup/`, Windows `%APPDATA%\easy_backup\`):
  `selection.json` (Ziel) · `sources.json` (Quellen + Zuordnung) · `settings.json`
  (dunkel/hell) · `engine.json` (Rechner, Zielordner, Repo-Pfad, Motor-Pfad).
  Diese Dateien löschen setzt die App auf die Mock-Daten zurück; eine **leere
  Liste** (`[]`) heißt dagegen „keine Einträge".
