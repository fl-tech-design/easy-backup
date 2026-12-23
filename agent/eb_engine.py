"""Abläufe über dem Repo: Sichern, Diff, Restore, Prüfen, Index-Neuaufbau.

Die Regeln stehen in `docs/format.md` § 5–15; hier ist nur ihre Umsetzung.
"""

from __future__ import annotations

import calendar
import os
import time
import zlib
from hashlib import sha256

from eb_repo import BLOCK_SIZE, FLAG_DEFLATE, RECORD_HEADER, Repo, RepoError, iter_records
from eb_util import (
    compression_worthwhile,
    human_bytes,
    local_iso,
    snapshot_id,
    utc_iso,
)

#: Immer ausgelassen, auch ohne Angabe (§ 11, Feld `filter`).
DEFAULT_EXCLUDES = ("$RECYCLE.BIN", "System Volume Information")

#: Platz, der vor einem Lauf mindestens frei sein muss (§ 15, Platte voll).
MIN_FREE_BYTES = 64 * 1024 * 1024


def normalize_source(path: str) -> str:
    """Quelle als Pfad ohne abschließenden Trenner – so steht sie im Snapshot."""
    return os.path.abspath(path).rstrip("\\/")


def _excluded(name: str, excludes: tuple[str, ...]) -> bool:
    return name in excludes


def scan_source(root: str, excludes: tuple[str, ...]) -> list[dict]:
    """Die Quelle auflisten – **ohne** Dateien zu lesen.

    Liefert je Eintrag `p` (relativ, `/`), `abs`, `s` (Größe), `m` (mtime UTC),
    `a` (Modus) und für Symlinks `l` (Ziel). Das ist die Grundlage für den
    schnellen Diff (Format § 12: Größe und mtime entscheiden zuerst).
    """
    entries: list[dict] = []
    if not os.path.isdir(root):
        raise RepoError("Quelle ist kein Ordner: %s" % root)
    for dirpath, dirnames, filenames in os.walk(root, followlinks=False):
        dirnames[:] = sorted(d for d in dirnames if not _excluded(d, excludes))
        filenames.sort()
        for name in filenames:
            if _excluded(name, excludes):
                continue
            absolute = os.path.join(dirpath, name)
            relative = os.path.relpath(absolute, root).replace(os.sep, "/")
            try:
                stats = os.lstat(absolute)
            except OSError as error:
                raise RepoError("Eintrag nicht lesbar: %s (%s)" % (absolute, error))
            entry = {
                "p": relative,
                "abs": absolute,
                "s": 0 if os.path.islink(absolute) else stats.st_size,
                "m": utc_iso(stats.st_mtime),
                "a": stats.st_mode,
            }
            if os.path.islink(absolute):
                try:
                    entry["l"] = os.readlink(absolute)
                except OSError:
                    entry["l"] = ""
            entries.append(entry)
    entries.sort(key=lambda item: item["p"])
    return entries


def _slug(text: str) -> str:
    """Kurzer, dateisystemfreundlicher Namensteil für Manifest-Kennungen."""
    cleaned = []
    for char in text.lower():
        if char.isalnum():
            cleaned.append(char)
        elif cleaned and cleaned[-1] != "-":
            cleaned.append("-")
    return "".join(cleaned).strip("-") or "quelle"


def _store_file(
    repo: Repo, absolute: str, compressible: bool
) -> tuple[str, list[str], int, int]:
    """Eine Datei blockweise ablegen (Format § 5/§ 6).

    Ein Lesevorgang, zwei Hasher: Block-Hash je 1-MiB-Stück, Datei-Hash über
    alles – so wird die Datei nicht zweimal gelesen. Rückgabe: Datei-Hash,
    Block-IDs, Bytes der **neuen** Blöcke, Anzahl der **neuen** Blöcke.
    """
    file_hasher = sha256()
    blocks: list[str] = []
    bytes_new = 0
    blocks_new = 0
    with open(absolute, "rb") as handle:
        while True:
            chunk = handle.read(BLOCK_SIZE)
            if not chunk:
                break
            file_hasher.update(chunk)
            block_id, created = repo.put_block(chunk, compressible)
            blocks.append(block_id)
            if created:
                bytes_new += len(chunk)
                blocks_new += 1
    return file_hasher.hexdigest(), blocks, bytes_new, blocks_new


def backup(
    repo: Repo,
    source: str,
    tag: str | None = None,
    excludes: tuple[str, ...] = DEFAULT_EXCLUDES,
    force: bool = False,
) -> dict:
    """Eine Quelle sichern (Format § 5–§ 11). Gibt die Statistik zurück.

    `force` hasht alles neu – nötig, wenn sich Inhalt ohne Größe/mtime geändert
    hat (der bewusste Grenzfall aus § 12).
    """
    started = time.time()
    source = normalize_source(source)
    excludes = tuple(excludes)
    if repo.free_bytes() < MIN_FREE_BYTES:
        raise RepoError("Zu wenig Platz am Repo-Ort (weniger als %s)." % human_bytes(MIN_FREE_BYTES))

    previous = repo.last_complete_snapshot(source)
    previous_files: dict[str, dict] = {}
    if previous:
        previous_manifest = repo.load_manifest(previous["manifest"])
        previous_files = {
            item["p"]: item for item in previous_manifest.get("files", []) if "p" in item
        }

    repo.lock()
    repo.seal_packs()
    scanned = scan_source(source, excludes)
    files: list[dict] = []
    files_new = 0
    files_changed = 0
    blocks_new = 0
    bytes_new = 0
    total_bytes = 0

    for entry in scanned:
        absolute = entry["abs"]
        compressible = compression_worthwhile(absolute)
        old = previous_files.get(entry["p"])
        unchanged = (
            old is not None
            and not force
            and old.get("s") == entry["s"]
            and old.get("m") == entry["m"]
            and "b" in old
        )
        record = {
            "p": entry["p"],
            "s": entry["s"],
            "m": entry["m"],
            "a": entry["a"],
        }
        if "l" in entry:
            record["l"] = entry["l"]
            record["h"] = sha256(("l:" + entry["l"]).encode("utf-8")).hexdigest()
            record["b"] = []
        elif unchanged:
            record["h"] = old.get("h", "")
            record["b"] = list(old.get("b", []))
        else:
            try:
                record["h"], record["b"], produced, fresh = _store_file(
                    repo, absolute, compressible
                )
            except OSError as error:
                raise RepoError("Datei nicht lesbar: %s (%s)" % (absolute, error))
            blocks_new += fresh
            bytes_new += produced
            if old is None:
                files_new += 1
            else:
                files_changed += 1
        total_bytes += entry["s"]
        files.append(record)

    current_paths = {item["p"] for item in files}
    files_deleted = sum(1 for path in previous_files if path not in current_paths)

    repo.seal_packs()  # Pack → fsync → Index-Commit (Format § 7)

    base_id = snapshot_id()
    candidate = base_id
    suffix = 2
    while os.path.exists(os.path.join(repo.snapshots_dir, "%s.json" % candidate)):
        candidate = "%s-%d" % (base_id, suffix)
        suffix += 1
    manifest_id = "m-%s-%s" % (candidate, _slug(tag or os.path.basename(source)))
    manifest = {
        "format_version": 1,
        "manifest_id": manifest_id,
        "source": source,
        "created_at": local_iso(),
        "file_count": len(files),
        "total_bytes": total_bytes,
        "files": files,
    }
    repo.write_json(repo.manifests_dir, "%s.json" % manifest_id, manifest)

    duration = time.time() - started
    snapshot = {
        "format_version": 1,
        "id": candidate,
        "time": local_iso(),
        "source": source,
        "tag": tag or _slug(os.path.basename(source)),
        "parent": previous["id"] if previous else None,
        "manifest": manifest_id,
        "filter": {"include": [], "exclude": list(excludes)},
        "stats": {
            "files": len(files),
            "bytes": total_bytes,
            "files_new": files_new,
            "files_changed": files_changed,
            "files_deleted": files_deleted,
            "blocks_new": blocks_new,
            "bytes_new": bytes_new,
            "duration_s": round(duration, 3),
        },
        "status": "complete",
    }
    repo.write_json(repo.snapshots_dir, "%s.json" % candidate, snapshot)
    repo.log_job(
        {
            "job": "backup",
            "source": source,
            "snapshot": candidate,
            "status": "complete",
            "stats": snapshot["stats"],
        }
    )
    repo.unlock()
    return snapshot


def diff(
    repo: Repo, source: str, excludes: tuple[str, ...] = DEFAULT_EXCLUDES
) -> dict:
    """„Was hat sich geändert?" – Scan gegen letzten `complete`-Snapshot (§ 12).

    Schreibt **nichts** ins Repo; genau das ist die Grundlage für `--dry-run`
    und für die GUI-Anzeige.
    """
    source = normalize_source(source)
    excludes = tuple(excludes)
    previous = repo.last_complete_snapshot(source)
    previous_files: dict[str, dict] = {}
    if previous:
        previous_manifest = repo.load_manifest(previous["manifest"])
        previous_files = {
            item["p"]: item for item in previous_manifest.get("files", []) if "p" in item
        }

    entries: list[dict] = []
    scanned = scan_source(source, excludes)
    for entry in scanned:
        old = previous_files.get(entry["p"])
        if old is None:
            entries.append({"p": entry["p"], "kind": "neu", "new": entry})
            continue
        if old.get("s") == entry["s"] and old.get("m") == entry["m"]:
            continue  # unverändert, ohne Hashen (bewusster Grenzfall § 12)
        file_hash = sha256_of(entry["abs"])
        if file_hash != old.get("h"):
            entries.append(
                {
                    "p": entry["p"],
                    "kind": "geändert",
                    "old": {"s": old.get("s"), "m": old.get("m")},
                    "new": entry,
                }
            )
    current = {entry["p"] for entry in scanned}
    for path, old in previous_files.items():
        if path not in current:
            entries.append({"p": path, "kind": "gelöscht", "old": old})
    counts = {
        "neu": sum(1 for item in entries if item["kind"] == "neu"),
        "geändert": sum(1 for item in entries if item["kind"] == "geändert"),
        "gelöscht": sum(1 for item in entries if item["kind"] == "gelöscht"),
    }
    entries.sort(key=lambda item: item["p"])
    return {
        "source": source,
        "from": previous["id"] if previous else None,
        "counts": counts,
        "entries": entries,
    }


def sha256_of(path: str) -> str:
    """Datei-Hash für den Diff – nur bei Kandidaten, nie für alles."""
    hasher = sha256()
    with open(path, "rb") as handle:
        while True:
            chunk = handle.read(BLOCK_SIZE)
            if not chunk:
                break
            hasher.update(chunk)
    return hasher.hexdigest()


def _mtime_epoch(text: str) -> float | None:
    """`2026-12-20T14:03:11Z` → Sekunden; `None`, wenn unlesbar."""
    if not text:
        return None
    try:
        return calendar.timegm(time.strptime(text, "%Y-%m-%dT%H:%M:%SZ"))
    except ValueError:
        return None


def restore(
    repo: Repo,
    snapshot_id: str,
    target: str,
    path: str | None = None,
    force: bool = False,
) -> dict:
    """Dateien aus einem Snapshot zurückholen (Format § 13).

    Pflichtprüfung: Größe und Datei-Hash müssen stimmen, sonst landet die Datei
    als `<name>.corrupt` und der Restore meldet einen Fehler.
    """
    snapshot = None
    for item in repo.snapshots():
        if item.get("id") == snapshot_id:
            snapshot = item
            break
    if snapshot is None:
        raise RepoError("Snapshot %s gibt es nicht." % snapshot_id)
    if snapshot.get("status") != "complete":
        raise RepoError("Snapshot %s ist abgebrochen und keine gültige Sicherung." % snapshot_id)
    manifest = repo.load_manifest(snapshot["manifest"])

    target_root = os.path.abspath(target)
    repo_root = repo.root
    if target_root == repo_root or target_root.startswith(repo_root + os.sep):
        raise RepoError("Das Repo ist nie Restore-Ziel (§ 13).")

    wanted = (path or "").strip("/")
    selected = []
    for entry in manifest.get("files", []):
        relative = entry.get("p", "")
        if not wanted or relative == wanted or relative.startswith(wanted + "/"):
            selected.append(entry)
    if not selected:
        raise RepoError("Kein Eintrag passt zu %r." % (path,))

    written: list[str] = []
    skipped: list[str] = []
    corrupt: list[str] = []
    for entry in selected:
        destination = os.path.join(target_root, entry["p"])
        if "l" in entry:
            os.makedirs(os.path.dirname(destination) or target_root, exist_ok=True)
            if os.path.lexists(destination) and not force:
                skipped.append(entry["p"])
                continue
            if os.path.lexists(destination):
                os.remove(destination)
            os.symlink(entry["l"], destination)
            written.append(entry["p"])
            continue
        os.makedirs(os.path.dirname(destination) or target_root, exist_ok=True)
        if os.path.exists(destination) and not force:
            # Nie stillschweigend überschreiben (Format § 13 Punkt 3).
            skipped.append(entry["p"])
            continue
        hasher = sha256()
        with open(destination, "wb") as handle:
            for block_id in entry.get("b", []):
                data = repo.get_block(block_id)
                handle.write(data)
                hasher.update(data)
            handle.flush()
            os.fsync(handle.fileno())
        written.append(entry["p"])
        if hasher.hexdigest() != entry.get("h"):
            broken = destination + ".corrupt"
            os.replace(destination, broken)
            corrupt.append(entry["p"])
            continue
        epoch = _mtime_epoch(entry.get("m", ""))
        if epoch is not None:
            try:
                os.utime(destination, (epoch, epoch))
            except OSError:
                pass
        mode = entry.get("a")
        if isinstance(mode, int) and mode and os.name == "posix":
            try:
                os.chmod(destination, mode & 0o7777)
            except OSError:
                pass

    result = {
        "snapshot": snapshot_id,
        "target": target_root,
        "written": len(written),
        "skipped": len(skipped),
        "corrupt": corrupt,
        "files": written,
    }
    repo.log_job(
        {
            "job": "restore",
            "snapshot": snapshot_id,
            "target": target_root,
            "status": "error" if corrupt else "complete",
            "written": len(written),
            "skipped": len(skipped),
            "corrupt": corrupt,
        }
    )
    return result


def verify(repo: Repo, deep: bool = True) -> dict:
    """Alle Blöcke lesen, alle Hashes prüfen (Format § 15, § 17 Punkt 4).

    `deep` prüft zusätzlich, dass die Blockliste jeder Datei wieder ihren
    Datei-Hash ergibt – das ist der eigentliche Restore-Test.
    """
    problems: list[dict] = []
    blocks_checked = 0
    cursor = repo.index.execute(
        "SELECT block_id, pack, offset, length, ulen, flags FROM chunks"
    )
    rows = cursor.fetchall()
    for block_id, pack, offset, length, ulen, flags in rows:
        path = os.path.join(repo.packs_dir, pack)
        if not os.path.isfile(path):
            problems.append({"kind": "pack-fehlt", "pack": pack, "block": block_id})
            continue
        try:
            with open(path, "rb") as handle:
                handle.seek(offset)
                header = handle.read(RECORD_HEADER.size)
                if len(header) < RECORD_HEADER.size:
                    raise RepoError("Record-Kopf unlesbar")
                record_length, record_flags = RECORD_HEADER.unpack(header)
                payload = handle.read(record_length)
            if record_flags != flags or len(payload) != length:
                raise RepoError("Record im Pack passt nicht zum Index")
            data = zlib.decompress(payload) if flags & FLAG_DEFLATE else payload
            if len(data) != ulen:
                raise RepoError("Länge nach Dekompression ist %d, erwartet %d" % (len(data), ulen))
            if sha256(data).hexdigest() != block_id:
                raise RepoError("Block-Hash stimmt nicht")
        except (OSError, RepoError, zlib.error) as error:
            problems.append({"kind": "block-fehler", "block": block_id, "pack": pack, "text": str(error)})
            continue
        blocks_checked += 1

    if deep:
        for snapshot in repo.snapshots():
            try:
                manifest = repo.load_manifest(snapshot["manifest"])
            except RepoError as error:
                problems.append({"kind": "manifest-fehlt", "snapshot": snapshot.get("id"), "text": str(error)})
                continue
            for entry in manifest.get("files", []):
                if "l" in entry:
                    continue
                hasher = sha256()
                try:
                    for block_id in entry.get("b", []):
                        hasher.update(repo.get_block(block_id))
                except (RepoError, zlib.error, OSError) as error:
                    problems.append(
                        {"kind": "datei-fehler", "path": entry.get("p"), "text": str(error)}
                    )
                    continue
                if hasher.hexdigest() != entry.get("h"):
                    problems.append(
                        {
                            "kind": "datei-hash",
                            "path": entry.get("p"),
                            "snapshot": snapshot.get("id"),
                            "text": "Datei-Hash weicht ab",
                        }
                    )
    return {
        "blocks": blocks_checked,
        "packs": len(list_packs(repo)),
        "snapshots": len(repo.snapshots()),
        "problems": problems,
        "ok": not problems,
    }


def list_packs(repo: Repo) -> list[dict]:
    cursor = repo.index.execute("SELECT name, bytes, blocks, sealed FROM packs ORDER BY name")
    return [
        {"name": name, "bytes": bytes_written, "blocks": blocks, "sealed": sealed}
        for name, bytes_written, blocks, sealed in cursor.fetchall()
    ]


def rebuild_index(repo: Repo) -> dict:
    """Index aus den Packs rekonstruieren (Format § 9, Notfallweg)."""
    rows: list[tuple[str, str, int, int, int, int]] = []
    packs: list[tuple[str, int, int, str]] = []
    for name in sorted(os.listdir(repo.packs_dir)):
        if not name.endswith(".pack"):
            continue
        path = os.path.join(repo.packs_dir, name)
        blocks = 0
        size = os.path.getsize(path)
        for offset, payload, flags in iter_records(path):
            data = zlib.decompress(payload) if flags & FLAG_DEFLATE else payload
            rows.append((sha256(data).hexdigest(), name, offset, len(payload), len(data), flags))
            blocks += 1
        packs.append((name, size, blocks, local_iso()))
    with repo.index:
        repo.index.execute("DELETE FROM chunks")
        repo.index.execute("DELETE FROM packs")
        repo.index.executemany(
            "INSERT OR REPLACE INTO chunks (block_id, pack, offset, length, ulen, flags)"
            " VALUES (?, ?, ?, ?, ?, ?)",
            rows,
        )
        repo.index.executemany(
            "INSERT OR REPLACE INTO packs (name, bytes, blocks, sealed, created_at)"
            " VALUES (?, ?, ?, 1, ?)",
            packs,
        )
    repo.index.commit()
    repo.log_job({"job": "index-rebuild", "blocks": len(rows), "packs": len(packs)})
    return {"blocks": len(rows), "packs": len(packs)}
