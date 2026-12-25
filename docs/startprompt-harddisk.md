# Startprompt für den Festplatten-Chat (E:, SMART, SOUNDSTATION)

> **ALTBESTAND (25.12.2026):** Die gültigen Prompts liegen lokal außerhalb dieses
> Repos (es wird auf GitHub öffentlich gespiegelt):
> `/home/tohan/backups/easy-backup-startprompt.txt` (Chat-Start) und
> `/home/tohan/backups/easy-backup-ticket-prompt.txt` (Ticket).
> Tickets liegen auf **Gitea** (`gitea-issue show easy-backup <nr>`).

> Gegenstück zu `docs/startprompt.md`. **Alle Hardware-Themen gehören hierher**
> – nicht in den Flutter-Chat (Ticket #1).

Arbeitsverzeichnis: **`/home/tohan/project_easy_backup`** · Stand: 2026-12-23.

## Prompt-Text (kopieren)

```text
Neuer Chat – Easy Backup, nur Hardware/System SOUNDSTATION.
Arbeitsordner /home/tohan/project_easy_backup.

Einstieg:
1. PROJECT.md lesen – nur die Abschnitte Systeme, Laufwerke, Bekannte Probleme.
2. /home/tohan/backups/soundstation-aenderungen.md lesen (Änderungen + Rückbau).
3. docs/system-inventar.md lesen (Messwerte + hängende Aufrufe).
4. docs/plan.md Abschnitt „Reihenfolge-Hinweis" lesen.

Erst read-only Bericht, dann Buttons. Keine Änderung ohne Freigabe.

Aufgaben:
- Ist der Vollformat-Lauf FormatE_Voll (24.12. 00:00) durchgelaufen?
  tasklist | findstr /i format · fsutil fsinfo volumeinfo E: ·
  schtasks /query /tn FormatE_Voll /v /fo LIST
- Zustand E: (Dateisystem, frei, Inhalt)
- SMART WD Red (5/197/198/199) und Seagate (199), PredictFailure
- Bei Hänger: taskkill, danach Quickformat (hat am 23.12. funktioniert)

Regeln:
- Hängende Aufrufe meiden: Get-PhysicalDisk, Get-ScheduledTask, Get-Service
  (STOP_PENDING), Format-Volume, Get-CimInstance Win32_PerfFormattedData_*.
  Ersatz: wmic, fsutil, sc.exe query, tasklist, schtasks /query, wevtutil.
- PowerShell: -OutputFormat Text, Ausgabe in Datei umleiten.
- SSH-Session nicht offen lassen.
- Jede Änderung mit Rückbaubefehl in
  /home/tohan/backups/soundstation-aenderungen.md dokumentieren.
- restic init gehört NICHT hierher – das ist Ticket #2.
```

## Stand am 23.12.2026, 17:09 (verifiziert)

| Prüfung | Ergebnis |
|---|---|
| Task `FormatE_Voll` | nächste Laufzeit **24.12.2026 00:00:00**, Status „Bereit", **aktiviert**, Anmeldemodus **nur interaktiv** (`/it`) |
| Letzte Laufzeit / Ergebnis | 23.12. 12:31:04 · `-1073741510` (`0xC000013A` = Abbruch durch `taskkill`) |
| Skript | `C:\Users\hansp\format-e.bat` = `J\| format E: /fs:ntfs /v:BUDISC /p:1 /x` + `pause` |
| Angemeldet? | `qwinsta` → `console  hansp  1  Aktiv` (Voraussetzung für `/it`) |
| Energie | `STANDBYIDLE` AC/DC = **0** (kein Standby), Ruhezustand aus, Schema „Höchstleistung" |
| `E:` | **NTFS**, Volumename BUDISC, 2 000 397 791 232 B / **frei 2 000 227 909 632 B**, Inhalt leer |
| Format-Prozess | keiner (`tasklist \| findstr /i "format chkdsk"` leer) |
| SMART **WD20EFRX** (E:) | 5 = 0 · 197 = 0 · 198 = 0 · 199 = 0 · 9 = 20 891 h · 194 = 31 °C · **PredictFailure = False** |
| SMART **ST4000DM000** (K:/L:) | 5 = 0 · 197 = 0 · 198 = 0 · **199 = 6107** (unverändert) · 9 = 30 743 h |
| SMART **Samsung SSD** (C:) | 5 = 0 · 199 = 0 · 9 = 28 274 h |
| Eventlog (7/51/153/157) | letzter Disk-Fehler **EventID 7** am 23.12. **12:31:53** (`\Device\Harddisk2\DR2`); danach **keiner** |

## Was ein Vollformat von einem Quickformat unterscheidet

- **Quickformat** (`/q`): schreibt nur die Verwaltungsstruktur neu – dauerte
  Sekunden, war am 23.12. 13:38 erfolgreich.
- **Vollformat** (`/p:1`): liest/schreibt die **ganze Fläche** – dauert Stunden
  und deckt schadhafte Bereiche auf. Am 23.12. blieb es bei **5,4 %**
  (109,95 GB) mit **0 B/s** stehen; Ursache nicht geklärt (Platte, SATA-Pfad
  oder Windows-I/O). SMART zeigte dabei **keinen** Fehler und es gab **keine**
  neuen Disk-Events → eher I/O-Pfad als Medium, aber **nicht bewiesen**.
- Ob der Nachtlauf durchläuft, ist **nicht vorhersagbar**. Begrenztes Risiko:
  `E:` ist leer (kein Datenverlust), der Task bricht nach 72 h von selbst ab,
  und ein hängendes `format` lässt sich mit `taskkill` beenden; danach hilft
  wieder ein Quickformat.
