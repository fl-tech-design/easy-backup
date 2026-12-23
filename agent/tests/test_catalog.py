"""Tests für den Katalog (Ticket #11): Repo lesen, Quelle nie anfassen."""

import os
import shutil
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from eb_catalog import build_catalog, diff_manifests, order_key
from eb_engine import backup, normalize_source
from eb_repo import Repo


class CatalogTest(unittest.TestCase):
    def setUp(self) -> None:
        self.base = tempfile.mkdtemp(prefix="eb-catalog-")
        self.source = os.path.join(self.base, "Testordner1")
        os.makedirs(self.source)
        self._write("a.txt", "eins\n")
        self._write("b.txt", "zwei\n")
        self.repo = Repo.init(os.path.join(self.base, "repo"), "0.3.0")
        self.repo.connect()

    def tearDown(self) -> None:
        self.repo.close()
        shutil.rmtree(self.base, ignore_errors=True)

    def _write(self, name: str, text: str) -> None:
        with open(os.path.join(self.source, name), "w", encoding="utf-8") as handle:
            handle.write(text)

    def _entry(self, **kwargs) -> dict:
        catalog = build_catalog(self.repo, **kwargs)
        self.assertEqual(len(catalog["sources"]), 1)
        return catalog["sources"][0]

    # ------------------------------------------------------------- Grundfälle

    def test_leeres_repo_hat_keine_quellen(self) -> None:
        self.assertEqual(build_catalog(self.repo)["sources"], [])

    def test_erster_snapshot_alle_dateien_neu(self) -> None:
        snapshot = backup(self.repo, self.source, tag="testordner1")
        entry = self._entry()
        self.assertEqual(entry["tag"], "testordner1")
        self.assertEqual(entry["snapshot_count"], 1)
        last = entry["last_snapshot"]
        self.assertEqual(last["id"], snapshot["id"])
        self.assertEqual(last["status"], "complete")
        self.assertEqual(last["files_total"], 2)
        self.assertEqual(last["bytes_total"], 10)
        self.assertIsNotNone(last["duration_ms"])
        self.assertEqual(entry["changes_since_last"], {"new": 2, "changed": 0, "deleted": 0})
        self.assertEqual([item["change"] for item in entry["entries"]], ["new", "new"])
        self.assertEqual([item["path"] for item in entry["entries"]], ["a.txt", "b.txt"])
        first = entry["entries"][0]
        self.assertIsNone(first["old_size_bytes"])
        self.assertIsNone(first["old_modified_at"])
        self.assertEqual(first["new_size_bytes"], 5)
        self.assertIsNotNone(first["new_modified_at"])
        self.assertIsNone(first["is_text"])  # das Manifest kennt keine Dateiart
        self.assertFalse(entry["truncated"])
        self.assertFalse(entry["entries_unknown"])


    def test_zweiter_snapshot_neu_geaendert_geloescht(self) -> None:
        backup(self.repo, self.source, tag="testordner1")
        self._write("a.txt", "eins, geändert\n")
        os.remove(os.path.join(self.source, "b.txt"))
        self._write("c.txt", "drei\n")
        snapshot = backup(self.repo, self.source, tag="testordner1")
        entry = self._entry()
        self.assertEqual(entry["last_snapshot"]["id"], snapshot["id"])
        self.assertEqual(entry["snapshot_count"], 2)
        self.assertEqual(entry["changes_since_last"], {"new": 1, "changed": 1, "deleted": 1})
        self.assertEqual(
            [item["change"] for item in entry["entries"]],
            ["new", "changed", "deleted"],
        )
        by_path = {item["path"]: item for item in entry["entries"]}
        self.assertEqual(by_path["a.txt"]["old_size_bytes"], 5)
        self.assertEqual(
            by_path["a.txt"]["new_size_bytes"],
            len("eins, geändert\n".encode("utf-8")),
        )
        self.assertEqual(by_path["b.txt"]["old_size_bytes"], 5)
        self.assertIsNone(by_path["b.txt"]["new_size_bytes"])
        self.assertIsNone(by_path["c.txt"]["old_size_bytes"])
        self.assertEqual(by_path["c.txt"]["new_size_bytes"], 5)

    def test_snapshot_ohne_complete_zeigt_keine_zahlen(self) -> None:
        payload = {
            "format_version": 1,
            "id": "2026-12-23T120000",
            "time": "2026-12-23T12:00:00+01:00",
            "source": normalize_source(self.source),
            "tag": "testordner1",
            "parent": None,
            "manifest": "m-2026-12-23T120000-testordner1",
            "filter": {"include": [], "exclude": []},
            "stats": {
                "files": 0,
                "bytes": 0,
                "files_new": 0,
                "files_changed": 0,
                "files_deleted": 0,
                "blocks_new": 0,
                "bytes_new": 0,
                "duration_s": 0.0,
            },
            "status": "failed",
        }
        self.repo.write_json(self.repo.snapshots_dir, "2026-12-23T120000.json", payload)
        entry = self._entry()
        self.assertEqual(entry["snapshot_count"], 1)
        self.assertIsNone(entry["last_snapshot"])
        self.assertIsNone(entry["changes_since_last"])
        self.assertEqual(entry["entries"], [])

    # --------------------------------------------------- Nichts wird geraten

    def test_fehlendes_manifest_wird_nicht_geraten(self) -> None:
        snapshot = backup(self.repo, self.source, tag="testordner1")
        os.remove(self.repo.manifest_path(snapshot["manifest"]))
        entry = self._entry()
        self.assertEqual(entry["last_snapshot"]["id"], snapshot["id"])
        self.assertTrue(entry["entries_unknown"])
        self.assertEqual(entry["entries"], [])
        self.assertFalse(entry["truncated"])

    def test_fehlender_vorgaenger_wird_nicht_geraten(self) -> None:
        first = backup(self.repo, self.source, tag="testordner1")
        self._write("a.txt", "eins, anders\n")
        second = backup(self.repo, self.source, tag="testordner1")
        os.remove(os.path.join(self.repo.snapshots_dir, "%s.json" % first["id"]))
        entry = self._entry()
        self.assertEqual(entry["last_snapshot"]["id"], second["id"])
        self.assertTrue(entry["entries_unknown"])

    def test_liste_wird_gekappt_aber_zahlen_bleiben(self) -> None:
        for index in range(3):
            self._write("datei-%d.txt" % index, "x" * (index + 1))
        backup(self.repo, self.source, tag="testordner1")
        entry = self._entry(max_entries=2)
        self.assertEqual(len(entry["entries"]), 2)
        self.assertTrue(entry["truncated"])
        self.assertEqual(entry["changes_since_last"]["new"], 5)

    # ------------------------------------------------------ rein rechnerisch

    def test_reihenfolge_bei_gleicher_sekunde(self) -> None:
        self.assertGreater(
            order_key({"id": "2026-12-23T120000-2"}),
            order_key({"id": "2026-12-23T120000"}),
        )
        self.assertGreater(
            order_key({"id": "2026-12-23T120000-10"}),
            order_key({"id": "2026-12-23T120000-2"}),
        )
        self.assertGreater(
            order_key({"id": "2026-12-23T120001"}),
            order_key({"id": "2026-12-23T120000-10"}),
        )

    def test_diff_manifests_ohne_hashes_vergleicht_groesse_und_zeit(self) -> None:
        before = {
            "files": [
                {"p": "gleich.txt", "s": 4, "m": "2026-12-23T10:00:00Z"},
                {"p": "groesse.txt", "s": 4, "m": "2026-12-23T10:00:00Z"},
                {"p": "zeit.txt", "s": 4, "m": "2026-12-23T10:00:00Z"},
                {"p": "weg.txt", "s": 4, "m": "2026-12-23T10:00:00Z"},
            ]
        }
        after = {
            "files": [
                {"p": "gleich.txt", "s": 4, "m": "2026-12-23T10:00:00Z"},
                {"p": "groesse.txt", "s": 9, "m": "2026-12-23T10:00:00Z"},
                {"p": "zeit.txt", "s": 4, "m": "2026-12-23T11:00:00Z"},
                {"p": "neu.txt", "s": 2, "m": "2026-12-23T11:00:00Z"},
            ]
        }
        entries = diff_manifests(before, after)
        self.assertEqual(
            [(item["change"], item["path"]) for item in entries],
            [
                ("new", "neu.txt"),
                ("changed", "groesse.txt"),
                ("changed", "zeit.txt"),
                ("deleted", "weg.txt"),
            ],
        )
        changed = entries[1]
        self.assertEqual(changed["old_size_bytes"], 4)
        self.assertEqual(changed["new_size_bytes"], 9)
        self.assertEqual(changed["old_modified_at"], "2026-12-23T10:00:00Z")


if __name__ == "__main__":
    unittest.main()
