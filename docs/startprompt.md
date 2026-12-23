# Startprompt (Übernahme in neuem Chat)

Arbeitsverzeichnis: **`/home/tohan/project_easy_backup`** (WSL Ubuntu) ·
Repo: **fl-tech-design/easy-backup** · Stand: 2026-12-23.

```text
Neuer Chat – Projekt „Easy Backup" (Repo fl-tech-design/easy-backup), Arbeitsordner
/home/tohan/project_easy_backup.

Einstieg in dieser Reihenfolge:
1. PROJECT.md lesen (Projektgedächtnis: Systeme, Laufwerke, Stand, Probleme, Arbeitsweise).
2. docs/ticket-prompt.txt lesen (unsere Regeln: Buttons, nie raten, read-only Bericht
   zuerst, keine Commits/Pushes ohne Freigabe, Versions-Bump bestätigen lassen).
3. Je nach Bedarf: docs/plan.md (S0–S6), docs/entscheidungen.md (D1–D10),
   docs/architektur.md (Entwurf), docs/system-inventar.md (Messwerte + Fallstricke).
4. Ticket holen: gh issue view 1 -R fl-tech-design/easy-backup --comments

Erste Aufgabe: Ticket #1 „Flutter-App: Backup-Strategie – Geräte- und
Ziel-Datenträger-Auswahl (+ Mobile)". Read-only Bericht zuerst, dann Act-Mode mit
Buttons. Ziel dieser Ausbaustufe: Flutter-Projekt anlegen (app/), Screen
„Quellen → Ziel-Datenträger" mit Mock-Daten lauffähig, API-Vertrag in docs/api.md,
Architektur-Entscheidung als ADR. Motoren/Transport (D5/D6) sind noch OFFEN –
nicht raten, sondern Buttons vorlegen.

Zusätzlich zuerst prüfen (kurz, ohne Änderungen):
- Lief der Vollformat-Lauf von E: um 24.12. 00:00 durch? (Task FormatE_Voll, PID-Log)
- SMART der WD Red (Zielplatte): 5, 197, 198, 199

Randbedingungen:
- Kein Auto-Backup, kein Cloud-Transport, keine VM.
- E: wird möglicherweise gerade formatiert → kein restic init / keine Schreibzugriffe
  auf E:, bis der Zustand eindeutig NTFS ist.
- SOUNDSTATION-Zugang nur: ssh aihq01-server-host (Key, key-only). PowerShell-Aufrufe
  hängen teils → Ersatzbefehle in docs/system-inventar.md.
- Repo ist public: keine Passwörter/Tokens/Schlüssel.
- Änderungen an SOUNDSTATION zusätzlich mit Rückbaubefehl in
  /home/tohan/backups/soundstation-aenderungen.md dokumentieren.
```

## Warum dieser Text

- Er zwingt den neuen Agenten zuerst in die Doku (`PROJECT.md`), statt das Repo
  komplett zu durchsuchen.
- Er nennt das Ticket mit Nummer, damit der Scope klar ist.
- Er nennt die harten Randbedingungen, die in diesem System schon einmal zu
  Fehlschlägen geführt haben (hängende PowerShell-Aufrufe, laufendes Format).

## Wenn wir stattdessen den Motor zuerst machen

Ticket #1 setzt die **App** voraus. Falls zuerst die Gegenseite gebaut werden
soll, lautet die Reihenfolge im Startprompt stattdessen: erst D5/D6 entscheiden,
dann `docs/plan.md` S1/S2 (restic-Repo auf `E:`), dann Ticket #1.
