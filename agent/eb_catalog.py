"""Katalog für die Oberfläche (Ticket #11).

Der Katalog beantwortet **nur aus dem Repo** zwei Fragen: *Wann wurde welche
Quelle zuletzt gesichert – mit welchen Zahlen?* und *was hat sich dabei
geändert?* Dafür werden `snapshots/*.json` und `manifests/*.json` gelesen; die
Quelle selbst wird **nicht** angefasst (kein Scan, kein Hashen, kein Schreiben).
Das ist der Unterschied zum Befehl `diff`, der die Quelle live scannt.

Feldnamen und Bedeutung folgen `docs/api.md` (`GET /sources/{id}/status` und
`GET /snapshots/{id}/diff`). Fehlende Angaben bleiben `None` – es wird nichts
geraten (`docs/api.md`: „Fehlende Felder → Client zeigt ‚unbekannt'").
"""

from __future__ import annotations

from eb_repo import Repo, RepoError

#: Höchstzahl der Änderungen je Quelle in `entries`. `counts` bleibt davon
#: unberührt; `truncated` sagt, ob gekürzt wurde (`docs/api.md`).
MAX_ENTRIES = 500

#: Länge der Snapshot-Kennung ohne Zusatz (`2026-12-23T205309`, Format § 11).
_ID_BASE_LENGTH = 17


def order_key(snapshot: dict) -> tuple[str, int]:
    """Sortierschlüssel eines Snapshots – älter → kleiner.

    Zwei Sicherungen in derselben Sekunde bekommen `…-2`, `…-3` (siehe
    `eb_engine.backup`). Nach Dateinamen sortiert stünde `…-2` **vor** der
    älteren Fassung, deshalb wird hier die Kennung selbst ausgewertet.
    """
    ident = str(snapshot.get("id") or "")
    base = ident[:_ID_BASE_LENGTH]
    rest = ident[_ID_BASE_LENGTH:]
    suffix = 1
    if rest.startswith("-") and rest[1:].isdigit():
        suffix = int(rest[1:])
    return base, suffix



def manifest_files(manifest: dict) -> dict[str, dict]:
    """Dateien eines Manifests als `{Pfad: Eintrag}` (Format § 10, Feld `p`)."""
    result: dict[str, dict] = {}
    for item in manifest.get("files", []) or []:
        path = item.get("p")
        if isinstance(path, str) and path:
            result[path] = item
    return result


def _changed_before(after: dict, before: dict) -> bool:
    """Inhaltlich anders? Maßgeblich sind die Hashes, Größe/Datum als Rückfall."""
    hash_after = after.get("h")
    hash_before = before.get("h")
    if hash_after and hash_before:
        return hash_after != hash_before
    return after.get("s") != before.get("s") or after.get("m") != before.get("m")


def diff_manifests(before: dict, after: dict) -> list[dict]:
    """Änderungen zwischen zwei Manifesten – rein rechnerisch, ohne Quelle.

    Reihenfolge: `new`, `changed`, `deleted`, je Gruppe nach Pfad sortiert –
    gleiche Bedeutung wie `docs/api.md` → „Diff". `is_text` bleibt `None`
    (unbekannt), weil das Manifest keine Dateiart kennt.
    """
    before_files = manifest_files(before)
    after_files = manifest_files(after)
    new: list[dict] = []
    changed: list[dict] = []
    deleted: list[dict] = []
    for path in sorted(after_files):
        entry = after_files[path]
        old = before_files.get(path)
        if old is None:
            new.append(
                {
                    "change": "new",
                    "path": path,
                    "old_size_bytes": None,
                    "new_size_bytes": entry.get("s"),
                    "old_modified_at": None,
                    "new_modified_at": entry.get("m"),
                    "is_text": None,
                }
            )
            continue
        if _changed_before(entry, old):
            changed.append(
                {
                    "change": "changed",
                    "path": path,
                    "old_size_bytes": old.get("s"),
                    "new_size_bytes": entry.get("s"),
                    "old_modified_at": old.get("m"),
                    "new_modified_at": entry.get("m"),
                    "is_text": None,
                }
            )
    for path in sorted(before_files):
        if path in after_files:
            continue
        old = before_files[path]
        deleted.append(
            {
                "change": "deleted",
                "path": path,
                "old_size_bytes": old.get("s"),
                "new_size_bytes": None,
                "old_modified_at": old.get("m"),
                "new_modified_at": None,
                "is_text": None,
            }
        )
    return new + changed + deleted



def _duration_ms(stats: dict) -> int | None:
    """`duration_s` (Sekunden) → ganze Millisekunden, wie `docs/api.md` sie will."""
    seconds = stats.get("duration_s")
    if not isinstance(seconds, (int, float)):
        return None
    return int(round(float(seconds) * 1000))


def _last_snapshot_block(snapshot: dict) -> dict:
    """Der letzte `complete`-Snapshot in der Form von `GET /sources/{id}/status`."""
    stats = snapshot.get("stats", {}) or {}
    return {
        "id": snapshot.get("id"),
        "time": snapshot.get("time"),
        "status": snapshot.get("status"),
        "files_total": stats.get("files"),
        "bytes_total": stats.get("bytes"),
        "new_files": stats.get("files_new"),
        "changed_files": stats.get("files_changed"),
        "deleted_files": stats.get("files_deleted"),
        "blocks_new": stats.get("blocks_new"),
        "bytes_new": stats.get("bytes_new"),
        "duration_ms": _duration_ms(stats),
    }


def _changes_block(snapshot: dict) -> dict | None:
    """Zahlen des Laufs (`changes_since_last`); `None`, wenn nichts bekannt ist."""
    stats = snapshot.get("stats", {}) or {}
    values = {
        "new": stats.get("files_new"),
        "changed": stats.get("files_changed"),
        "deleted": stats.get("files_deleted"),
    }
    if any(value is None for value in values.values()):
        return None
    return values


def _parent_manifest(repo: Repo, snapshot: dict, snapshots_of_source: list[dict]) -> dict:
    """Manifest des vorherigen Snapshots **derselben** Quelle.

    Erster Snapshot (kein `parent`) → leeres Manifest, damit alle Dateien als
    `new` erscheinen. Ist der Vorgänger benannt, aber nicht lesbar, gibt es
    **keinen** Ersatz – dann meldet der Aufrufer `entries_unknown`.
    """
    parent_id = snapshot.get("parent")
    if not parent_id:
        return {"files": []}
    for candidate in snapshots_of_source:
        if candidate.get("id") == parent_id:
            manifest_id = candidate.get("manifest")
            if not manifest_id:
                raise RepoError("Snapshot %s nennt kein Manifest." % parent_id)
            return repo.load_manifest(manifest_id)
    raise RepoError("Vorgänger-Snapshot %s fehlt im Repo." % parent_id)


def source_entry(
    repo: Repo,
    source: str,
    snapshots: list[dict],
    max_entries: int = MAX_ENTRIES,
) -> dict:
    """Ein Katalog-Eintrag für genau eine Quelle (neueste Snapshots zuerst)."""
    complete = [item for item in snapshots if item.get("status") == "complete"]
    last = complete[0] if complete else None
    entry: dict = {
        "source": source,
        "tag": (last or snapshots[0]).get("tag"),
        "snapshot_count": len(snapshots),
        "last_snapshot": _last_snapshot_block(last) if last else None,
        "changes_since_last": _changes_block(last) if last else None,
        "entries": [],
        "truncated": False,
        "entries_unknown": False,
    }
    if last is None:
        return entry
    manifest_id = last.get("manifest")
    if not manifest_id:
        entry["entries_unknown"] = True
        return entry
    try:
        after = repo.load_manifest(manifest_id)
        before = _parent_manifest(repo, last, snapshots)
    except (RepoError, OSError, ValueError):
        entry["entries_unknown"] = True
        return entry
    entries = diff_manifests(before, after)
    entry["truncated"] = len(entries) > max_entries
    entry["entries"] = entries[:max_entries]
    return entry


def build_catalog(repo: Repo, max_entries: int = MAX_ENTRIES) -> dict:
    """Katalog aller Quellen im Repo – je Quelle ein Eintrag, nach Pfad sortiert."""
    grouped: dict[str, list[dict]] = {}
    for snapshot in repo.snapshots():
        source = snapshot.get("source")
        if not isinstance(source, str) or not source:
            continue
        grouped.setdefault(source, []).append(snapshot)
    for items in grouped.values():
        items.sort(key=order_key, reverse=True)  # neueste zuerst
    return {
        "repo": repo.root,
        "format_version": repo.data.get("format_version"),
        "sources": [
            source_entry(repo, source, grouped[source], max_entries)
            for source in sorted(grouped)
        ],
    }
