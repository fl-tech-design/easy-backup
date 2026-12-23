# Plan (konkret)

Ziel: **MVP in kleinen Schritten** – jeder Schritt ist allein nützlich und
rückbaubar. Reihenfolge nach `roadmap.md`; Entscheidungen in `entscheidungen.md`.

## Zielbild (MVP nach Schritt 1–4)

1. Auf `E:` liegt ein Snapshot-Repository.
2. Ein Befehl/ein Klick sichert eine definierte Quelle (z. B. `K:\BACKUP`).
3. Man sieht: **wann** gesichert wurde, **was sich geändert hat**, **was drin ist**.
4. Einzelne Punkte lassen sich zurückholen.
5. Dieselbe Bedienung auf Windows und Linux.

## Datenmodell (Vorschlag, noch nicht festgelegt)

| Objekt | Inhalt |
|---|---|
| `sources.json` | Registry: Name, Pfad/URL, Transport, Filter, Ziel-Subpfad |
| Snapshot | vom Motor erzeugt (ID, Zeit, Quelle, Größe, Dateizahl) |
| `catalog.json` | Index: Snapshot-ID → Quelle → Kurzstatistik (für die GUI lesbar) |
| Job-Log | eine Zeile je Lauf: Start/Ende, Dauer, übertragen, Fehler |

Damit bleibt die GUI unabhängig vom Motor: sie liest `catalog.json`, nicht das
Repo-Format.

## Technische Wahl (Empfehlung – Freigabe nötig)

| Baustein | Empfehlung | Warum |
|---|---|---|
| Motor | `restic` (`restic.exe` auf Win, `restic` in WSL) | eine Binärdatei, kein Dienst, Dedupe, `diff`/`check`/`restore`, Passwort-Verschlüsselung |
| Transport | SSH/SFTP zu SOUNDSTATION | schon gehärtet, key-only, keine Firewall-Änderung |
| Repo | `E:\backup-repo` | NTFS, 1,82 TiB, leer |
| Quelle 1 | Windows: `K:\BACKUP`, `K:\BU-Data`, `K:\ai-hq`, `K:\homeBACKUP_RSYNC` | lokal, kein Transport nötig |
| Quelle 2 | Linux: ausgewählte Ordner im WSL-Home | per SFTP, nur was wirklich gebraucht wird |
| GUI | **Flutter-Desktop** (Windows + Linux), entschieden als D4 | ein Code, gleiche Optik, später Android; **keine Web-GUI** |

## Schritte

### S0 · Vorbereitung (heute, ~10 min)

- [ ] Entscheidung D5 (Motor) und D6 (Transport) bestätigen
- [ ] `restic`-Passwort festlegen **und außerhalb des Repos** ablegen
- [ ] Klären: welche Quellen in welcher Reihenfolge (D7)

### S1 · restic auf SOUNDSTATION (ca. 20 min)

```cmd
:: Binary nach C:\Users\hansp\bin\restic.exe legen, Version prüfen
restic version
:: Repo auf E: initialisieren (Passwort via Umgebungsvariable, nicht in Datei)
set RESTIC_REPOSITORY=E:\backup-repo
set RESTIC_PASSWORD=<aus KeePassXC>
restic init
```

Prüfen: `restic snapshots` (leer), `restic check`.

### S2 · Erster Snapshot (ca. 20 min)

```cmd
restic backup "K:\BACKUP" --tag quelle-k-backup
restic snapshots
restic diff <vorher> <nachher>     :: Änderungsansicht testen
restic check
```

Ergebnis dokumentieren: Dauer, GB/min, Fehlerliste. Damit ist die Machbarkeit
bewiesen, ohne GUI.

### S3 · Zweite Quelle (30–60 min)

- Windows: `K:\BU-Data`, `K:\ai-hq`, `K:\homeBACKUP_RSYNC` als eigene Tags.
- Linux-Home: per SFTP – entweder restic auf dem Client gegen ein SFTP-Repo
  oder Quelle als Mount/Agent. **Zu entscheiden** (Transport-Detail).

### S4 · Katalog + CLI „was ist neu?" (1 Tag)

- Skript, das `restic snapshots --json` und `restic diff --json` liest und
  `catalog.json` schreibt.
- CLI-Ausgabe: Quelle · letzter Snapshot · +neu/+geändert/−gelöscht · Größe.

### S5 · Flutter-App-Gerüst (Tickets #1, #3, #4)

- `app/` anlegen, Mock-Daten nach `docs/api.md`
- Screens: Backup-Ziel → Quellen → Änderungen (alt → neu)
- `cd app && flutter analyze && flutter test`, Version in `app/pubspec.yaml`

### S6 · Echte Anbindung + Diff-Ansicht (Tickets #5, #6)

- Gegenseite nach `docs/api.md` mit Daten aus dem Motor (Ticket #2/#5)
- grafische Diff-Ansicht im GitHub-Stil (Prio 2)

## Reihenfolge-Hinweis (Stand 23.12.2026)

Für **24.12. 00:00** ist ein **Vollformat von `E:`** eingeplant (Task
`FormatE_Voll`, siehe `/home/tohan/backups/soundstation-aenderungen.md`).
Ein Vollformat löscht das Volume → **`restic init` erst nach diesem Lauf**
(S1 verschiebt sich auf „nach dem Nachtlauf"). Bis dahin können Binärdatei und
Konfiguration vorbereitet werden, aber kein Repository auf `E:` angelegt werden.

## Risiken / offene Punkte

| Risiko | Gegenmaßnahme |
|---|---|
| Vollformat lief nicht durch (Hänger bei 5,4 %) | `E:` funktioniert als NTFS; optional Nachtlauf oder `chkdsk /r` als Oberflächentest |
| Seagate ST4000DM000: **6107 UDMA-CRC-Fehler** (kumuliert, aktuell konstant) | Kabel/Port prüfen, danach Zähler beobachten |
| Seagate `Load_Cycle_Count` 158 716 in 30 741 h | APM/Idle-Parken prüfen, bevor sie als Backup-Ziel dauerhaft läuft |
| `K:`/`L:` sind FAT32 | nur als Quelle nutzen; Ziel bleibt NTFS |
| Unbenutzte 785-GiB-Partition auf der Seagate (`Index 4`) | vor dem Aufräumen einmal einsehen (Buchstabe zuweisen, Inhalt prüfen) |
| Hängende PowerShell-Aufrufe auf SOUNDSTATION | siehe `system-inventar.md` → „Hängende Aufrufe" |

## Nicht in diesem Plan

Cloud, Internet-Transport, Dauer-Snapshots, VM-Knoten, Windows-Dienste,
Verschlüsselungs-Rotation.
