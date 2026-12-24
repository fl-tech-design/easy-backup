# Easy Backup

Lokales Backup-System für **Windows 10 (SOUNDSTATION)** und **Linux (WSL,
renderstation)** – sinngemäß „GitHub für die eigenen Dateien": Änderungen sehen,
einzelne Punkte sichern, später wiederherstellen. **Kein** stilles
Auto-Backup: gesichert wird, was bewusst ausgelöst wird.

| | |
|---|---|
| Arbeitstitel | **Easy Backup** |
| Stand | 2026-12-24, 15:45 (Motor **0.6.0** mit `targets` + `setup` (SSH-Assistent), GUI **0.11.0** mit Quellen → Ziele → Änderungen aus dem echten Repo; **`E:` vollformatiert und freigegeben**, #7 CLOSED) |
| Remote-Repo | **fl-tech-design/easy-backup** (public, `origin/main`) |
| Status | Motor 0.6.0: eigenes Chunk-Format + SSH/SFTP mit Delta-Push + Katalog + Datei-Vergleich + Laufwerks-Scan (`targets`) + SSH-Assistent (`setup`), 83 Tests grün · GUI 0.11.0: Quellen → Ziele → Änderungen, alles aus dem echten Repo, Quelle entfernen mit Rückfrage, Ziele vom Ziel-Rechner, Platte aus dem gewaehlten Ziel, Backup-Name speichert automatisch, Server-Assistent · **Tickets und Status nur in GitHub** (`gh issue list -R fl-tech-design/easy-backup --state all`) · Chronologie: `docs/historie.md` · **nächster Schritt: Entscheidungen (D7/D10, Verschlüsselung #20), dann `home_main` vermessen und Repo `E:\Backup 01` neu anlegen** |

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
| Quellen | `K:` „4 TERA T1" 2 TB FAT32 · `L:` „4 TERA T2" 957 GB (892 GiB) FAT32 |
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
    ├── startprompt.md      # Startprompt Flutter-Chat (Ticket #1)
    ├── startprompt-harddisk.md  # Startprompt Hardware-Chat (E:, SMART)
    ├── optionen.md      # Auflistung aller Lösungswege (A–D) + Bewertung
    ├── system-inventar.md  # gemessene Fakten beider Systeme
    ├── architektur.md   # geplanter Aufbau, Datenfluss, Sicherheitsmodell
    ├── entscheidungen.md   # ADR-Liste D1–D11: entschieden / offen
    ├── roadmap.md       # Meilensteine M0–M6
    └── historie.md      # Ticket-Chronologie, Messwerte, Abnahmen (aus PROJECT.md ausgelagert)
```

Die Ticket-Vorlage mit den Arbeitsregeln liegt bewusst **nicht** im öffentlichen
Repo: lokale Kopie `/home/tohan/backups/easy-backup-ticket-prompt.txt`.
Projektübergreifendes Systemwissen: `~/system_clive/PROJECT.md` + `docs/system.md`.

Der Code-Ordner `app/` (Flutter, GUI) steht seit **Ticket #1** – D4 ist
entschieden: **Flutter, keine Web-GUI**. Der Motor entsteht in `agent/`
(Python 3.12 im `.venv`, nur Standardbibliothek) nach `docs/format.md`.

## Nächste Schritte

1. **Entscheidungen vor dem ersten großen Lauf:** D7/D10 (Umfang und Ausnahmen
   von `home_main`, siehe `.rsync_exclude_backup`) und Verschlüsselung
   (Ticket #20) – ohne diese Entscheidung liegen `.ssh/`, `.gnupg/`, `.pki/`
   unverschlüsselt auf `E:`.
2. **`home_main` vermessen** (Größe, Dateizahl, `diff`-Trockenlauf) – erster
   Schritt von #18 und #10 gemeinsam.
3. **Repo `E:\Backup 01` neu aufbauen** und ersten echten Snapshot schreiben
   (Motor 0.4.0, `E:` ist freigegeben, #7 CLOSED) → danach **#12**
   (Restore-Beweis) und **#10** (Kompressionsquote).
4. Unabhängig davon baubar: **#16** Bild-Vergleich, **#17** `--include` +
   Vorschau vor dem Sichern, **#13** Manifest-Block, **#14** Konzept
   3D-Vergleich.
5. Sync mehrerer Geräte – **Konzept liegt vor** (D11 entschieden, #8), der Code
   fehlt noch; die grafische Diff-Ansicht im GUI (#6) ist in 0.6.0 fertig.

## Verwandte Dokumente (außerhalb des Repos)

- `/home/tohan/backups/soundstation-aenderungen.md` – alle Änderungen an
  SOUNDSTATION samt Rückgängig-Befehlen (Autostart, Dienste, Defender, SSH,
  Format/Quickformat von `E:`, Cache-Bereinigung).
