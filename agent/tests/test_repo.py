"""Tests für das Repo selbst: Packs, Index, Sperre (Format § 7–9)."""

import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from eb_engine import rebuild_index, verify
from eb_repo import Repo, RepoError, RepoLocked


class RepoTest(unittest.TestCase):
    def setUp(self) -> None:
        self.base = tempfile.mkdtemp(prefix="eb-repo-")
        self.repo = Repo.init(os.path.join(self.base, "repo"), "0.1.0")
        self.repo.connect()

    def tearDown(self) -> None:
        self.repo.close()
        shutil.rmtree(self.base, ignore_errors=True)

    # ------------------------------------------------------------------ init

    def test_init_schreibt_format_metadaten(self) -> None:
        with open(self.repo.meta_path, "r", encoding="utf-8") as handle:
            data = json.load(handle)
        self.assertEqual(data["format_version"], 1)
        self.assertEqual(data["kind"], "easybackup-repo")
        self.assertEqual(data["block_size"] == 1048576, True)
        self.assertEqual(data["enc"], "none")
        self.assertEqual(data["motor_version"], "0.1.0")
        for name in ("packs", "index", "snapshots", "manifests", "cache", "logs"):
            self.assertTrue(os.path.isdir(os.path.join(self.repo.root, name)))

    def test_init_ueberschreibt_nie(self) -> None:
        with self.assertRaises(RepoError):
            Repo.init(self.repo.root, "0.1.0")

    # ----------------------------------------------------------------- Packs

    def test_block_wird_komprimiert_wenn_es_gewinnt(self) -> None:
        data = b"A" * 100000
        block_id, created = self.repo.put_block(data)
        self.assertTrue(created)
        self.repo.seal_packs()
        flags = self.repo.block_row(block_id)[4]
        self.assertEqual(flags, 1, "wiederholter Text muss deflate sein")
        self.assertEqual(self.repo.get_block(block_id), data)

    def test_bereits_komprimierte_datei_bleibt_roh(self) -> None:
        data = bytes(range(256)) * 8
        block_id, _ = self.repo.put_block(data, compressible=False)
        self.repo.seal_packs()
        self.assertEqual(self.repo.block_row(block_id)[4], 0)
        self.assertEqual(self.repo.get_block(block_id), data)

    def test_kompression_unter_90_prozent_nur(self) -> None:
        data = os.urandom(5000)  # zufällig → nicht komprimierbar
        block_id, _ = self.repo.put_block(data)
        self.repo.seal_packs()
        self.assertEqual(self.repo.block_row(block_id)[4], 0)
        self.assertEqual(self.repo.get_block(block_id), data)

    def test_gleicher_block_nur_einmal(self) -> None:
        data = b"immer derselbe Inhalt" * 100
        first, created_first = self.repo.put_block(data)
        second, created_second = self.repo.put_block(data)
        self.assertEqual(first, second)
        self.assertTrue(created_first)
        self.assertFalse(created_second)

    def test_pack_record_ist_lesbar(self) -> None:
        data = os.urandom(5000)
        block_id, _ = self.repo.put_block(data)
        self.repo.seal_packs()
        pack, offset, length, ulen, flags = self.repo.block_row(block_id)
        self.assertEqual(pack, "0001.pack")
        self.assertEqual(offset, 0)
        self.assertEqual(ulen, len(data))
        self.assertEqual(flags, 0)
        self.assertEqual(length, len(data))

    # -------------------------------------------------------------- Index

    def test_index_neuaufbau_aus_packs(self) -> None:
        for index in range(3):
            self.repo.put_block(("block-%d" % index).encode() * 500)
        self.repo.seal_packs()
        result = rebuild_index(self.repo)
        self.assertEqual(result["blocks"], 3)
        self.assertEqual(result["packs"], 1)
        self.assertTrue(verify(self.repo)["ok"])

    def test_abgeschnittener_record_wird_verworfen(self) -> None:
        self.repo.put_block(b"ganz" * 500)
        self.repo.seal_packs()
        pack = os.path.join(self.repo.packs_dir, "0001.pack")
        with open(pack, "ab") as handle:
            handle.write(b"\x10\x00\x00")  # halber Kopf → unvollständig
        result = rebuild_index(self.repo)
        self.assertEqual(result["blocks"], 1)
        self.assertTrue(verify(self.repo)["ok"])

    # -------------------------------------------------------------- Sperre

    def test_sperre_mit_lebendem_prozess_blockiert(self) -> None:
        outside = subprocess.Popen(
            [sys.executable, "-c", "import time; time.sleep(30)"]
        )
        try:
            with open(self.repo.lock_path, "w", encoding="utf-8") as handle:
                json.dump(
                    {"pid": outside.pid, "host": socket.gethostname(), "started": "test"},
                    handle,
                )
            with self.assertRaises(RepoLocked):
                self.repo.lock()
        finally:
            outside.terminate()

    def test_verwaiste_sperre_wird_uebernommen(self) -> None:
        dead = subprocess.Popen([sys.executable, "-c", "pass"])
        dead.wait()
        with open(self.repo.lock_path, "w", encoding="utf-8") as handle:
            json.dump({"pid": dead.pid, "host": socket.gethostname(), "started": "test"}, handle)
        self.repo.lock()
        self.assertTrue(os.path.exists(self.repo.lock_path))
        self.repo.unlock()
        self.assertFalse(os.path.exists(self.repo.lock_path))


if __name__ == "__main__":
    unittest.main()
