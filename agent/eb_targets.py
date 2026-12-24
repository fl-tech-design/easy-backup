"""Ziel-Laufwerke auf dem Backup-Rechner abfragen (für die GUI).

Es gibt keinen eigenen Netzweg (Entscheidung D6): Das gehärtete `ssh` des
Systems wird als Unterprozess benutzt, am Ziel läuft `wmic` (CSV-Format) –
**kein PowerShell**, weil `Get-*` auf SOUNDSTATION hängen kann
(`docs/system-inventar.md` → „Hängende Aufrufe").

Je Laufwerk wird geprüft, ob im Zielordner ein Repo liegt
(`<Buchstabe>:\\<Zielordner>\\repo.json`) – ein Pfad-Lesen, kein Vollscan.

Status-Regeln (Werte aus `docs/api.md`, „Target (Ziel-Datenträger)"):
`readonly` = Dateisystem FAT32/exFAT (4-GB-Grenze, keine Rechte),
`full` = kein freier Platz gemeldet, `ok` = beschreibbar und Repo im
Zielordner, `uninitialized` = beschreibbar, aber noch kein Repo.
Nur lokale Datenträger (`DriveType` 3) erscheinen – optische und Netzlaufwerke
sind keine Backup-Ziele.
"""

from __future__ import annotations

import csv
import io
import subprocess
from datetime import datetime, timezone

#: Dateisysteme, die als Ziel nicht taugen (FAT32: max. 4 GB je Datei, keine Rechte).
READONLY_FILESYSTEMS = {"FAT32", "FAT", "EXFAT"}

#: `DriveType` 3 = lokaler Datenträger (5 = CD-ROM, 4 = Netzlaufwerk).
LOCAL_DISK = "3"

#: Zielordner auf dem Laufwerk, in dem das Repo liegt.
DEFAULT_FOLDER = "Backup 01"

#: Abfrage am Ziel. `wmic` liefert CSV mit Kopfzeile – überlebt Leerfelder.
WMIC_COMMAND = (
    "wmic logicaldisk get caption,volumename,filesystem,size,freespace,drivetype "
    "/format:csv"
)


class TargetScanError(RuntimeError):
    """Der Scan am Ziel ist gescheitert – der Aufrufer muss es melden."""


def _ssh(host: str, command: str, timeout: int = 60) -> str:
    """Befehl am Ziel ausführen und die Ausgabe zurückgeben."""
    try:
        process = subprocess.run(
            ["ssh", "-o", "BatchMode=yes", "-o", "ConnectTimeout=8", host, command],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            timeout=timeout,
        )
    except FileNotFoundError:
        raise TargetScanError("`ssh` ist nicht vorhanden – Scan nicht möglich.")
    except subprocess.TimeoutExpired:
        raise TargetScanError("Scan hat das Zeitlimit überschritten.")
    output = process.stdout.decode("utf-8", "replace")
    errors = process.stderr.decode("utf-8", "replace")
    if process.returncode != 0:
        raise TargetScanError(
            "SSH nach %s endete mit Code %d: %s"
            % (host, process.returncode, (errors or output).strip()[:300])
        )
    return output


def parse_disks(text: str) -> list[dict]:
    """`wmic … /format:csv` → Liste lokaler Laufwerke.

    Bewusst streng: Was keine Kopfzeile mit `Caption` hat oder kein lokaler
    Datenträger mit Laufwerksbuchstabe ist, fällt weg. Fehlende Zahlen bleiben
    `None` – niemals 0.
    """
    cleaned = text.replace("\r\n", "\n").replace("\r", "\n").strip()
    if not cleaned:
        return []
    lines = [line for line in cleaned.split("\n") if line.strip()]
    if len(lines) < 2 or "Caption" not in lines[0]:
        return []
    disks: list[dict] = []
    for row in csv.DictReader(io.StringIO("\n".join(lines))):
        caption = (row.get("Caption") or "").strip()
        if len(caption) != 2 or caption[1] != ":" or not caption[0].isalpha():
            continue
        if (row.get("DriveType") or "").strip() != LOCAL_DISK:
            continue
        disks.append(
            {
                "node": (row.get("Node") or "").strip() or None,
                "caption": caption,
                "volume_name": (row.get("VolumeName") or "").strip() or None,
                "filesystem": (row.get("FileSystem") or "").strip() or None,
                "size_bytes": _number(row.get("Size")),
                "free_bytes": _number(row.get("FreeSpace")),
            }
        )
    return disks


def _number(value: str | None) -> int | None:
    text = (value or "").strip()
    return int(text) if text.isdigit() else None


def has_repo(host: str, caption: str, folder: str, runner=None) -> bool:
    """Liegt im Zielordner dieses Laufwerks ein Repo (`repo.json`)?"""
    run = runner or _ssh
    path = "%s\\%s\\repo.json" % (caption, folder)
    output = run(host, 'cmd /c if exist "%s" (echo yes) else (echo no)' % path)
    return "yes" in output.lower()


def status_for(filesystem: str | None, free_bytes: int | None, repo_present: bool) -> str:
    """Zustand nach `docs/api.md` – siehe Modul-Docstring."""
    if filesystem and filesystem.upper() in READONLY_FILESYSTEMS:
        return "readonly"
    if free_bytes == 0:
        return "full"
    return "ok" if repo_present else "uninitialized"


def target_entry(
    disk: dict,
    host: str,
    repo_present: bool,
    checked_at: str | None = None,
) -> dict:
    """Ein Laufwerk als `Target`-Objekt nach `docs/api.md`."""
    caption = disk["caption"]
    volume = disk.get("volume_name")
    label = "%s (%s)" % (volume, caption) if volume else caption
    return {
        "id": "drive-%s" % caption[0].lower(),
        "label": label,
        "host": disk.get("node") or host,
        "mount": "%s\\" % caption,
        "filesystem": disk.get("filesystem"),
        "size_bytes": disk.get("size_bytes"),
        "free_bytes": disk.get("free_bytes"),
        # Ohne BitLocker-Abfrage ist das unbekannt – nicht raten.
        "encrypted": None,
        "repo_present": repo_present,
        "status": status_for(disk.get("filesystem"), disk.get("free_bytes"), repo_present),
        "checked_at": checked_at or _now_iso(),
    }


def _now_iso() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def list_targets(host: str, folder: str = DEFAULT_FOLDER, runner=None) -> list[dict]:
    """Alle lokalen Laufwerke des Ziels als `Target`-Liste."""
    run = runner or _ssh
    disks = parse_disks(run(host, WMIC_COMMAND))
    if not disks:
        raise TargetScanError(
            "Der Scan auf %s hat keine lokalen Laufwerke geliefert." % host
        )
    checked_at = _now_iso()
    return [
        target_entry(
            disk,
            host,
            has_repo(host, disk["caption"], folder, runner=run),
            checked_at,
        )
        for disk in disks
    ]
