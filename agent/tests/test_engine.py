"""Tests für die Abläufe (Format § 17: Roundtrip, Leerlauf, Änderung, Prüfen)."""

import hashlib
import os
import shutil
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from eb_engine import backup, diff, rebuild_index, restore, verify
from eb_repo import BLOCK_SIZE, Repo, RepoError


def _hash(path: str) -> str:
    hasher = hashlib.sha256()
    with open(path, "rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            hasher.update(chunk)
    return hasher.hexdigest()


class EngineTest(unittest.TestCase):
    def setUp(self) -> None:
        self.base = tempfile.mkdtemp(prefix="eb-engine-")
        self.source = os.path.join(self.base, "Testordner1")
        os.makedirs(os.path.join(self.source, "unterordner"))
        with open(os.path.join(self.source, "leer.txt"), "wb") as handle:
            handle.write(b"")
        with open(os.path.join(self.source, "genau-ein-mib.bin"), "wb") as handle:
            handle.write(b"a" * BLOCK_SIZE)
        with open(os.path.join(self.source, "groesser.bin"), "wb") as handle:
            handle.write(b"b" * (BLOCK_SIZE * 2 + 12345))
        with open(os.path.join(self.source, "unterordner", "Umlaute-äöü.txt"), "wb") as handle:
            handle.write("Grüße aus dem Unterordner\n".encode("utf-8"))
        with open(os.path.join(self.source, "lauter-nullen.bin"), "wb") as handle:
            handle.write(b"\0" * 4096)
        self.repo = Repo.init(os.path.join(self.base, "repo"), "0.1.0")
        self.repo.connect()

    def tearDown(self) -> None:
        self.repo.close()
        shutil.rmtree(self.base, ignore_errors=True)

    # ------------------------------------------------------------- Roundtrip

    def test_roundtrip_alle_hashes_gleich(self) -> None:
        snapshot = backup(self.repo, self.source, tag="testordner1")
        self.assertEqual(snapshot["stats"]["files"], 5)
        # Quelle löschen – der Restore muss sie vollständig zurückbringen.
        copies = {
            name: _hash(os.path.join(self.source, name))
            for name in ("genau-ein-mib.bin", "groesser.bin", "lauter-nullen.bin")
        }
        shutil.rmtree(self.source)
        target = os.path.join(self.base, "zurueck")
        result = restore(self.repo, snapshot["id"], target, force=True)
        self.assertEqual(result["written"], 5)
        self.assertEqual(result["corrupt"], [])
        for name, expected in copies.items():
            self.assertEqual(_hash(os.path.join(target, name)), expected)
        self.assertTrue(os.path.isfile(os.path.join(target, "unterordner", "Umlaute-äöü.txt")))
        self.assertEqual(os.path.getsize(os.path.join(target, "leer.txt")), 0)

    # --------------------------------------------------------------- Leerlauf

    def test_zweiter_lauf_ohne_aenderung_nichts_neu(self) -> None:
        first = backup(self.repo, self.source, tag="t1")
        second = backup(self.repo, self.source, tag="t2")
        self.assertEqual(second["stats"]["blocks_new"], 0)
        self.assertEqual(second["stats"]["files_changed"], 0)
        self.assertLessEqual(second["stats"]["duration_s"], first["stats"]["duration_s"] + 0.5)

    # --------------------------------------------------------------- Änderung

    def test_aenderung_mitten_im_inhalt_nur_betroffene_bloecke(self) -> None:
        backup(self.repo, self.source, tag="t1")
        path = os.path.join(self.source, "groesser.bin")
        with open(path, "r+b") as handle:
            handle.seek(BLOCK_SIZE * 2)  # im dritten Block
            handle.write(b"Z")
        # mtime muss sich sichtbar ändern – sonst greift der bewusste Grenzfall
        # aus Format § 12 (gleiche Größe und Sekunde = „unverändert").
        future = os.path.getmtime(path) + 5
        os.utime(path, (future, future))
        result = diff(self.repo, self.source)
        self.assertEqual(result["counts"]["geändert"], 1)
        second = backup(self.repo, self.source, tag="t2")
        self.assertEqual(second["stats"]["blocks_new"], 1)

    # ------------------------------------------------------------------- Diff

    def test_diff_erkennt_neu_geaendert_geloescht(self) -> None:
        backup(self.repo, self.source, tag="t1")
        os.remove(os.path.join(self.source, "leer.txt"))
        with open(os.path.join(self.source, "neu.txt"), "w", encoding="utf-8") as handle:
            handle.write("neu\n")
        with open(os.path.join(self.source, "lauter-nullen.bin"), "wb") as handle:
            handle.write(b"\0" * 5000)
        result = diff(self.repo, self.source)
        self.assertEqual(result["counts"]["neu"], 1)
        self.assertEqual(result["counts"]["geändert"], 1)
        self.assertEqual(result["counts"]["gelöscht"], 1)

    # -------------------------------------------------------------- Restore

    def test_restore_ueberschreibt_nicht_ohne_force(self) -> None:
        snapshot = backup(self.repo, self.source, tag="t1")
        target = os.path.join(self.base, "ziel")
        os.makedirs(target)
        existing = os.path.join(target, "leer.txt")
        with open(existing, "w", encoding="utf-8") as handle:
            handle.write("vorhanden")
        result = restore(self.repo, snapshot["id"], target)
        self.assertEqual(result["skipped"], 1)
        with open(existing, "r", encoding="utf-8") as handle:
            self.assertEqual(handle.read(), "vorhanden")

    def test_restore_ziel_darf_nicht_das_repo_sein(self) -> None:
        snapshot = backup(self.repo, self.source, tag="t1")
        with self.assertRaises(RepoError):
            restore(self.repo, snapshot["id"], self.repo.root, force=True)

    # ------------------------------------------------------------ Verify/Rebuild

    def test_manipulierter_block_wird_erkannt(self) -> None:
        backup(self.repo, self.source, tag="t1")
        self.assertTrue(verify(self.repo)["ok"])
        pack = os.path.join(self.repo.packs_dir, "0001.pack")
        with open(pack, "r+b") as handle:
            handle.seek(50)
            byte = handle.read(1)
            handle.seek(50)
            handle.write(bytes([byte[0] ^ 0xFF]))
        self.assertFalse(verify(self.repo)["ok"])

    def test_index_verlust_und_neuaufbau(self) -> None:
        backup(self.repo, self.source, tag="t1")
        self.repo.close()
        os.remove(self.repo.index_path)
        for suffix in ("-wal", "-shm"):
            extra = self.repo.index_path + suffix
            if os.path.exists(extra):
                os.remove(extra)
        self.repo.connect()
        rebuild_index(self.repo)
        result = verify(self.repo)
        self.assertTrue(result["ok"])
        self.assertEqual(result["snapshots"], 1)

    def test_leeres_repo_ist_gueltig(self) -> None:
        """Ein Repo ohne Snapshots ist gültig – Abbruch bleibt benutzbar (§ 15)."""
        fresh = Repo.init(os.path.join(self.base, "repo2"), "0.1.0")
        fresh.connect()
        self.assertTrue(verify(fresh)["ok"])
        fresh.close()


if __name__ == "__main__":
    unittest.main()
