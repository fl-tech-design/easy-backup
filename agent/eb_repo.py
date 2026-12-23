"""Das Repository: `repo.json`, Sperre, Pack-Dateien und Index.

Maßgeblich ist `docs/format.md` § 3–9. Es gibt hier **keine** zweite Fassung der
Regeln, sondern die Umsetzung; bei Zweifeln gilt das Dokument.
"""

from __future__ import annotations

import json
import os
import socket
import sqlite3
import struct
import time
import zlib
from hashlib import sha256

from eb_util import local_iso

#: Feste Größen des Formats v1 (Format § 4).
FORMAT_VERSION = 1
BLOCK_SIZE = 1 << 20
PACK_MAX_BYTES = 1 << 30
KIND = "easybackup-repo"

#: Ein Record im Pack: 4 Byte Länge (LE), 1 Byte Flags, dann Payload (§ 7).
RECORD_HEADER = struct.Struct("<IB")
FLAG_DEFLATE = 1
COMPRESSION_LEVEL = 6
COMPRESSION_MIN_GAIN = 0.9  # nur speichern, wenn < 90 % der Originalgröße (§ 8)

#: Sperre gilt als verwaist, wenn der Prozess nicht mehr lebt (§ 9).
LOCK_STALE_SECONDS = 12 * 3600

SCHEMA = """
CREATE TABLE IF NOT EXISTS chunks (
  block_id TEXT PRIMARY KEY,
  pack     TEXT NOT NULL,
  offset   INTEGER NOT NULL,
  length   INTEGER NOT NULL,
  ulen     INTEGER NOT NULL,
  flags    INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS chunks_pack ON chunks(pack);
CREATE TABLE IF NOT EXISTS packs (
  name       TEXT PRIMARY KEY,
  bytes      INTEGER NOT NULL,
  blocks     INTEGER NOT NULL,
  sealed     INTEGER NOT NULL,
  created_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
"""


class RepoError(RuntimeError):
    """Fachlicher Fehler im Repo – der Aufrufer muss ihn melden (§ 15)."""


class RepoLocked(RepoError):
    """Ein anderer Prozess schreibt gerade (§ 9)."""


def pack_name(number: int) -> str:
    """`1` → `0001.pack` (Format § 7: 4-stellige laufende Nummer)."""
    return "%04d.pack" % number


def iter_records(path: str):
    """Records eines Packs lesen: `(offset, payload, flags)`.

    Ein abgeschnittener Record am Ende wird **verworfen**, nicht als Fehler
    behandelt (Format § 7/§ 15) – er kann nur durch einen Abbruch entstehen.
    """
    size = os.path.getsize(path)
    with open(path, "rb") as handle:
        offset = 0
        while offset + RECORD_HEADER.size <= size:
            handle.seek(offset)
            header = handle.read(RECORD_HEADER.size)
            if len(header) < RECORD_HEADER.size:
                break
            length, flags = RECORD_HEADER.unpack(header)
            if offset + RECORD_HEADER.size + length > size:
                break  # abgeschnitten → ignorieren
            payload = handle.read(length)
            if len(payload) < length:
                break
            yield offset, payload, flags
            offset += RECORD_HEADER.size + length


class PackWriter:
    """Schreibt Records in ein Pack und versiegelt es mit `fsync` (Format § 7).

    Reihenfolge laut Format: **Pack → fsync → Index-Commit → Snapshot.** Die
    Index-Einträge werden deshalb erst beim Versiegeln geschrieben; ein Pack,
    das nicht versiegelt ist, ist für den Index nicht vorhanden.
    """

    def __init__(self, repo: "Repo") -> None:
        self.repo = repo
        self.number = repo.next_pack_number()
        self.name = pack_name(self.number)
        self.path = os.path.join(repo.packs_dir, self.name)
        self.handle = open(self.path, "wb")
        self.bytes = 0
        self.blocks = 0
        self._pending: list[tuple[str, int, int, int, int]] = []
        #: Schon in diesem (noch offenen) Pack geschriebene Blöcke.
        self.pending_ids: set[str] = set()

    def append(self, payload: bytes, flags: int) -> int:
        """Record anhängen und die Byte-Position des Kopfes zurückgeben."""
        offset = self.bytes
        self.handle.write(RECORD_HEADER.pack(len(payload), flags))
        self.handle.write(payload)
        self.bytes += RECORD_HEADER.size + len(payload)
        self.blocks += 1
        return offset

    def note(self, block_id: str, offset: int, length: int, ulen: int, flags: int) -> None:
        self._pending.append((block_id, offset, length, ulen, flags))
        self.pending_ids.add(block_id)

    def full(self) -> bool:
        """Pack hat `pack_max_bytes` erreicht (§ 7)."""
        return self.bytes >= PACK_MAX_BYTES

    def seal(self) -> None:
        """Pack schließen, `fsync`, danach Index-Einträge schreiben."""
        if self.handle.closed:
            return
        self.handle.flush()
        os.fsync(self.handle.fileno())
        self.handle.close()
        if not self._pending:
            # Leeres Pack bleibt als Datei, kommt aber nicht in den Index.
            self.repo._index_pack(self.name, self.bytes, 0)
            return
        with self.repo.index:
            self.repo.index.executemany(
                "INSERT OR REPLACE INTO chunks (block_id, pack, offset, length, ulen, flags)"
                " VALUES (?, ?, ?, ?, ?, ?)",
                [(b, self.name, o, l, u, f) for (b, o, l, u, f) in self._pending],
            )
        self.repo.index.commit()
        self.repo._index_pack(self.name, self.bytes, len(self._pending))
        self._pending.clear()
        self.pending_ids.clear()


class Repo:
    """Ein Repo auf der Platte – lokal, egal ob Windows- oder Linux-Pfad."""

    def __init__(self, root: str) -> None:
        self.root = os.path.abspath(root)
        self.meta_path = os.path.join(self.root, "repo.json")
        self.lock_path = os.path.join(self.root, "repo.lock")
        self.packs_dir = os.path.join(self.root, "packs")
        self.index_dir = os.path.join(self.root, "index")
        self.index_path = os.path.join(self.index_dir, "index.db")
        self.snapshots_dir = os.path.join(self.root, "snapshots")
        self.manifests_dir = os.path.join(self.root, "manifests")
        self.cache_dir = os.path.join(self.root, "cache")
        self.logs_dir = os.path.join(self.root, "logs")
        self.data: dict = {}
        self.index: sqlite3.Connection | None = None
        self._writer: PackWriter | None = None
        self._locked = False
        self.load()

    # ----------------------------------------------------------------- Laden

    def load(self) -> None:
        if not os.path.isfile(self.meta_path):
            raise RepoError(
                "Kein Repo unter %s – dort fehlt repo.json (init nötig)." % self.root
            )
        with open(self.meta_path, "r", encoding="utf-8") as handle:
            try:
                self.data = json.load(handle)
            except json.JSONDecodeError as error:
                raise RepoError("repo.json ist unlesbar: %s" % error)
        if self.data.get("kind") != KIND:
            raise RepoError(
                "Verzeichnis ist kein Easy-Backup-Repo (kind=%r)." % self.data.get("kind")
            )
        version = self.data.get("format_version")
        if version != FORMAT_VERSION:
            # Format § 1: unbekannte Version wird nicht beschrieben (Exit 3).
            raise RepoError(
                "Repo-Version %r wird von diesem Motor nicht unterstützt." % (version,)
            )
        if self.data.get("block_size") != BLOCK_SIZE:
            raise RepoError(
                "Blockgröße %r passt nicht zu Format v1 (%d)."
                % (self.data.get("block_size"), BLOCK_SIZE)
            )

    @property
    def motor_version(self) -> str:
        return str(self.data.get("motor_version", "0.0.0"))

    @classmethod
    def init(cls, root: str, motor_version: str) -> "Repo":
        """Repo anlegen (Format § 3/§ 4). Ein vorhandenes Repo bleibt unberührt."""
        root = os.path.abspath(root)
        if os.path.exists(os.path.join(root, "repo.json")):
            raise RepoError("Unter %s liegt bereits ein Repo (repo.json)." % root)
        os.makedirs(root, exist_ok=True)
        for directory in ("packs", "index", "snapshots", "manifests", "cache", "logs"):
            os.makedirs(os.path.join(root, directory), exist_ok=True)
        payload = {
            "format_version": FORMAT_VERSION,
            "kind": KIND,
            "block_size": BLOCK_SIZE,
            "hash": "sha256",
            "compression": ["raw", "deflate"],
            "enc": "none",
            "pack_max_bytes": PACK_MAX_BYTES,
            "created_at": local_iso(),
            "motor_version": motor_version,
        }
        with open(os.path.join(root, "repo.json"), "w", encoding="utf-8") as handle:
            json.dump(payload, handle, indent=2, ensure_ascii=False)
            handle.write("\n")
            handle.flush()
            os.fsync(handle.fileno())
        repo = cls(root)
        repo.connect()
        with repo.index:
            repo.index.executemany(
                "INSERT OR REPLACE INTO meta (key, value) VALUES (?, ?)",
                [("schema_version", "1"), ("last_snapshot", ""), ("last_prune", "")],
            )
        repo.index.commit()
        return repo

    # ---------------------------------------------------------------- Sperre

    def lock(self) -> None:
        """Schreib-Sperre setzen (Format § 9)."""
        if os.path.exists(self.lock_path):
            owner = self._read_lock()
            if owner and self._lock_is_stale(owner):
                self._append_warning(
                    "verwaiste Sperre übernommen (pid=%s host=%s)."
                    % (owner.get("pid"), owner.get("host"))
                )
                os.remove(self.lock_path)
            else:
                if owner:
                    raise RepoLocked(
                        "Repo ist gesperrt durch pid=%s auf %s seit %s."
                        % (owner.get("pid"), owner.get("host"), owner.get("started"))
                    )
                raise RepoLocked("Repo ist gesperrt (repo.lock vorhanden, unlesbar).")
        payload = {
            "pid": os.getpid(),
            "host": socket.gethostname(),
            "started": local_iso(),
        }
        with open(self.lock_path, "w", encoding="utf-8") as handle:
            json.dump(payload, handle, ensure_ascii=False)
            handle.flush()
            os.fsync(handle.fileno())
        self._locked = True

    def unlock(self) -> None:
        if self._locked and os.path.exists(self.lock_path):
            os.remove(self.lock_path)
        self._locked = False

    def _read_lock(self) -> dict | None:
        try:
            with open(self.lock_path, "r", encoding="utf-8") as handle:
                data = json.load(handle)
        except (OSError, json.JSONDecodeError):
            return None
        return data if isinstance(data, dict) else None

    def _lock_is_stale(self, owner: dict) -> bool:
        """Läuft der Sperrende noch? Wenn nicht, darf die Sperre übernommen werden."""
        pid = owner.get("pid")
        if owner.get("host") != socket.gethostname() or not isinstance(pid, int):
            # Fremder Rechner/PID nicht prüfbar → das Alter entscheidet.
            return self._lock_age() > LOCK_STALE_SECONDS
        if os.name == "posix":
            try:
                os.kill(pid, 0)
            except ProcessLookupError:
                return True
            except PermissionError:
                return False
            except OSError:
                return self._lock_age() > LOCK_STALE_SECONDS
            return False
        # Windows: kein zuverlässiges „läuft noch?" ohne Fremdpaket → Alter.
        return self._lock_age() > LOCK_STALE_SECONDS

    def _lock_age(self) -> float:
        try:
            return time.time() - os.path.getmtime(self.lock_path)
        except OSError:
            return 0.0

    def _append_warning(self, text: str) -> None:
        """Hinweis ins Lauf-Log – ein übernommenes Schloss bleibt sichtbar."""
        try:
            os.makedirs(self.logs_dir, exist_ok=True)
            with open(os.path.join(self.logs_dir, "jobs.jsonl"), "a", encoding="utf-8") as handle:
                handle.write(json.dumps({"time": local_iso(), "warning": text}) + "\n")
        except OSError:
            pass

    # ----------------------------------------------------------------- Index

    def connect(self) -> None:
        os.makedirs(self.index_dir, exist_ok=True)
        connection = sqlite3.connect(self.index_path)
        connection.execute("PRAGMA journal_mode=WAL")
        connection.execute("PRAGMA synchronous=FULL")
        connection.executescript(SCHEMA)
        connection.commit()
        self.index = connection

    def close(self) -> None:
        if self._writer is not None:
            self._writer.seal()
            self._writer = None
        # Eine eigene Sperre darf ein Prozess nie zurücklassen (Format § 9).
        self.unlock()
        if self.index is not None:
            self.index.commit()
            self.index.close()
            self.index = None

    # ------------------------------------------------------------------ Packs

    def next_pack_number(self) -> int:
        highest = 0
        if os.path.isdir(self.packs_dir):
            for name in os.listdir(self.packs_dir):
                if name.endswith(".pack"):
                    try:
                        highest = max(highest, int(name[:4]))
                    except ValueError:
                        continue
        return highest + 1

    def _index_pack(self, name: str, bytes_written: int, blocks: int) -> None:
        with self.index:
            self.index.execute(
                "INSERT OR REPLACE INTO packs (name, bytes, blocks, sealed, created_at)"
                " VALUES (?, ?, ?, 1, ?)",
                (name, bytes_written, blocks, local_iso()),
            )
        self.index.commit()

    def writer(self) -> PackWriter:
        if self._writer is None:
            self._writer = PackWriter(self)
        return self._writer

    def seal_packs(self) -> None:
        if self._writer is not None:
            self._writer.seal()
            self._writer = None

    # ----------------------------------------------------------------- Blöcke

    def has_block(self, block_id: str) -> bool:
        """Im Index **oder** im gerade offenen Pack vorhanden?

        Der zweite Teil ist entscheidend: Einträge eines noch nicht
        versiegelten Packs stehen noch nicht im Index (Format § 7), wurden aber
        in diesem Lauf schon geschrieben. Ohne diese Prüfung würde derselbe
        Block innerhalb eines Laufs mehrfach abgelegt.
        """
        if self._writer is not None and block_id in self._writer.pending_ids:
            return True
        cursor = self.index.execute("SELECT 1 FROM chunks WHERE block_id = ?", (block_id,))
        return cursor.fetchone() is not None

    def put_block(self, data: bytes, compressible: bool = True) -> tuple[str, bool]:
        """Block speichern – oder nur melden, dass er bekannt ist (Format § 6).

        Reihenfolge ist bindend: **lesen → hashen → Index fragen → nur wenn
        unbekannt komprimieren/schreiben.**
        """
        block_id = sha256(data).hexdigest()
        if self.has_block(block_id):
            return block_id, False
        flags = 0
        payload = data
        if compressible and data:
            squeezed = zlib.compress(data, COMPRESSION_LEVEL)
            if len(squeezed) < len(data) * COMPRESSION_MIN_GAIN:
                payload, flags = squeezed, FLAG_DEFLATE
        writer = self.writer()
        if writer.full():
            writer.seal()
            writer = self.writer()
        offset = writer.append(payload, flags)
        writer.note(block_id, offset, len(payload), len(data), flags)
        if writer.full():
            writer.seal()
        return block_id, True

    def block_row(self, block_id: str) -> tuple[str, int, int, int, int]:
        cursor = self.index.execute(
            "SELECT pack, offset, length, ulen, flags FROM chunks WHERE block_id = ?",
            (block_id,),
        )
        row = cursor.fetchone()
        if row is None:
            raise RepoError("Block %s ist im Index nicht vorhanden." % block_id)
        return row[0], row[1], row[2], row[3], row[4]

    def get_block(self, block_id: str) -> bytes:
        """Block lesen und prüfen (§ 8: dekomprimierte Länge muss `ulen` sein)."""
        pack, offset, length, ulen, flags = self.block_row(block_id)
        path = os.path.join(self.packs_dir, pack)
        if not os.path.isfile(path):
            raise RepoError("Pack %s fehlt (Block %s)." % (pack, block_id))
        with open(path, "rb") as handle:
            handle.seek(offset)
            header = handle.read(RECORD_HEADER.size)
            if len(header) < RECORD_HEADER.size:
                raise RepoError("Record-Kopf von Block %s ist unlesbar." % block_id)
            record_length, record_flags = RECORD_HEADER.unpack(header)
            payload = handle.read(record_length)
        if len(payload) != length:
            raise RepoError(
                "Block %s ist im Pack kürzer als im Index (%d < %d)."
                % (block_id, len(payload), length)
            )
        if record_flags != flags:
            raise RepoError("Block %s: Flags im Pack und Index weichen ab." % block_id)
        data = zlib.decompress(payload) if flags & FLAG_DEFLATE else payload
        if len(data) != ulen:
            raise RepoError(
                "Block %s ist beschädigt: %d statt %d Bytes." % (block_id, len(data), ulen)
            )
        return data

    # ------------------------------------------------------------ Hilfsdateien

    def write_json(self, directory: str, name: str, payload: dict) -> str:
        path = os.path.join(directory, name)
        os.makedirs(directory, exist_ok=True)
        with open(path, "w", encoding="utf-8") as handle:
            json.dump(payload, handle, indent=2, ensure_ascii=False)
            handle.write("\n")
            handle.flush()
            os.fsync(handle.fileno())
        return path

    def read_json(self, path: str) -> dict:
        with open(path, "r", encoding="utf-8") as handle:
            return json.load(handle)

    def log_job(self, entry: dict) -> None:
        entry = dict(entry)
        entry.setdefault("time", local_iso())
        os.makedirs(self.logs_dir, exist_ok=True)
        with open(os.path.join(self.logs_dir, "jobs.jsonl"), "a", encoding="utf-8") as handle:
            handle.write(json.dumps(entry, ensure_ascii=False) + "\n")
            handle.flush()
            os.fsync(handle.fileno())

    def snapshots(self) -> list[dict]:
        """Alle Snapshots, neueste zuerst (§ 11)."""
        result = []
        if not os.path.isdir(self.snapshots_dir):
            return result
        for name in sorted(os.listdir(self.snapshots_dir), reverse=True):
            if not name.endswith(".json"):
                continue
            try:
                result.append(self.read_json(os.path.join(self.snapshots_dir, name)))
            except (OSError, json.JSONDecodeError):
                continue
        return result

    def manifest_path(self, manifest_id: str) -> str:
        return os.path.join(self.manifests_dir, "%s.json" % manifest_id)

    def load_manifest(self, manifest_id: str) -> dict:
        path = self.manifest_path(manifest_id)
        if not os.path.isfile(path):
            raise RepoError("Manifest %s fehlt." % manifest_id)
        return self.read_json(path)

    def last_complete_snapshot(self, source: str) -> dict | None:
        """Letzter `complete`-Snapshot derselben Quelle (Format § 12/§ 11)."""
        for snapshot in self.snapshots():
            if snapshot.get("status") != "complete":
                continue
            if snapshot.get("source") == source:
                return snapshot
        return None

    def free_bytes(self) -> int:
        """Freier Platz am Repo-Ort – vor dem Lauf prüfen (§ 15)."""
        try:
            import shutil

            return shutil.disk_usage(self.root).free
        except OSError:
            return 0
