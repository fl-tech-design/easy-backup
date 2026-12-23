"""Kleine Helfer ohne Wissen über das Repo (Zeit, Größen, Hashes).

Nur Standardbibliothek – gilt für das ganze `agent/`-Paket
(`docs/format.md` § 17 Punkt 9).
"""

from __future__ import annotations

import hashlib
import os
from datetime import datetime, timezone

#: Lesegröße beim Hashen/Schneiden von Dateien (1 MiB, wie die Blockgröße).
READ_SIZE = 1 << 20


def utc_iso(ts: float | None = None) -> str:
    """Zeitstempel als ISO 8601 in UTC mit `Z` (Format § 10, Feld `m`)."""
    dt = datetime.fromtimestamp(ts, tz=timezone.utc) if ts is not None else datetime.now(timezone.utc)
    return dt.strftime("%Y-%m-%dT%H:%M:%SZ")


def local_iso(now: datetime | None = None) -> str:
    """Zeitstempel mit lokalem Zeitzonen-Offset (Format § 4/§ 11, `created_at`)."""
    dt = now or datetime.now().astimezone()
    if dt.tzinfo is None:
        dt = dt.astimezone()
    return dt.isoformat(timespec="seconds")


def snapshot_id(now: datetime | None = None) -> str:
    """Snapshot-Kennung: lokale Zeit, sekundengenau (Format § 11, Feld `id`)."""
    dt = now or datetime.now()
    return dt.strftime("%Y-%m-%dT%H%M%S")


def human_bytes(count: int) -> str:
    """Bytes für die Anzeige – bewusst grob, es geht um Lesbarkeit."""
    value = float(count)
    for unit in ("B", "KiB", "MiB", "GiB", "TiB"):
        if value < 1024 or unit == "TiB":
            return ("%d %s" % (value, unit)) if unit == "B" else ("%.1f %s" % (value, unit))
        value /= 1024.0
    return "%.1f TiB" % value


def sha256_file(path: str, size: int | None = None) -> str:
    """SHA-256 über die ganze Datei (Format § 6 Punkt 4).

    `size` dient nur der Absicherung: Wenn die Datei zwischen Scan und Lesen
    wächst, wird das nicht stillschweigend übergangen.
    """
    hasher = hashlib.sha256()
    read = 0
    with open(path, "rb") as handle:
        while True:
            chunk = handle.read(READ_SIZE)
            if not chunk:
                break
            read += len(chunk)
            hasher.update(chunk)
    if size is not None and read != size:
        raise OSError("Datei hat sich während des Lesens geändert: %s" % path)
    return hasher.hexdigest()


def mode_of(path: str) -> int:
    """Attribut-/Moduswert für das Manifest; 0, wenn nicht ermittelbar."""
    try:
        return os.stat(path).st_mode
    except OSError:
        return 0


#: Endungen, bei denen gar nicht erst komprimiert wird (Format § 8).
ALREADY_COMPRESSED = frozenset(
    """
    jpg jpeg png webp heic gif mp4 mov mkv avi m4v mp3 m4a aac ogg opus flac
    zip 7z rar gz bz2 xz pdf docx xlsx pptx
    """.split()
)


def compression_worthwhile(path: str) -> bool:
    """`False` für bereits komprimierte Dateitypen – spart nur Rechenzeit."""
    extension = os.path.splitext(path)[1].lower().lstrip(".")
    return extension not in ALREADY_COMPRESSED
