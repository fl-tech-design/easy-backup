"""Transport zum Ziel über das vorhandene OpenSSH (Entscheidung D6).

Es gibt **kein eigenes Netzprotokoll**: Das bereits gehärtete `ssh`/`sftp` des
Systems wird als Unterprozess benutzt (`sftp -b`). Die Engine arbeitet damit
lokal (Staging) und schiebt das fertige Repo anschließend auf das Ziel – die
Reihenfolge Pack → Index → Snapshot auf dem Ziel bleibt gewahrt, weil erst nach
dem Lauf übertragen wird.
"""

from __future__ import annotations

import os
import shlex
import subprocess
import tempfile

#: Diese Dateien gehören nie auf das Ziel.
SKIP_NAMES = {"repo.lock", "index.db-wal", "index.db-shm"}

#: Anzeichen dafür, dass ein `sftp`-Befehl nicht geklappt hat.
ERROR_MARKERS = ("Couldn't", "Failure", "not found", "Permission denied", "No such file")


class TransferError(RuntimeError):
    """Transport ist gescheitert – der Aufrufer muss es melden, nie schlucken."""


def collect_files(root: str) -> list[str]:
    """Alle Dateien eines Repos, relativ, mit `/` als Trenner."""
    result = []
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames.sort()
        for name in sorted(filenames):
            if name in SKIP_NAMES:
                continue
            absolute = os.path.join(dirpath, name)
            result.append(os.path.relpath(absolute, root).replace(os.sep, "/"))
    return result


def _quote(path: str) -> str:
    """Pfad für die `sftp`-Batchdatei – Leerzeichen sind erlaubt."""
    return '"%s"' % path.replace('"', "")


def _join(remote_path: str, relative: str) -> str:
    base = remote_path.rstrip("/")
    return "%s/%s" % (base, relative) if relative else base


def run_batch(host: str, commands: list[str], strict: bool = True) -> str:
    """Befehle als `sftp -b` ausführen; gibt die Ausgabe zurück.

    `strict=False` ist für `-mkdir` gedacht: Ein bereits vorhandenes
    Verzeichnis meldet „Failure", ist aber kein Fehler. Ob wirklich etwas
    schiefgeht, zeigt der anschließende `put`-Lauf.
    """
    with tempfile.NamedTemporaryFile("w", suffix=".sftp", delete=False, encoding="utf-8") as batch:
        batch.write("\n".join(commands) + "\n")
        batch_path = batch.name
    try:
        process = subprocess.run(
            ["sftp", "-o", "BatchMode=yes", "-b", batch_path, host],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            timeout=24 * 3600,
        )
    except FileNotFoundError:
        raise TransferError("`sftp` ist nicht vorhanden – Transport nicht möglich.")
    except subprocess.TimeoutExpired:
        raise TransferError("Transport hat das Zeitlimit überschritten.")
    finally:
        try:
            os.unlink(batch_path)
        except OSError:
            pass
    output = (process.stdout or "") + (process.stderr or "")
    if strict:
        lowered = output.lower()
        for marker in ERROR_MARKERS:
            if marker.lower() in lowered:
                raise TransferError(
                    "Transport meldet: %s" % output.strip().splitlines()[-1][:300]
                )
    if process.returncode != 0:
        raise TransferError(
            "Transport endete mit Code %d: %s" % (process.returncode, output.strip()[:300])
        )
    return output


def push(root: str, host: str, remote_path: str) -> dict:
    """Repo auf das Ziel schieben (Verzeichnisse anlegen, Dateien `put`)."""
    files = collect_files(root)
    if not files:
        raise TransferError("Nichts zu übertragen – %s enthält keine Dateien." % root)
    directories = sorted({os.path.dirname(item) for item in files if os.path.dirname(item)})
    mkdir_commands = ["-mkdir %s" % _quote(_join(remote_path, ""))]
    mkdir_commands += ["-mkdir %s" % _quote(_join(remote_path, part)) for part in directories]
    run_batch(host, mkdir_commands, strict=False)
    commands = [
        "put %s %s"
        % (_quote(os.path.join(root, relative)), _quote(_join(remote_path, relative)))
        for relative in files
    ]
    before = sum(os.path.getsize(os.path.join(root, item)) for item in files)
    output = run_batch(host, commands)
    return {
        "files": len(files),
        "bytes": before,
        "remote": "%s:%s" % (host, remote_path),
        "directories": len(directories),
        "messages": output.strip().splitlines()[-3:] if output.strip() else [],
    }


def pull(host: str, remote_path: str, root: str, relative_files: list[str]) -> dict:
    """Einzelne Dateien vom Ziel holen (z. B. Pack + Index für einen Restore)."""
    commands = []
    for relative in relative_files:
        local = os.path.join(root, relative)
        os.makedirs(os.path.dirname(local), exist_ok=True)
        commands.append("get %s %s" % (_quote(_join(remote_path, relative)), _quote(local)))
    output = run_batch(host, commands)
    fetched = sum(
        os.path.getsize(os.path.join(root, item))
        for item in relative_files
        if os.path.isfile(os.path.join(root, item))
    )
    return {
        "files": len(relative_files),
        "bytes": fetched,
        "messages": output.strip().splitlines()[-3:] if output.strip() else [],
    }


def list_remote(host: str, remote_path: str) -> list[str]:
    """Was liegt auf dem Ziel? (nur Namen, read-only)"""
    output = run_batch(host, ["ls %s" % _quote(remote_path)])
    names = []
    for line in output.splitlines():
        line = line.strip()
        if not line or line.startswith("sftp>"):
            continue
        for token in line.split():
            names.append(token)
    return names


def split_remote(value: str) -> tuple[str, str]:
    """`host:/E:/Backup 01` → (`host`, `/E:/Backup 01`)."""
    if ":" not in value:
        raise TransferError("Ziel muss die Form host:/pfad haben (z. B. host:/E:/Backup 01).")
    host, path = value.split(":", 1)
    if not host or not path:
        raise TransferError("Ziel muss die Form host:/pfad haben (z. B. host:/E:/Backup 01).")
    return host, path


def shell_hint(value: str) -> str:
    """Befehl, mit dem ein Mensch denselben Transport nachvollziehen kann."""
    host, path = split_remote(value)
    return "sftp %s  # %s" % (host, shlex.quote(path))
