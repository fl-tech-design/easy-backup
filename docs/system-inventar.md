# System-Inventar (gemessen 2026-12-23)

Alles hier ist **verifiziert**, nicht angenommen. Messbefehle sind angegeben,
damit jede Zeile reproduzierbar bleibt.

## SOUNDSTATION (Backup-Ziel)

| Punkt | Wert | Messung |
|---|---|---|
| OS | Windows 10 Pro 19045 | `wmic os get Caption,Version` |
| User | `hansp` (Admin) | `whoami` |
| IP | 192.168.1.25 | – |
| SSH | `ssh aihq01-server-host` (Key `~/.ssh/id_ed25519_win11`), **key-only** | `ssh -o BatchMode=yes` |
| Ghost-Adapter | `ssh hansp@192.168.1.25` funktioniert **nicht** (Key-Name ≠ Standard) | – |

### Laufwerke

| LW | Name | FS | Größe | Frei | Inhalt |
|---|---|---|---|---|---|
| `C:` | – | NTFS | 930,95 GB | 562 GB | System + Audio (Ableton, NI, VST3) |
| `E:` | **BUDISC** | **NTFS** | 2.000.397.791.232 B | 2.000.227.909.632 B | **Ziel**, leer (Quickformat 23.12. 13:38) |
| `K:` | 4 TERA T1 | FAT32 | 2.198.486.384.640 B | 522 GB | `BACKUP`, `BU-Data`, `Videos`, `ai-hq`, `homeBACKUP_RSYNC` |
| `L:` | 4 TERA T2 | FAT32 | 957.845.766.144 B | 254 GB | `Videos` |

Physisch: `Samsung SSD 850 EVO 1TB` (C:), `ST4000DM000` (K:/L:),
`WDC WD20EFRX-68EUZN0` SN `WD-WMC4M2950147` (E:, `\Device\Harddisk2`).

### SMART WD Red (E:)

| Attribut | Wert |
|---|---|
| 5 Reallocated | 0 |
| 197 Pending | **0** (vor dem Format: 1) |
| 198 Offline_Uncorrectable | 0 |
| 199 UDMA_CRC | 0 |
| 9 Power_On_Hours | 20887 h |
| 194 Temperatur | 34–35 °C |

Leseweg: `root\wmi MSStorageDriver_FailurePredictData` (Attributblöcke à 12 Byte
ab Offset 2). **`Get-PhysicalDisk` und `Get-CimInstance Win32_PerfFormattedData_*`
hängen auf diesem Rechner.**

### Dienste / Netzwerk

| Punkt | Zustand |
|---|---|
| `sshd` (OpenSSH) | läuft, `PasswordAuthentication no` |
| `LanmanServer` (SMB) | RUNNING, nur Default-Shares `C$ E$ K$ L$ ADMIN$ IPC$` |
| Netzwerkprofil | **Public** → eingehende Freigaben blockiert |
| `WSearch` / `SearchIndexer` | STOPPED / DISABLED, kein `SearchApp.exe` nach Boot |
| `DiagTrack`, `TrkWks`, `stisvc` | STOPPED / DISABLED |
| `DoSvc`, `Spooler`, `RasMan`, `Schedule` | unverändert (bewusst) |

### Toolchain Windows

`python 3.9.13`, `git 2.39.1.windows.1` (`C:\Program Files\Git\cmd\git.exe`,
`...\usr\bin\ssh.exe`), PowerShell 5.1, `robocopy`.
**Nicht vorhanden:** `rsync`, `restic`, `kopia`, `node`.

## renderstation (Client, WSL Ubuntu)

| Werkzeug | Version |
|---|---|
| Flutter | 3.47.9 (stable) |
| Dart | 3.13.7 |
| Python | 3.12.3 |
| Node / npm | 26.13.0 / 11.20.0 |
| Rust / cargo | 1.99.1 |
| Git | 2.43.0 |
| restic / kopia | **nicht installiert** |

## Projektordnung auf renderstation

`/home/tohan/` enthält u. a. `project_arduino`, `project_lal_audiocreator`,
`backups/` (Doku-Ablage), `piper-voices/`, `keystores/`.
Neues Projekt folgt der Konvention `project_<name>` → **`project_easy_backup`**.

## Hängende Aufrufe (Fallstricke)

| Aufruf | Verhalten | Ersatz |
|---|---|---|
| `Get-PhysicalDisk` | hängt | `Get-CimInstance Win32_DiskDrive` |
| `Get-CimInstance Win32_PerfFormattedData_*` | hängt / liefert 0 | nur `wmic path Win32_PerfFormattedData_PerfDisk_PhysicalDisk` (2× abfragen) |
| `Get-Service` bei STOP_PENDING | hängt | `sc.exe query <name>` |
| `Format-Volume` (PowerShell) | hängt | `format` (cmd) |
| `Get-Counter` | lokalisiert (deutsch), englische Pfade scheitern | `typeperf -qx` zum Namen finden |
| PowerShell-Ausgabe über SSH | CLIXML-Müll | `-OutputFormat Text`, besser Ausgabe in Datei und lesen |
