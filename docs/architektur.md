# Architektur (Entwurf)

> Status: Entwurf. Die mit **(offen)** markierten Punkte stehen in
> `entscheidungen.md` und sind noch nicht festgelegt.

## Rollen

- **Ziel (Repo-Host):** SOUNDSTATION, Volume `E:` (NTFS, 1,82 TiB frei).
  Hier liegt das Backup-Repository.
- **Quellen:** lokale Rechner/Ordner – heute `K:`, `L:` und das WSL-Home
  (`renderstation`), später ggf. weitere Geräte im LAN.
- **Bedienung:** GUI auf Windows **und** Linux, gleiche Oberfläche, plus CLI
  für Automatisierung durch den Agenten.

## Baukasten

| Schicht | Aufgabe | Stand |
|---|---|---|
| Transport | Bytes von Quelle zu Ziel | SSH/SFTP (vorhanden, key-only) · SMB (bräuchte Freigabe + Firewall) **(offen – D6)** |
| Motor | Snapshots, Dedupe, Historie, Restore | **eigenes Chunk-Format** – Python 3.12 im `.venv`, nur Standardbibliothek (**entschieden – D5**; Spezifikation: `docs/format.md`) |
| Katalog | „was wurde wann gesichert, was hat sich geändert" | Snapshot + Manifest + Index des Motors, dazu eigene JSON-Registry |
| Agent/API | Befehle vom Client annehmen, Jobs ausführen, Status liefern | CLI zuerst (Python, Standardbibliothek); FastAPI-Agent erst, wenn er wirklich gebraucht wird **(offen)** |
| GUI | Änderungen anzeigen, Push/Pull je Punkt | **Flutter Desktop** (Windows + Linux), kein Web (**entschieden – D4**) |

## Datenfluss (Variante „Hybrid", Vorschlag)

```
Quelle (K:, L:, WSL-Home)
      │  (1) Scan: Hashes/Manifest
      ▼
Client (GUI/CLI) ──(2) Auftrag "sichern"──► Motor auf SOUNDSTATION
                                                   │ (3) Blöcke bilden, hashen,
                                                   │     dedupen, komprimieren
                                                   ▼
                              E:\backup-repo (Packs + Index + Snapshots)
                                                   │ (4) Status/Diff
      ◄──(5) „neu/geändert/gleich" + Verlauf ──────┘
```

Der Scan kann lokal beim Client laufen (kein Vollzugriff auf fremde Dateien),
der Motor liest entweder direkt am Target (Windows-Quellen) oder über SFTP
(Linux-Quellen).

## Sicherheitsmodell

- **Keine neuen offenen Dienste ohne Not:** SSH ist bereits gehärtet
  (key-only). SMB-Freigaben im Profil *Public* sind eingehend blockiert; eine
  Freigabe wäre eine bewusste Firewall-Änderung.
- Repository **verschlüsselt** (Motor-Passwort), Passwort nicht im Repo
  (`.gitignore` schützt `*.key`, `.env`).
- Kein Dienst schreibt ungefragt: Jobs nur auf Anforderung.
- Rückgängig-Prinzip: Jede Änderung an SOUNDSTATION wird in
  `/home/tohan/backups/soundstation-aenderungen.md` mit Rückbaubefehl notiert.

## Nicht-Ziele

- Kein Cloud-Sync, kein Internet-Transport.
- Kein „stilles" Dauer-Backup, keine Hintergrund-Snapshots ohne Auslösung.
- Keine VM (`Xebian1_02` entfällt).
- Keine Änderung an FAT32-Quellen (nur lesen).

## Offene Architekturfragen

1. ~~Motor: `restic` vs. `kopia` vs. eigener Hash-Baum~~ → **entschieden (D5):
   eigenes Chunk-Format**, Spezifikation in `docs/format.md`. Offen bleibt nur
   der **Ort**: Motor auf SOUNDSTATION oder im WSL-Client (D6).
2. ~~GUI: Flutter-Desktop vs. Web-GUI~~ → **entschieden (D4): Flutter-Desktop**,
   kein Web.
3. Agent nötig? Für reine Windows-Quellen genügt CLI + GUI; für Linux-Quellen
   braucht es einen Weg auf das Ziel (SFTP direkt oder Agent).
4. Umfang: nur `K:`/`L:` konsolidieren oder zusätzlich WSL-Home (und was davon:
   `~/Documents`, Projekte, `~/.ssh` **nein**)?
5. Aufbewahrung: Anzahl Snapshots / Retention-Policy (z. B. letzte 10, monatlich 6).
