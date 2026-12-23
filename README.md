# Easy Backup

Lokales Backup-System für **Windows 10 (SOUNDSTATION)** und **Linux (WSL,
renderstation)** – sinngemäß „GitHub für die eigenen Dateien": Änderungen sehen,
einzelne Punkte sichern, später wiederherstellen. **Kein** stilles
Auto-Backup: gesichert wird, was bewusst ausgelöst wird.

| | |
|---|---|
| Arbeitstitel | **Easy Backup** |
| Stand | 2026-12-23 (Projektstart) |
| Remote-Repo | noch keins (lokal `git init`, GitHub später) |
| Status | Konzeptphase – Struktur und Entscheidungsgrundlage stehen |

## Warum ein eigenes Projekt

- Die VM `Xebian1_02` fällt weg (CPU zu schwach, Ressourcenverschwendung).
- Die alten Backup-Platten `K:` / `L:` sind **FAT32** → 4-GB-Grenze pro Datei,
  keine Rechte, keine langen Pfade.
- Zielvolume `E:` (`BUDISC`, **NTFS**, 1,82 TiB frei) ist seit 23.12.2026 nutzbar.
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
    ├── ticket-prompt.txt   # Arbeitsregeln/Ticket-Vorlage für dieses Repo
    ├── optionen.md      # Auflistung aller Lösungswege (A–D) + Bewertung
    ├── system-inventar.md  # gemessene Fakten beider Systeme
    ├── architektur.md   # geplanter Aufbau, Datenfluss, Sicherheitsmodell
    ├── entscheidungen.md   # ADR-Liste: entschieden / offen
    └── roadmap.md       # Meilensteine M0–M6
```

Code-Ordner (`agent/`, `app/`, `scripts/`) werden erst angelegt, wenn die
Entscheidungen in `docs/entscheidungen.md` stehen.

## Nächste Schritte

1. Offene Entscheidungen (Motor, GUI-Technologie, Transport, Umfang) festlegen.
2. Snapshot-Motor auf `E:` einrichten und einen manuellen Push testen.
3. Linux-Quellen (WSL-Home) über SFTP anbinden.
4. Änderungs-/Diff-Ansicht, dann GUI-Prototyp.

## Verwandte Dokumente (außerhalb des Repos)

- `/home/tohan/backups/soundstation-aenderungen.md` – alle Änderungen an
  SOUNDSTATION samt Rückgängig-Befehlen (Autostart, Dienste, Defender, SSH,
  Format/Quickformat von `E:`, Cache-Bereinigung).
