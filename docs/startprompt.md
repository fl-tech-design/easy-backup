# Startprompt für den Flutter-Chat (Ticket #1)

> **ALTBESTAND (25.12.2026):** Die gültigen Prompts liegen lokal außerhalb dieses
> Repos (es wird auf GitHub öffentlich gespiegelt):
> `/home/tohan/backups/easy-backup-startprompt.txt` (Chat-Start) und
> `/home/tohan/backups/easy-backup-ticket-prompt.txt` (Ticket).
> Tickets liegen auf **Gitea** (`gitea-issue show easy-backup <nr>`), nicht mehr
> auf GitHub. Dieser Text bleibt als Detail für den Flutter-Chat (Ticket #1).

Arbeitsverzeichnis: **`/home/tohan/project_easy_backup`** (WSL Ubuntu) ·
Repo: **fl-tech-design/easy-backup** · Stand: 2026-12-23.

> **Hier geht es nur um die App (Flutter).**
> Festplatten, der Format-Lauf von `E:`, SMART-Werte und SOUNDSTATION-Wartung
> gehören in den **eigenen Chat**: `docs/startprompt-harddisk.md`.
> Bitte nicht in den App-Chat ziehen.

## Prompt-Text (kopieren)

```text
Neuer Chat – Projekt „Easy Backup", Ticket #1 (Flutter-App).
Arbeitsordner /home/tohan/project_easy_backup, Repo fl-tech-design/easy-backup.

Einstieg in dieser Reihenfolge:
1. PROJECT.md lesen (Projektgedächtnis).
2. /home/tohan/backups/easy-backup-ticket-prompt.txt lesen (Arbeitsregeln: Buttons,
   nie raten, read-only Bericht zuerst, keine Commits/Pushes ohne Freigabe).
3. docs/api.md lesen – das ist der API-Vertrag, gegen den die App gebaut wird
   (Mock-Daten mit genau denselben Feldern).
4. Ticket holen (Gitea): gitea-issue show easy-backup 1

Aufgabe: Flutter-Projekt app/ anlegen (Version 0.1.0) und den Start-Screen
„Backup-Ziel" mit den Mock-Daten aus docs/api.md lauffähig machen:
Liste der Ziel-Festplatten, eine auswählen, Auswahl bleibt gespeichert.
Kein Motor, kein Netz. Danach flutter analyze + flutter test (Widget-Test:
2 Ziele sichtbar, Auswahl markiert).
WICHTIG: Nur dieses eine Ticket bauen. Quellen-Auswahl ist Ticket #3,
Änderungs-Liste #4 – nicht vorziehen.

Wichtig:
- Die App spricht NIEMALS selbst mit einer Festplatte. Sie liest JSON:
  erst Mock, später vom Agenten (siehe docs/api.md).
- Grundsatzfragen stehen in docs/entscheidungen.md. Nicht raten – bei Bedarf
  Buttons mit 2–5 Optionen vorlegen.
- Kein Schreibzugriff auf E:, keine Änderungen an SOUNDSTATION.
- Repo ist public: keine Passwörter, Tokens, Schlüssel.
- App-Version steht in app/pubspec.yaml; Bump vor dem Build per Button
  bestätigen lassen.
```

## Die Entscheidungsliste (D1–D10) in einfacher Sprache

`docs/entscheidungen.md` ist eine **Liste von Grundsatzfragen mit Nummern**.
„D4 ist offen" heißt nichts anderes als: **Frage Nummer 4 dieser Liste ist
noch nicht beantwortet.**

| Nr. | Frage in einfachen Worten | Stand |
|---|---|---|
| D1 | Wird die alte VM als Backup-Knoten genutzt? | **nein** (verworfen) |
| D2 | Wohin wird gesichert? | **`E:` (BUDISC, NTFS)** |
| D3 | Automatisch sichern? | **nein** – nur auf Auslösung |
| D4 | **Womit wird die Oberfläche gebaut?** (Flutter oder Web) | **entschieden: Flutter-Desktop**, kein Web (23.12.) |
| D5 | **Welches Programm macht die Sicherung („Motor")?** | **entschieden: eigenes Chunk-Format** (Python 3.12, `.venv`, nur Standardbibliothek) – `docs/format.md` |
| D6 | **Wie kommen die Daten zum Ziel („Transport")?** | offen (Vorschlag: SSH/SFTP) |
| D7 | Welche Ordner werden gesichert? | offen |
| D8 | GitHub-Remote | faktisch erledigt (existiert, public) |
| D9 | Wie viele Sicherungen aufbewahren? | offen |
| D10 | Was wird **nicht** gesichert? | offen |

**„Motor-neutral"** bedeutet: `docs/api.md` beschreibt nur **Felder und
Endpunkte**, nicht das Programm dahinter. Deshalb lässt sich die App mit
Mock-Daten bauen, bevor D5/D6 beantwortet sind.

## Warum dieser Text

- Er zwingt den neuen Agenten zuerst in die Doku (`PROJECT.md`), statt das
  ganze Repo zu durchsuchen.
- Er nennt das Ticket mit Nummer, damit der Scope klar ist (`#1`).
- Er hält Hardware-Themen draußen – die hatten im App-Chat nichts zu suchen.
