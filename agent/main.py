"""Easy Backup – Motor (Engine) und CLI.

Baut das Repo nach `docs/format.md` v1. Nur Standardbibliothek, damit es auf
Windows (Python 3.9) und Linux (Python 3.12) ohne Installation läuft.

Beispiele:
    python main.py --version
    python main.py init   --repo /home/tohan/easy-backup-repo
    python main.py backup --repo /home/tohan/easy-backup-repo \\
                          --source /home/tohan/project_easy_backup/testdata/Testordner1 \\
                          --tag testordner1 --remote aihq01-server-host:/E:/Backup 01
"""

from __future__ import annotations

import argparse
import json
import sys

from eb_catalog import build_catalog
from eb_engine import DEFAULT_EXCLUDES, backup, diff, rebuild_index, restore, verify
from eb_filediff import DEFAULT_CONTEXT, MAX_LINES, PathNotFound, diff_file
from eb_repo import Repo, RepoError, RepoLocked
from eb_setup import SetupError, setup as setup_ssh
from eb_transfer import TransferError, collect_files, pull, push, split_remote
from eb_targets import TargetScanError, list_targets
from eb_util import human_bytes

#: Agent-Version (getrennt von GUI und Format, `docs/format.md` § 18).
VERSION = "0.6.0"

#: Exit-Codes laut Format § 15.
EXIT_OK = 0
EXIT_ERROR = 2
EXIT_BLOCKED = 3


def _emit(payload: dict, as_json: bool, lines: list[str]) -> None:
    """Ausgabe: JSON für die GUI, sonst Text für Menschen."""
    if as_json:
        print(json.dumps(payload, indent=2, ensure_ascii=False))
        return
    for line in lines:
        print(line)


def _repo_from(path: str) -> Repo:
    repo = Repo(path)
    repo.connect()
    return repo


def cmd_init(args: argparse.Namespace) -> int:
    repo = Repo.init(args.repo, VERSION)
    repo.close()
    _emit(
        {"ok": True, "repo": repo.root, "format_version": 1, "motor_version": VERSION},
        args.json,
        [
            "Repo angelegt: %s" % repo.root,
            "format_version: 1  ·  motor_version: %s" % VERSION,
            "Inhalt: repo.json, packs/, index/, snapshots/, manifests/, cache/, logs/",
        ],
    )
    return EXIT_OK


def cmd_backup(args: argparse.Namespace) -> int:
    repo = _repo_from(args.repo)
    try:
        snapshot = backup(
            repo,
            args.source,
            tag=args.tag,
            excludes=tuple(args.exclude) if args.exclude else DEFAULT_EXCLUDES,
            force=args.force,
        )
    finally:
        repo.seal_packs()
        repo.close()
    stats = snapshot["stats"]
    payload = {"ok": True, "snapshot": snapshot}
    lines = [
        "Sicherung %s – %s" % (snapshot["id"], snapshot["status"]),
        "Quelle : %s" % snapshot["source"],
        "Dateien: %d · %s · %d neue Blöcke (%s neu)"
        % (
            stats["files"],
            human_bytes(stats["bytes"]),
            stats["blocks_new"],
            human_bytes(stats["bytes_new"]),
        ),
        "Änderung: +%d neu · %d geändert · -%d gelöscht"
        % (stats["files_new"], stats["files_changed"], stats["files_deleted"]),
        "Dauer  : %.2f s" % stats["duration_s"],
    ]
    if args.remote:
        host, path = split_remote(args.remote)
        transfer = push(repo.root, host, path)
        payload["transfer"] = transfer
        lines.append(
            "Transport: %d von %d Dateien (%s von %s) nach %s · %d unverändert"
            % (
                transfer["files"],
                transfer["files_total"],
                human_bytes(transfer["bytes"]),
                human_bytes(transfer["bytes_total"]),
                transfer["remote"],
                transfer["files_skipped"],
            )
        )
    _emit(payload, args.json, lines)
    return EXIT_OK


def cmd_snapshots(args: argparse.Namespace) -> int:
    repo = _repo_from(args.repo)
    snapshots = repo.snapshots()
    repo.close()
    lines = ["keine Snapshots" if not snapshots else "%d Snapshot(s)" % len(snapshots)]
    for item in snapshots:
        stats = item.get("stats", {})
        lines.append(
            "  %-18s %-8s %-40s %s · %d Dateien · %d neue Blöcke"
            % (
                item.get("id"),
                item.get("status"),
                item.get("source"),
                human_bytes(stats.get("bytes", 0)),
                stats.get("files", 0),
                stats.get("blocks_new", 0),
            )
        )
    _emit({"ok": True, "snapshots": snapshots}, args.json, lines)
    return EXIT_OK


def cmd_diff(args: argparse.Namespace) -> int:
    repo = _repo_from(args.repo)
    result = diff(repo, args.source, tuple(args.exclude) if args.exclude else DEFAULT_EXCLUDES)
    repo.close()
    lines = [
        "Vergleich gegen %s" % (result["from"] or "– (kein Snapshot, alles neu)"),
        "neu %d · geändert %d · gelöscht %d"
        % (result["counts"]["neu"], result["counts"]["geändert"], result["counts"]["gelöscht"]),
    ]
    for entry in result["entries"]:
        lines.append("  %-9s %s" % (entry["kind"], entry["p"]))
    _emit({"ok": True, "diff": result}, args.json, lines)
    return EXIT_OK


def cmd_catalog(args: argparse.Namespace) -> int:
    repo = _repo_from(args.repo)
    try:
        catalog = build_catalog(repo)
    finally:
        repo.close()
    sources = catalog["sources"]
    lines = ["keine Quellen im Repo" if not sources else "%d Quelle(n)" % len(sources)]
    for item in sources:
        last = item["last_snapshot"]
        label = "%s  [%s]" % (item["source"], item.get("tag") or "?")
        if last is None:
            lines.append("%s: noch keine vollständige Sicherung" % label)
            continue
        lines.append(
            "%s: zuletzt %s – %d Dateien · %s · %d neue Blöcke"
            % (
                label,
                last["id"],
                last["files_total"] or 0,
                human_bytes(last["bytes_total"] or 0),
                last["blocks_new"] or 0,
            )
        )
        changes = item["changes_since_last"]
        if changes:
            lines.append(
                "  Änderung: +%d neu · %d geändert · -%d gelöscht · Dauer %.2f s"
                % (
                    changes["new"],
                    changes["changed"],
                    changes["deleted"],
                    (last["duration_ms"] or 0) / 1000.0,
                )
            )
        for entry in item["entries"][:20]:
            lines.append("  %-8s %s" % (entry["change"], entry["path"]))
        if len(item["entries"]) > 20:
            lines.append("  … %d weitere" % (len(item["entries"]) - 20))
        if item["entries_unknown"]:
            lines.append("  Änderungsliste unbekannt (Manifest nicht lesbar)")
    payload = {"ok": True, "motor_version": VERSION, "catalog": catalog}
    _emit(payload, args.json, lines)
    return EXIT_OK


def cmd_diff_file(args: argparse.Namespace) -> int:
    repo = _repo_from(args.repo)
    try:
        result = diff_file(
            repo,
            args.snapshot,
            args.path,
            against=args.against,
            context=args.context,
        )
    except PathNotFound as error:
        # Eigener Code, damit die GUI „Vergleich nicht verfügbar" zeigen kann
        # (`docs/api.md`: 404 PATH_NOT_FOUND).
        _emit(
            {"ok": False, "code": "PATH_NOT_FOUND", "error": str(error)},
            args.json,
            ["NICHT GEFUNDEN: %s" % error],
        )
        return EXIT_ERROR
    finally:
        repo.close()
    lines = [
        "Vergleich %s – %s" % (result["path"], result["mode"]),
        "Stand : %s → %s"
        % (result["from_snapshot_id"] or "– (neu)", result["to_snapshot_id"]),
    ]
    for line in result["lines"]:
        lines.append("%s%s" % (line["op"], line["text"]))
    if result["truncated"]:
        lines.append("… gekürzt (höchstens %d Zeilen)" % MAX_LINES)
    _emit({"ok": True, "motor_version": VERSION, "diff_file": result}, args.json, lines)
    return EXIT_OK


def cmd_verify(args: argparse.Namespace) -> int:
    repo = _repo_from(args.repo)
    result = verify(repo, deep=not args.fast)
    repo.close()
    lines = [
        "%d Blöcke geprüft · %d Packs · %d Snapshots · %s"
        % (
            result["blocks"],
            result["packs"],
            result["snapshots"],
            "OK" if result["ok"] else "FEHLER",
        )
    ]
    for problem in result["problems"]:
        lines.append("  %s: %s" % (problem.get("kind"), problem))
    _emit({"ok": result["ok"], "verify": result}, args.json, lines)
    return EXIT_OK if result["ok"] else EXIT_ERROR


def cmd_restore(args: argparse.Namespace) -> int:
    repo = _repo_from(args.repo)
    result = restore(repo, args.snapshot, args.target, path=args.path, force=args.force)
    repo.close()
    lines = [
        "Restore %s → %s" % (result["snapshot"], result["target"]),
        "%d geschrieben · %d übersprungen · %d beschädigt"
        % (result["written"], result["skipped"], len(result["corrupt"])),
    ]
    for path in result["corrupt"]:
        lines.append("  BESCHÄDIGT: %s" % path)
    _emit({"ok": not result["corrupt"], "restore": result}, args.json, lines)
    return EXIT_OK if not result["corrupt"] else EXIT_ERROR


def cmd_index_rebuild(args: argparse.Namespace) -> int:
    repo = _repo_from(args.repo)
    repo.lock()
    result = rebuild_index(repo)
    repo.unlock()
    repo.close()
    _emit(
        {"ok": True, "index": result},
        args.json,
        ["Index neu gebaut: %d Blöcke aus %d Packs" % (result["blocks"], result["packs"])],
    )
    return EXIT_OK


def cmd_push(args: argparse.Namespace) -> int:
    host, path = split_remote(args.remote)
    result = push(args.repo, host, path, force=args.full)
    lines = [
        "Übertragen: %d von %d Dateien (%s von %s), %d unverändert übersprungen → %s"
        % (
            result["files"],
            result["files_total"],
            human_bytes(result["bytes"]),
            human_bytes(result["bytes_total"]),
            result["files_skipped"],
            result["remote"],
        )
    ]
    if args.full:
        lines.append("Vollständig übertragen (--full): Delta-Push war aus.")
    _emit({"ok": True, "transfer": result}, args.json, lines)
    return EXIT_OK


def cmd_pull(args: argparse.Namespace) -> int:
    host, path = split_remote(args.remote)
    result = pull(host, path, args.repo, args.file)
    _emit(
        {"ok": True, "transfer": result},
        args.json,
        ["Geholt: %d Dateien (%s)" % (result["files"], human_bytes(result["bytes"]))],
    )
    return EXIT_OK


def _bytes_text(value: int | None) -> str:
    """Größe für die Textausgabe – unbekannt bleibt ein Fragezeichen, nie 0."""
    return "?" if value is None else human_bytes(value)


def cmd_targets(args: argparse.Namespace) -> int:
    targets = list_targets(args.host, folder=args.folder)
    lines = ["%d Laufwerk(e) auf %s" % (len(targets), args.host)]
    for item in targets:
        lines.append(
            "  %-8s %-14s %-6s %-14s %s frei von %s"
            % (
                item["id"],
                item["label"],
                item["filesystem"] or "?",
                item["status"],
                _bytes_text(item["free_bytes"]),
                _bytes_text(item["size_bytes"]),
            )
        )
    _emit(
        {"ok": True, "motor_version": VERSION, "targets": targets},
        args.json,
        lines,
    )
    return EXIT_OK


def cmd_setup(args: argparse.Namespace) -> int:
    password = None
    if args.password_stdin:
        password = sys.stdin.readline().rstrip("\r\n") or None
    result = setup_ssh(
        args.host,
        args.user,
        password=password,
        port=args.port,
        alias=args.alias,
    )
    _emit({"ok": result["ok"], "setup": result}, args.json, result["steps"])
    return EXIT_OK if result["ok"] else EXIT_ERROR


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="easy-backup-engine",
        description="Motor für das eigene Chunk-Format (docs/format.md v1).",
    )
    parser.add_argument("--version", action="version", version="Easy Backup Motor %s" % VERSION)
    sub = parser.add_subparsers(dest="command", required=True)

    def common(name: str, help_text: str) -> argparse.ArgumentParser:
        item = sub.add_parser(name, help=help_text)
        item.add_argument("--repo", required=True, help="Pfad des Repos")
        item.add_argument("--json", action="store_true", help="Ausgabe als JSON (für die GUI)")
        return item

    item = common("init", "Repo anlegen")
    item.set_defaults(handler=cmd_init)

    item = common("backup", "Eine Quelle sichern")
    item.add_argument("--source", required=True, help="Ordner, der gesichert wird")
    item.add_argument("--tag", default=None, help="Kurzname für Manifest/Snapshot")
    item.add_argument("--exclude", action="append", default=None, help="Name, der ausgelassen wird")
    item.add_argument("--force", action="store_true", help="alles neu hashen (Grenzfall § 12)")
    item.add_argument("--remote", default=None, help="host:/pfad – danach dorthin übertragen")
    item.set_defaults(handler=cmd_backup)

    item = common("snapshots", "Snapshots auflisten")
    item.set_defaults(handler=cmd_snapshots)

    item = common("catalog", "Was liegt im Repo, was hat sich geändert? (für die GUI)")
    item.set_defaults(handler=cmd_catalog)

    item = common("diff", "Was hat sich seit dem letzten Snapshot geändert?")
    item.add_argument("--source", required=True)
    item.add_argument("--exclude", action="append", default=None)
    item.set_defaults(handler=cmd_diff)

    item = common("diff-file", "Eine Datei zwischen zwei Snapshots vergleichen (für die GUI)")
    item.add_argument("--snapshot", required=True, help="Stand, der angezeigt wird")
    item.add_argument("--path", required=True, help="Pfad relativ zur Quelle")
    item.add_argument(
        "--against",
        default=None,
        help="Stand davor (Vorgabe: parent des Snapshots)",
    )
    item.add_argument(
        "--context",
        type=int,
        default=DEFAULT_CONTEXT,
        help="Kontextzeilen vor/nach jeder Änderung (Vorgabe %d)" % DEFAULT_CONTEXT,
    )
    item.set_defaults(handler=cmd_diff_file)

    item = common("verify", "Alle Blöcke und Hashes prüfen")
    item.add_argument("--fast", action="store_true", help="ohne Datei-Hashes (nur Blöcke)")
    item.set_defaults(handler=cmd_verify)

    item = common("restore", "Dateien zurückholen")
    item.add_argument("--snapshot", required=True)
    item.add_argument("--target", required=True, help="Zielordner (nie das Repo)")
    item.add_argument("--path", default=None, help="nur diese Datei/diesen Ordner")
    item.add_argument("--force", action="store_true", help="vorhandene Dateien überschreiben")
    item.set_defaults(handler=cmd_restore)

    item = common("index-rebuild", "Index aus den Packs neu bauen")
    item.set_defaults(handler=cmd_index_rebuild)

    item = common("push", "Repo auf das Ziel übertragen (nur Geändertes, Delta)")
    item.add_argument("--remote", required=True, help="host:/pfad (z. B. host:/E:/Backup 01)")
    item.add_argument("--full", action="store_true", help="alles übertragen, auch unveränderte Dateien")
    item.set_defaults(handler=cmd_push)

    item = common("pull", "Dateien vom Ziel holen")
    item.add_argument("--remote", required=True, help="host:/pfad")
    item.add_argument("--file", action="append", required=True, help="relativer Pfad im Repo")
    item.set_defaults(handler=cmd_pull)

    item = sub.add_parser(
        "targets",
        help="Laufwerke auf dem Ziel-Rechner abfragen (für die GUI)",
    )
    item.add_argument("--host", required=True, help="SSH-Ziel (Alias aus ~/.ssh/config)")
    item.add_argument(
        "--folder",
        default="Backup 01",
        help="Zielordner, in dem das Repo liegt (Vorgabe: Backup 01)",
    )
    item.add_argument("--json", action="store_true", help="Ausgabe als JSON (für die GUI)")
    item.set_defaults(handler=cmd_targets)

    item = sub.add_parser(
        "setup",
        help="SSH-Zugang einrichten: Schlüssel erzeugen, am Ziel hinterlegen, ~/.ssh/config",
    )
    item.add_argument("--host", required=True, help="Hostname oder IP des Servers")
    item.add_argument("--user", required=True, help="Benutzer am Server")
    item.add_argument("--port", type=int, default=22, help="SSH-Port (Vorgabe 22)")
    item.add_argument("--alias", default=None, help="Name in ~/.ssh/config (Vorgabe aus dem Host)")
    item.add_argument(
        "--password-stdin",
        action="store_true",
        help="Passwort einmalig aus stdin lesen (wird nicht gespeichert)",
    )
    item.add_argument("--json", action="store_true", help="Ausgabe als JSON (für die GUI)")
    item.set_defaults(handler=cmd_setup)
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    try:
        return int(args.handler(args))
    except RepoLocked as error:
        _emit({"ok": False, "error": str(error)}, getattr(args, "json", False), ["GESPERRT: %s" % error])
        return EXIT_BLOCKED
    except (RepoError, TransferError, TargetScanError, SetupError, OSError) as error:
        _emit({"ok": False, "error": str(error)}, getattr(args, "json", False), ["FEHLER: %s" % error])
        return EXIT_ERROR


if __name__ == "__main__":
    sys.exit(main())
