# Lokales Backup-System – Auflistung der Möglichkeiten

Stand: 2026-12-23 · Ziel: kein „automatisches" Backup, sondern ein **GitHub-artiges,
lokales System mit GUI**: Änderungen sehen, Punkte einzeln sichern (push/pull),
Linux + Windows gleich aussehend.

## Ist-Zustand (gemessen)

| Baustein | Status |
|---|---|
| `E:` BUDISC, NTFS | **1,82 TiB frei** – Backup-Ziel |
| `K:` „4 TERA T1", FAT32 | 2 TB, 522 GB frei · `BACKUP`, `BU-Data`, `Videos`, `ai-hq`, `homeBACKUP_RSYNC` |
| `L:` „4 TERA T2", FAT32 | 957 GB, 254 GB frei · `Videos` |
| SSH auf SOUNDSTATION | `sshd` läuft, **key-only** (`~/.ssh/id_ed25519_win11`) |
| SMB auf SOUNDSTATION | `LanmanServer` RUNNING, nur Default-Shares (`C$ E$ K$ L$ ADMIN$ IPC$`), Netzprofil **Public** → eingehend blockiert |
| WSL `renderstation` | Flutter 3.47.9, Dart 3.13.7, Python 3.12.3, Node 26.13, Rust 1.99, Git 2.43 |
| Windows 10 (`hansp`) | Python 3.9.13, Git 2.39.1 (+`ssh.exe`), PowerShell 5.1, `robocopy` · **kein** `rsync`, `restic`, `kopia`, `node` |
| VM `Xebian1_02` | **entfällt** (Ressourcenverschwendung, CPU zu schwach) |

Technische Leitplanken: FAT32 auf K:/L: → **keine Dateien > 4 GB**, keine ACLs /
langen Pfade; NTFS auf E: ist unkritisch. Jeder Schreibzugriff von Linux auf
Windows braucht entweder SSH/SFTP oder eine SMB-Freigabe + Firewall-Regel.

## A) Fertige Self-Hosted-Systeme (sofort nutzbar, viel GUI gratis)

| Variante | Was es ist | GUI | Win+Linux | Aufwand | Bewertung |
|---|---|---|---|---|---|
| **Seafile** | Datei-Sync + **Versionierung pro Bibliothek**, Web-UI | Web | ✅ | Server (Linux/WSL) 1–2 h | kommt „GitHub-Gefühl" am nächsten, aber Server-Betrieb |
| **Nextcloud** | Web-UI, Versionierung, Clients | Web | ✅ | 2–4 h, PHP/DB | mächtig, aber schwer; für 2 Geräte überdimensioniert |
| **Syncthing** | dezentraler Sync | Web | ✅ | 15 min | **keine Historie** → kein Backup, nur Spiegel |
| **UrBackup** | Server + Client, Datei-/Image-Backup | Web | ✅ | 1 h | stark, aber stark „automatisch/geplant" |
| **Duplicati** | verschlüsselte Backup-Sets | Desktop | ✅ | 20 min | .NET, Projekt altert, Zuverlässigkeit gemischt |
| **Kopia** | Snapshots, Dedupe, Policies | Desktop + CLI | ✅ | 30 min | moderne Engine, GUI noch dünn |
| **restic + Backrest** | Snapshots, Dedupe, `diff`, Verify | Web (Backrest) | ✅ | 30 min | sehr robust, **single binary**, ideal als Motor |
| **Vorta** | GUI für Borg | Desktop | Linux stark | 20 min | Borg auf Windows nur über WSL |

## B) „Git-artig" mit Git selbst

- `git --bare init E:\repos\<name>.git`, Clients pushen per SSH
  (`C:\Program Files\Git\cmd\git.exe` + Windows-OpenSSH vorhanden).
- **Pro:** echtes `log`/`diff`/`checkout`, Branches, bekannte Bedienung.
- **Contra:** binäruntauglich (Repo wächst), langsam bei GB-Daten, kein Dedupe,
  keine Metadaten (Rechte/Zeit) für Linux-Dateien.
- **Fazit:** gut für Code/Konfiguration, **nicht** für Medien/Backups.

## C) Eigenbau (Flutter-GUI + Agent) – „unser GitHub"

| Variante | Aufbau | Aufwand | Risiko |
|---|---|---|---|
| **C1** | Flutter-Desktop-App (Win+Linux) ↔ REST-Agent in Python (FastAPI) auf SOUNDSTATION; Engine = `robocopy`/`restic` | 3–5 Tage | mittel |
| **C2** | Flutter-App + Go/Rust-Agent (klein, single binary) | 4–7 Tage | mittel–hoch |
| **C3** | Web-GUI (FastAPI + HTMX/React) statt Flutter → im Browser auf jedem Gerät | 2–4 Tage | niedrig |
| **C4** | Nur CLI/TUI (Python) | 1 Tag | niedrig |

Kernfunktionen, die es brauchen würde: Quelle/Ziel-Registry, **Scan → Liste der
Änderungen** (Hash-Vergleich), „Punkt sichern" (Commit), „zurückholen" (Restore),
Verlauf/Log, Konflikte/Drift anzeigen. Genau das liefert eine Snapshot-Engine
(restic/kopia) schon – die GUI wäre nur ein Frontend darauf.

## D) Eigenbau mit Block-Dedupe (entschieden – D5)

**Motor:** eigenes Chunk-Format nach `docs/format.md` – feste 1-MiB-Blöcke,
`SHA-256` je Block, Dedupe, `zlib`-Kompression, Pack-Dateien, SQLite-Index,
Snapshots/Manifeste als JSON. Python 3.12 im `.venv`, **nur Standardbibliothek**.
**Frontend:** Flutter-Desktop (entschieden – D4) liest Snapshot/Manifest/Index.
**Transport:** SSH/SFTP (schon gehärtet, key-only) – kein neuer Dienst, keine
Firewall-Änderung. Ort des Motors ist noch offen (**D6**).

Vorteile: kein Auto-Backup (Snapshots nur auf Klick), echte Historie/Diffs,
Linux+Windows mit demselben Code, **null Installationen**, Format und Bedienung
vollständig selbst beherrschbar.

Preis (bewusst akzeptiert): kein fertiges `check`/`restore` – diese Werkzeuge
entstehen in eigener Verantwortung, deshalb sind die Abnahmekriterien in
`docs/format.md` § 17 Pflicht. `restic` bleibt als **Referenz** dokumentiert,
falls der Eigenbau sich nicht bewährt.

## Offene Entscheidungen

1. ~~**Motor:** restic · Kopia · Seafile · reines Git · Eigenbau ohne Engine?~~
   → **entschieden (D5):** eigenes Chunk-Format, `docs/format.md`.
2. **Frontend zuerst:** Web-GUI zum Testen · direkt Flutter-App · CLI only?
   → Flutter ist entschieden (D4); offen ist nur, ob vorher eine CLI kommt.
3. **Transport:** SSH/SFTP (vorhanden) · SMB-Freigabe (Firewall-Änderung) · HTTP-Dienst?
4. **Umfang:** nur `K:`/`L:` konsolidieren · zusätzlich Linux-Home (`renderstation`) · beides?
5. **Aufbauort:** Repo auf `E:` · Konfig im Projektordner · eigenes Git-Repo?

## Rückgängig / Sicherheit

- Nichts hiervon ist bisher eingerichtet – reine Optionen.
- Bei SMB-Variante: Netzprofil Public → Freigabe braucht bewusste Firewall-Regel.
- `restic`/`kopia` schreiben nur in ihr Repo, berühren keine Systemdateien.
