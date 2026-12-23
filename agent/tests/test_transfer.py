"""Tests für den Transport (Ticket #10): Delta-Push und `ls -l`-Auswertung.

Kein Netz nötig: `parse_listing`/`plan_push` sind rein rechnerisch,
`remote_sizes` bekommt einen Ersatz-Aufrufer, `push` läuft mit ersetztem
`run_batch` (Mock).
"""

import json
import os
import shutil
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from eb_transfer import TransferError, parse_listing, plan_push, push, remote_sizes

#: So sieht eine `sftp ls -l`-Zeile von Windows-OpenSSH aus.
FILE_LINE = "-rw-r--r--    1 hansp 197121 %8d Dec 23 21:00 %s"
DIR_LINE = "drwxr-xr-x    1 hansp 197121        0 Dec 23 21:00 %s"


class ListingTest(unittest.TestCase):
    """`sftp ls -l` → {name: größe} – streng, damit nie falsch übersprungen wird."""

    def test_groesse_und_name(self) -> None:
        self.assertEqual(parse_listing([FILE_LINE % (3091, "repo.json")]), {"repo.json": 3091})

    def test_name_mit_leerzeichen_bleibt_zusammen(self) -> None:
        lines = [FILE_LINE % (4096, "mein file mit leer.txt")]
        self.assertEqual(parse_listing(lines), {"mein file mit leer.txt": 4096})

    def test_umlaut_im_namen(self) -> None:
        lines = [FILE_LINE % (12, "Änderungen-ü.json")]
        self.assertEqual(parse_listing(lines), {"Änderungen-ü.json": 12})

    def test_ordner_echo_und_fehler_werden_ignoriert(self) -> None:
        lines = [
            DIR_LINE % "packs",
            "sftp> ls -l /E:/Backup 01",
            "Couldn't read directory: No such file",
            "",
        ]
        self.assertEqual(parse_listing(lines), {})

    def test_jahr_statt_uhrzeit(self) -> None:
        line = "-rw-r--r--    1 hansp 197121     2048 Dec 23  2025 alt.json"
        self.assertEqual(parse_listing([line]), {"alt.json": 2048})

    def test_punkt_eintraege_werden_ignoriert(self) -> None:
        self.assertEqual(parse_listing([FILE_LINE % (0, "."), FILE_LINE % (0, "..")]), {})


class PlanPushTest(unittest.TestCase):
    """Welche Datei geht raus, welche nicht – ohne Dateisystem, ohne Netz."""

    def test_gleiche_groesse_wird_uebersprungen(self) -> None:
        plan = plan_push(
            {"repo.json": 100, "packs/0001.pack": 500},
            {"repo.json": 100, "packs/0001.pack": 500},
        )
        self.assertEqual(plan["send"], [])
        self.assertEqual(plan["skipped"], ["packs/0001.pack", "repo.json"])

    def test_andere_groesse_wird_gesendet(self) -> None:
        plan = plan_push({"packs/0001.pack": 600}, {"packs/0001.pack": 500})
        self.assertEqual(plan["send"], ["packs/0001.pack"])
        self.assertEqual(plan["skipped"], [])

    def test_unbekannte_datei_wird_gesendet(self) -> None:
        plan = plan_push({"snapshots/neu.json": 10}, {})
        self.assertEqual(plan["send"], ["snapshots/neu.json"])

    def test_force_sendet_alles(self) -> None:
        plan = plan_push({"repo.json": 100}, {"repo.json": 100}, force=True)
        self.assertEqual(plan["send"], ["repo.json"])
        self.assertEqual(plan["skipped"], [])

    def test_zusaetzliche_ziel_datei_stoert_nicht(self) -> None:
        plan = plan_push({"repo.json": 100}, {"repo.json": 100, "packs/alte.pack": 999})
        self.assertEqual(plan["send"], [])
        self.assertEqual(plan["skipped"], ["repo.json"])


class RemoteSizesTest(unittest.TestCase):
    """Ziel-Liste mit Ersatz-Aufrufer (kein `sftp`)."""

    def test_pfade_werden_mit_ordner_zurueckgegeben(self) -> None:
        seen = []

        def fake(host, commands, strict=True):
            target = commands[0][len("-ls -l "):]
            seen.append(target)
            if target == '"/E:/Backup 01"':
                return "\n".join([FILE_LINE % (99, "repo.json"), DIR_LINE % "packs"])
            if target == '"/E:/Backup 01/packs"':
                return FILE_LINE % (1024, "0001.pack")
            return ""

        sizes = remote_sizes("host", "/E:/Backup 01", ["packs"], runner=fake)
        self.assertEqual(sizes, {"repo.json": 99, "packs/0001.pack": 1024})
        self.assertEqual(len(seen), 2, "ein `ls -l` je Ordner (Wurzel + packs)")

    def test_ziel_ohne_verzeichnis_ergibt_leere_liste(self) -> None:
        def fake(host, commands, strict=True):
            raise TransferError("No such file")

        self.assertEqual(remote_sizes("host", "/E:/Backup 01", ["packs"], runner=fake), {})


class PushTest(unittest.TestCase):
    """`push` mit ersetztem `run_batch` – prüft Auswahl und Messwerte."""

    def setUp(self) -> None:
        self.base = tempfile.mkdtemp(prefix="eb-push-")
        self.root = os.path.join(self.base, "repo")
        self._write("repo.json", 10)
        self._write("packs/0001.pack", 40)
        self._write("snapshots/2026-12-23T210000.json", 7)
        self.remote = {
            '"/E:/Backup 01"': "\n".join(
                [FILE_LINE % (10, "repo.json"), DIR_LINE % "packs", DIR_LINE % "snapshots"]
            ),
            '"/E:/Backup 01/packs"': FILE_LINE % (40, "0001.pack"),
            '"/E:/Backup 01/snapshots"': FILE_LINE % (5, "alter-snapshot.json"),
        }
        self.calls = []

    def tearDown(self) -> None:
        shutil.rmtree(self.base, ignore_errors=True)

    def _write(self, relative: str, size: int) -> None:
        path = os.path.join(self.root, relative)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "wb") as handle:
            handle.write(b"x" * size)

    def _fake(self, host: str, commands: list, strict: bool = True) -> str:
        self.calls.append(list(commands))
        first = commands[0]
        if first.startswith("-ls -l "):
            return self.remote.get(first[len("-ls -l "):], "")
        return ""

    def _puts(self) -> list[str]:
        return [item for batch in self.calls for item in batch if item.startswith("put ")]

    def test_zweiter_lauf_uebertraegt_nur_neue_datei(self) -> None:
        with mock.patch("eb_transfer.run_batch", side_effect=self._fake):
            result = push(self.root, "host", "/E:/Backup 01")
        self.assertEqual(result["files"], 1, "nur der neue Snapshot")
        self.assertEqual(result["files_total"], 3)
        self.assertEqual(result["files_skipped"], 2, "repo.json und Pack sind unverändert")
        self.assertEqual(result["bytes"], 7)
        self.assertEqual(result["bytes_total"], 57)
        self.assertTrue(result["delta"])
        self.assertEqual(len(self._puts()), 1)
        self.assertIn("2026-12-23T210000.json", self._puts()[0])

    def test_force_sendet_alles_und_fragt_das_ziel_nicht_ab(self) -> None:
        with mock.patch("eb_transfer.run_batch", side_effect=self._fake):
            result = push(self.root, "host", "/E:/Backup 01", force=True)
        self.assertEqual(result["files"], 3)
        self.assertEqual(result["files_skipped"], 0)
        self.assertFalse(result["delta"])
        self.assertEqual(len(self._puts()), 3)
        self.assertEqual([item for item in self.calls[0] if item.startswith("-ls")], [])

    def test_unlesbares_ziel_sendet_alles(self) -> None:
        self.remote = {}
        with mock.patch("eb_transfer.run_batch", side_effect=self._fake):
            result = push(self.root, "host", "/E:/Backup 01")
        self.assertEqual(result["files"], 3, "im Zweifel vollständig übertragen")
        self.assertEqual(result["files_skipped"], 0)

    def test_messwert_landet_im_lauf_log(self) -> None:
        with mock.patch("eb_transfer.run_batch", side_effect=self._fake):
            push(self.root, "host", "/E:/Backup 01")
        log = os.path.join(self.root, "logs", "jobs.jsonl")
        with open(log, "r", encoding="utf-8") as handle:
            record = json.loads(handle.read().strip().splitlines()[-1])
        self.assertEqual(record["kind"], "transfer")
        self.assertEqual(record["files_sent"], 1)
        self.assertEqual(record["files_skipped"], 2)
        self.assertEqual(record["files_total"], 3)
        self.assertEqual(record["remote"], "host:/E:/Backup 01")
        self.assertTrue(record["delta"])

    def test_naechster_lauf_schickt_nur_das_log_nach(self) -> None:
        with mock.patch("eb_transfer.run_batch", side_effect=self._fake):
            push(self.root, "host", "/E:/Backup 01")
            # Ziel kennt jetzt auch den Snapshot – nur das frisch geschriebene
            # Log ist unbekannt und muss nach.
            self.remote['"/E:/Backup 01/snapshots"'] = FILE_LINE % (7, "2026-12-23T210000.json")
            self.remote['"/E:/Backup 01/logs"'] = ""
            self.calls.clear()
            result = push(self.root, "host", "/E:/Backup 01")
        self.assertEqual(result["files"], 1)
        self.assertEqual(result["files_total"], 4)
        self.assertEqual(result["files_skipped"], 3)
        self.assertIn("jobs.jsonl", self._puts()[0])

    def test_leeres_repo_ist_ein_fehler(self) -> None:
        empty = os.path.join(self.base, "leer")
        os.makedirs(empty)
        with self.assertRaises(TransferError):
            push(empty, "host", "/E:/Backup 01")


if __name__ == "__main__":
    unittest.main()
