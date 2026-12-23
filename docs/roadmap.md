# Roadmap

Jeder Meilenstein ist für sich nützlich – nichts wird „auf Vorrat" gebaut.
Aufwandsschätzungen sind grob und beziehen sich auf Assistenz durch den Agenten.

## M0 · Projektbasis ✅ (23.12.2026)

- Ordner `project_easy_backup`, `git init`, `.gitignore`
- README, `docs/optionen.md`, `system-inventar.md`, `architektur.md`,
  `entscheidungen.md`, `roadmap.md`

## M1 · Motor auf dem Ziel (ca. 1–2 Tage)

- Motor schreiben (`agent/`, Python 3.12 im `.venv`, nur Standardbibliothek)
  genau nach `docs/format.md`
- Repo auf `E:\backup-repo` initialisieren
- ein manueller Snapshot einer Testquelle (`K:\BACKUP` oder kleinem Ordner)
- `backup`, `snapshots`, `diff`, `verify` einmal durchspielen
- Ergebnis in `docs/plan.md` (S2) festhalten

**Entscheidung nötig:** D6 (Transport/Ort des Motors).

## M2 · Erste echte Quelle (ca. 1–2 h)

- Linux-Home (`renderstation`) über SFTP in den Motor bringen
- oder Windows-Quelle `K:\`/`L:\` direkt sichern
- Liste „was ist drin, wie groß, wie lange dauert es" dokumentieren

## M3 · Änderungen sichtbar machen (ca. 1 Tag)

- Scan/Manifest + Anzeige „neu / geändert / gelöscht" pro Quelle
- Anzeige als CLI-Tabelle (Grundlage für die GUI)

## M4 · Flutter-App (Tickets #1, #3, #4)

- Gerüst `app/` mit Mock-Daten – **D4 ist entschieden: Flutter, kein Web**
- Ansicht: Ziele, Quellen, letzter Snapshot, Änderungen (alt → neu)
- Ziel: auf Windows **und** Linux gleich aussehend

## M5 · Wiederherstellen & Prüfen (ca. 1 Tag)

- Restore einzelner Punkte/Ordner
- Integritätsprüfung (`verify`) und Verifikation gegen Original

## M6 · Veröffentlichen (ca. 30 min)

- GitHub-Remote anlegen, Lizenz wählen, README-Feinschliff (D8)

## Nicht geplant

- Cloud, Internet-Transport, Dauer-Snapshots, VM-Knoten, Windows-Dienste
