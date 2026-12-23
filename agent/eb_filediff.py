"""Vergleich einer einzelnen Datei zwischen zwei Snapshots (Ticket #15).

Liefert genau das Objekt aus `docs/api.md` → „Datei-Vergleich (nur auf Klick)".
Gelesen wird ausschließlich das Repo (Blöcke über den Index); die Quelle wird
nicht angefasst. Der Zeilenvergleich kommt aus `difflib` (Standardbibliothek),
es wird also nichts installiert.

Grenzen wie im Vertrag: Vorgabe 5 Kontextzeilen, höchstens 200 Zeilen Antwort
(`truncated`), `mode: binary` ohne Zeilen. Zusätzlich: Textdateien über 1 MiB
werden nicht zeilenweise verglichen (dieselbe Grenze wie `DiffFile.
maxTextDiffBytes` in der GUI) – die Antwort bleibt dann `text`, `lines` ist
leer und `truncated` ist `true`.
"""

from __future__ import annotations

import difflib

from eb_repo import Repo, RepoError
from eb_util import ALREADY_COMPRESSED

#: Höchstzahl der Zeilen in der Antwort (`docs/api.md`: 200).
MAX_LINES = 200

#: Vorgabe für Kontextzeilen vor und nach jeder Änderung (`docs/api.md`: 5).
DEFAULT_CONTEXT = 5

#: Grenze für den Textvergleich – dieselbe wie in der Oberfläche.
MAX_TEXT_BYTES = 1 << 20

#: So viel wird geprüft, um Binärdateien an NUL-Bytes zu erkennen.
SNIFF_BYTES = 8192


class PathNotFound(RepoError):
    """Pfad gibt es in keinem der beiden Stände (`404 PATH_NOT_FOUND`)."""


def _snapshot(repo: Repo, snapshot_id: str | None) -> dict:
    """Snapshot laden – nur `complete`-Stände sind vergleichbar (Format § 11)."""
    if not snapshot_id:
        raise RepoError("Kein Snapshot angegeben.")
    for item in repo.snapshots():
        if item.get("id") == snapshot_id:
            if item.get("status") != "complete":
                raise RepoError(
                    "Snapshot %s ist abgebrochen und keine gültige Sicherung."
                    % snapshot_id
                )
            return item
    raise RepoError("Snapshot %s gibt es nicht." % snapshot_id)


def _manifest_files(repo: Repo, snapshot: dict | None) -> dict[str, dict]:
    """Dateien eines Snapshots als `{Pfad: Eintrag}`; ohne Snapshot leer."""
    if snapshot is None:
        return {}
    manifest = repo.load_manifest(snapshot["manifest"])
    result: dict[str, dict] = {}
    for entry in manifest.get("files", []) or []:
        path = entry.get("p")
        if isinstance(path, str) and path:
            result[path] = entry
    return result


def _read_entry(repo: Repo, entry: dict | None) -> bytes | None:
    """Dateiinhalt aus den Blöcken des Manifests zusammensetzen.

    Ein Symlink hat keine Blöcke – sein „Inhalt" ist das Ziel (Format § 10).
    """
    if entry is None:
        return None
    link = entry.get("l")
    if isinstance(link, str):
        return link.encode("utf-8")
    chunks = bytearray()
    for block_id in entry.get("b", []) or []:
        chunks.extend(repo.get_block(block_id))
    return bytes(chunks)


def _looks_binary(path: str, data: bytes) -> bool:
    """Binärdatei? Endung, NUL-Byte oder nicht als UTF-8 lesbar."""
    extension = path.rsplit(".", 1)[-1].lower() if "." in path else ""
    if extension and extension in ALREADY_COMPRESSED:
        return True
    if b"\0" in data[:SNIFF_BYTES]:
        return True
    try:
        data.decode("utf-8")
    except UnicodeDecodeError:
        return True
    return False


def _diff_lines(
    old_text: str, new_text: str, context: int
) -> tuple[list[dict], bool]:
    """Zeilenvergleich mit Kontext – `(Zeilen, gekürzt?)`.

    `op`: `" "` Kontext, `"-"` nur alt, `"+"` nur neu (`docs/api.md`).
    Geschnitten wird erst am Ende, damit `truncated` die Wahrheit sagt.
    """
    old_lines = old_text.splitlines()
    new_lines = new_text.splitlines()
    matcher = difflib.SequenceMatcher(None, old_lines, new_lines, autojunk=False)
    produced: list[dict] = []
    for group in matcher.get_grouped_opcodes(context):
        for tag, i1, i2, j1, j2 in group:
            if tag == "equal":
                for offset in range(i2 - i1):
                    produced.append(
                        {
                            "op": " ",
                            "old_line": i1 + offset + 1,
                            "new_line": j1 + offset + 1,
                            "text": old_lines[i1 + offset],
                        }
                    )
                continue
            if tag in ("delete", "replace"):
                for index in range(i1, i2):
                    produced.append(
                        {
                            "op": "-",
                            "old_line": index + 1,
                            "new_line": None,
                            "text": old_lines[index],
                        }
                    )
            if tag in ("insert", "replace"):
                for index in range(j1, j2):
                    produced.append(
                        {
                            "op": "+",
                            "old_line": None,
                            "new_line": index + 1,
                            "text": new_lines[index],
                        }
                    )
    return produced[:MAX_LINES], len(produced) > MAX_LINES


def _side(entry: dict | None) -> dict | None:
    """Größe und Datum eines Standes (`docs/api.md`: `old`/`new`)."""
    if entry is None:
        return None
    return {"size_bytes": entry.get("s"), "modified_at": entry.get("m")}


def diff_file(
    repo: Repo,
    snapshot_id: str,
    path: str,
    against: str | None = None,
    context: int = DEFAULT_CONTEXT,
) -> dict:
    """Eine Datei zwischen zwei Ständen vergleichen.

    `against` fehlt → der Vorgänger des Snapshots (`parent`) wird genommen; ist
    auch der leer (erster Snapshot), gilt die Datei als neu.
    """
    context = max(0, int(context))
    new_snapshot = _snapshot(repo, snapshot_id)
    against_id = against or new_snapshot.get("parent")
    old_snapshot = _snapshot(repo, against_id) if against_id else None

    relative = str(path or "").strip("/")
    if not relative:
        raise PathNotFound("Kein Pfad angegeben.")
    new_entry = _manifest_files(repo, new_snapshot).get(relative)
    old_entry = (
        _manifest_files(repo, old_snapshot).get(relative) if old_snapshot else None
    )
    if new_entry is None and old_entry is None:
        raise PathNotFound("Pfad %r gibt es in keinem der beiden Stände." % relative)

    old_data = _read_entry(repo, old_entry)
    new_data = _read_entry(repo, new_entry)
    result: dict = {
        "path": relative,
        "from_snapshot_id": old_snapshot.get("id") if old_snapshot else None,
        "to_snapshot_id": new_snapshot.get("id"),
        "context": context,
        "old": _side(old_entry),
        "new": _side(new_entry),
        "mode": "text",
        "lines": [],
        "truncated": False,
    }

    samples = [data for data in (old_data, new_data) if data is not None]
    if any(_looks_binary(relative, data) for data in samples):
        result["mode"] = "binary"
        return result
    if any(len(data) > MAX_TEXT_BYTES for data in samples):
        # Zu groß für einen Zeilenvergleich – die Oberfläche zeigt nur Metadaten.
        result["truncated"] = True
        return result

    old_text = old_data.decode("utf-8") if old_data is not None else ""
    new_text = new_data.decode("utf-8") if new_data is not None else ""
    lines, truncated = _diff_lines(old_text, new_text, context)
    result["lines"] = lines
    result["truncated"] = truncated
    return result
