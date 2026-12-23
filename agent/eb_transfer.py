"""Transport zum Ziel über das vorhandene OpenSSH (Entscheidung D6).

Es gibt **kein eigenes Netzprotokoll**: Das bereits gehärtete `ssh`/`sftp` des
Systems wird als Unterprozess benutzt (`sftp -b`). Die Engine arbeitet damit
lokal (Staging) und schiebt das fertige Repo anschließend auf das Ziel – die
Reihenfolge Pack → Index → Snapshot auf dem Ziel bleibt gewahrt, weil erst nach
dem Lauf übertragen wird.

**Delta-Push (Ticket #10):** Vor dem Übertragen werden die Größen der schon auf
dem Ziel liegenden Dateien gelesen (`ls -l` je Ordner). Eine Datei mit gleicher
Größe wird übersprungen – Packs sind nach `seal_packs()` unveränderlich,
Snapshots und Manifeste sind je Lauf neu. Lässt sich die Ziel-Liste nicht lesen,
wird alles gesendet; der Push bleibt damit in jedem Fall vollständig. Jeder Lauf
schreibt seinen Messwert nach `logs/jobs.jsonl`.
"""

from __future__ import annotations

import json
import os
import shlex
import subprocess
import tempfile

from eb_util import local_iso

#: Diese Dateien gehören nie auf das Ziel.
SKIP_NAMES = {"repo.lock", "index.db-wal", "index.db-shm"}

#: Anzeichen dafür, dass ein `sftp`-Befehl nicht geklappt hat.
ERROR_MARKERS = ("Couldn't", "Failure", "not found", "Permission denied", "No such file")

#: Monatskürzel der `sftp ls -l`-Ausgabe (englisch, so liefert es OpenSSH).
MONTHS = {"jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"}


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


def _relative(directory: str, name: str) -> str:
    """Repo-relativer Pfad mit `/` als Trenner (die Form aus `collect_files`)."""
    return "%s/%s" % (directory, name) if directory else name


def parse_listing(lines: list[str]) -> dict[str, int]:
    """`sftp ls -l`-Zeilen → `{name: größe}`.

    Bewusst streng: Was nicht sicher wie ein Dateieintrag aussieht (Ordner,
    `sftp>`-Echo, Fehlermeldung), fällt weg. Eine fehlende Datei in dieser
    Zuordnung heißt beim Push nur „wird gesendet" – nie „wird übersprungen".
    Namen mit Leerzeichen bleiben zusammen, weil nur 8-mal getrennt wird.
    """
    sizes: dict[str, int] = {}
    for line in lines:
        parts = line.strip().split(None, 8)
        if len(parts) < 9:
            continue
        mode, _links, _owner, _group, size, month, day, _time, name = parts
        if not mode.startswith("-"):
            continue
        if not size.isdigit() or not day.isdigit() or month.lower()[:3] not in MONTHS:
            continue
        if name in (".", ".."):
            continue
        sizes[name] = int(size)
    return sizes


def local_sizes(root: str) -> dict[str, int]:
    """Alle Dateien des Repos mit ihrer Größe (relativ, mit `/`)."""
    return {
        relative: os.path.getsize(os.path.join(root, relative))
        for relative in collect_files(root)
    }


def plan_push(local: dict[str, int], remote: dict[str, int], force: bool = False) -> dict:
    """Welche Dateien müssen wirklich übertragen werden? (rein rechnerisch)

    Gleiche Größe auf beiden Seiten = überspringen. Alles andere wird gesendet:
    fehlende Datei, andere Größe, unbekannte Größe – und mit `force` sowieso.
    """
    send, skipped = [], []
    for relative in sorted(local):
        if not force and remote.get(relative) == local[relative]:
            skipped.append(relative)
        else:
            send.append(relative)
    return {"send": send, "skipped": skipped}


def remote_sizes(
    host: str,
    remote_path: str,
    directories: list[str],
    runner=None,
) -> dict[str, int]:
    """Größen der Dateien auf dem Ziel – relativ zum Repo-Ordner, mit `/`.

    Je Ordner ein `ls -l` (das Verzeichnis muss dafür nicht lokal existieren).
    Das führende `-` im Befehl lässt `sftp` einen Fehler übergehen – beim ersten
    Push gibt es auf dem Ziel noch keine Ordner. `runner` ist nur für Tests da.
    """
    run = runner or run_batch
    sizes: dict[str, int] = {}
    for directory in [""] + list(directories):
        try:
            output = run(host, ["-ls -l %s" % _quote(_join(remote_path, directory))], strict=False)
        except TransferError:
            continue
        for name, size in parse_listing(output.splitlines()).items():
            sizes[_relative(directory, name)] = size
    return sizes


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


def _log_transfer(root: str, record: dict) -> None:
    """Übertragung ins Lauf-Log schreiben (Ticket #10: „Messwert im Log").

    Das Log ist Beiwerk: Schlägt es fehl, wird der Push trotzdem gemeldet.
    """
    try:
        logs_dir = os.path.join(root, "logs")
        os.makedirs(logs_dir, exist_ok=True)
        line = {
            "time": local_iso(),
            "kind": "transfer",
            "remote": record["remote"],
            "files_sent": record["files"],
            "bytes_sent": record["bytes"],
            "files_skipped": record["files_skipped"],
            "files_total": record["files_total"],
            "delta": record["delta"],
        }
        with open(os.path.join(logs_dir, "jobs.jsonl"), "a", encoding="utf-8") as handle:
            handle.write(json.dumps(line, ensure_ascii=False) + "\n")
    except OSError:
        pass


def push(root: str, host: str, remote_path: str, force: bool = False) -> dict:
    """Repo auf das Ziel schieben – nur was sich unterscheidet (Delta-Push).

    Verzeichnisse werden angelegt, dann werden nur Dateien mit abweichender
    Größe übertragen. `force=True` überträgt alles (Notausgang, wenn der Stand
    am Ziel unklar ist). `files`/`bytes` im Ergebnis sind das **tatsächlich
    Übertragene**, `files_total`/`bytes_total` der ganze Repo-Inhalt.
    """
    sizes = local_sizes(root)
    if not sizes:
        raise TransferError("Nichts zu übertragen – %s enthält keine Dateien." % root)
    directories = sorted({os.path.dirname(item) for item in sizes if os.path.dirname(item)})
    mkdir_commands = ["-mkdir %s" % _quote(_join(remote_path, ""))]
    mkdir_commands += ["-mkdir %s" % _quote(_join(remote_path, part)) for part in directories]
    run_batch(host, mkdir_commands, strict=False)
    remote = {} if force else remote_sizes(host, remote_path, directories)
    plan = plan_push(sizes, remote, force=force)
    to_send = plan["send"]
    before = sum(sizes[item] for item in to_send)
    output = ""
    if to_send:
        commands = [
            "put %s %s"
            % (_quote(os.path.join(root, relative)), _quote(_join(remote_path, relative)))
            for relative in to_send
        ]
        output = run_batch(host, commands)
    result = {
        "files": len(to_send),
        "bytes": before,
        "files_total": len(sizes),
        "bytes_total": sum(sizes.values()),
        "files_skipped": len(plan["skipped"]),
        "delta": not force,
        "remote": "%s:%s" % (host, remote_path),
        "directories": len(directories),
        "messages": output.strip().splitlines()[-3:] if output.strip() else [],
    }
    _log_transfer(root, result)
    return result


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
