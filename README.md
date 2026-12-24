# Easy Backup

Lokales Backup-System für **Windows 10 (SOUNDSTATION)** und **Linux (WSL,
renderstation)** – sinngemäß „GitHub für die eigenen Dateien": Änderungen sehen,
einzelne Punkte sichern, später wiederherstellen. **Kein** stilles
Auto-Backup: gesichert wird, was bewusst ausgelöst wird.

| | |
|---|---|
| Arbeitstitel | **Easy Backup** |
| Stand | 2026-12-24, 11:30 (Motor **0.4.0** mit `catalog` + `diff-file`, GUI **0.8.0** mit Status, Änderungen und Datei-Vergleich aus dem echten Repo; **`E:` vollformatiert und freigegeben**, #7 CLOSED) |
| Remote-Repo | **fl-tech-design/easy-backup** (public, `origin/main`) |
| Status | Motor 0.4.0: eigenes Chunk-Format + SSH/SFTP mit Delta-Push + Katalog + Datei-Vergleich, 58 Tests grün · GUI 0.8.0: Ziel → Quellen → Änderungen, alles aus dem echten Repo · **Tickets und Status nur in GitHub** (`gh issue list -R fl-tech-design/easy-backup --state all`) · Chronologie: `docs/historie.md` · **nächster Schritt: Repo `E:\Backup 01` neu anlegen** |

## Warum ein eigenes Projekt

- Die VM `Xebian1_02` fällt weg (CPU zu schwach, Ressourcenverschwendung).
- Die alten Backup-Platten `K:` / `L:` sind **FAT32** → 4-GB-Grenze pro Datei,
  keine Rechte, keine langen Pfade.
- Zielvolume `E:` (`BUDISC`, **NTFS**, 1,82 TiB frei) ist seit **24.12.2026
  vollformatiert, leer und freigegeben** (Ticket #7; vorher nur Quickformat vom 23.12.).
- Frühere Automatik-Tools (AirSync u. a.) haben sich im Alltag nicht bewährt –
  gewünscht ist ein nachvollziehbares, punktuelles Vorgehen.

## Ist-Zustand (gemessen 2026-12-23)

| | |
|---|---|
| Ziel | `E:` `BUDISC` NTFS, 1,82 TiB frei (SOUNDSTATION, WD Red 2 TB) |
| Quellen | `K:` „4 TERA T1" 2 TB FAT32 · `L:` „4 TERA T2" 957 GB FAT32 |
| Transport | SSH/SFTP zu SOUNDSTATION, key-only (`~/.ssh/id_ed25519_win11`) |
| Toolchain | Flutter 3.47.9 · Dart 3.13.7 · Python 3.12.3 (WSL) / 3.9.13 (Win) · Node 26 · Rust 1.99 · Git |
| Fehlt auf Windows | `rsync`, `restic`, `kopia`, `node` |
| Vorhanden auf Windows | Git 2.39 (`ssh.exe`, `git.exe`), PowerShell 5.1, `robocopy`, `sshd` |

## Struktur

```
project_easy_backup/
├── README.md            # dieses Dokument
├── PROJECT.md           # Projektgedächtnis (Einstiegspunkt für neue Chats)
├── .gitignore
└── docs/
    ├── plan.md         # konkreter Umsetzungsplan S0–S6
    ├── format.md       # Repo-Format v1 (Chunk-Store) – Vertrag für den Motor
    ├── api.md          # API-Vertrag v1 (Felder, Endpunkte, Fehlercodes, Mock)
    ├── ticket-prompt.txt   # Arbeitsregeln/Ticket-Vorlage für dieses Repo
    ├── startprompt.md      # Startprompt Flutter-Chat (Ticket #1)
    ├── startprompt-harddisk.md  # Startprompt Hardware-Chat (E:, SMART)
    ├── optionen.md      # Auflistung aller Lösungswege (A–D) + Bewertung
    ├── system-inventar.md  # gemessene Fakten beider Systeme
    ├── architektur.md   # geplanter Aufbau, Datenfluss, Sicherheitsmodell
    ├── entscheidungen.md   # ADR-Liste D1–D11: entschieden / offen
    ├── roadmap.md       # Meilensteine M0–M6
    └── historie.md      # Ticket-Chronologie, Messwerte, Abnahmen (aus PROJECT.md ausgelagert)
```

Der Code-Ordner `app/` (Flutter, GUI) steht seit **Ticket #1** – D4 ist
entschieden: **Flutter, keine Web-GUI**. Der Motor entsteht in `agent/`
(Python 3.12 im `.venv`, nur Standardbibliothek) nach `docs/format.md`.

## Nächste Schritte

1. **Repo auf `E:` neu aufbauen** – `E:\Backup 01` wurde durch das Vollformat
   am 24.12. gelöscht; Motor 0.4.0 steht, Platte ist freigegeben (#7 CLOSED).
2. Quellen (#3) und Änderungen (#4) in der App – mit Mock-Daten.
3. Sync mehrerer Geräte – **Konzept liegt vor** (D11 entschieden, #8), der Code
   fehlt noch; grafische Diff-Ansicht im GUI (#6, fertig in 0.6.0).

## Verwandte Dokumente (außerhalb des Repos)

- `/home/tohan/backups/soundstation-aenderungen.md` – alle Änderungen an
  SOUNDSTATION samt Rückgängig-Befehlen (Autostart, Dienste, Defender, SSH,
  Format/Quickformat von `E:`, Cache-Bereinigung).
