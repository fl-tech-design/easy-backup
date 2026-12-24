"""Tests für den Ziel-Scan (`targets`, Motor 0.5.0).

Kein Netz nötig: `wmic`-Auswertung ist rein rechnerisch, der SSH-Aufruf wird
durch einen Ersatz-Aufrufer ersetzt (derselbe Text wie von SOUNDSTATION).
"""

import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from eb_targets import (
    TargetScanError,
    list_targets,
    parse_disks,
    status_for,
    target_entry,
)

#: So antwortet `wmic logicaldisk … /format:csv` auf SOUNDSTATION (24.12.2026).
WMIC_TEXT = (
    "\r\r\n"
    "Node,Caption,DriveType,FileSystem,FreeSpace,Size,VolumeName\r\r\n"
    "SOUNDSTATION,C:,3,NTFS,559544049664,999598518272,\r\r\n"
    "SOUNDSTATION,E:,3,NTFS,2000227913728,2000397791232,BUDISC\r\r\n"
    "SOUNDSTATION,K:,3,FAT32,522921738240,2198486384640,4 TERA T1\r\r\n"
    "SOUNDSTATION,L:,3,FAT32,254704353280,957845766144,4 TERA T2\r\r\n"
    "SOUNDSTATION,D:,5,\r\r\n"
    "SOUNDSTATION,Z:,4,NTFS,100,200,netz\r\r\n"
)


class _Runner:
    """Ersatz für den SSH-Aufruf: liefert feste Antworten je Befehl."""

    def __init__(self, wmic=WMIC_TEXT, repo_drives=("E:",)):
        self.wmic = wmic
        self.repo_drives = repo_drives
        self.calls = []

    def __call__(self, host, command):
        self.calls.append((host, command))
        if "wmic logicaldisk" in command:
            return self.wmic
        if "repo.json" in command:
            return "yes\r\n" if any(d in command for d in self.repo_drives) else "no\r\n"
        return ""


class ParseTest(unittest.TestCase):
    def test_liest_vier_lokale_laufwerke(self):
        disks = parse_disks(WMIC_TEXT)
        self.assertEqual([d["caption"] for d in disks], ["C:", "E:", "K:", "L:"])
        self.assertEqual(disks[1]["volume_name"], "BUDISC")
        self.assertEqual(disks[1]["size_bytes"], 2000397791232)
        self.assertEqual(disks[1]["free_bytes"], 2000227913728)
        self.assertEqual(disks[1]["node"], "SOUNDSTATION")

    def test_ignoriert_cdrom_und_netzlaufwerk(self):
        disks = parse_disks(WMIC_TEXT)
        captions = [d["caption"] for d in disks]
        self.assertNotIn("D:", captions)
        self.assertNotIn("Z:", captions)

    def test_leere_ausgabe_ist_leer(self):
        self.assertEqual(parse_disks(""), [])
        self.assertEqual(parse_disks("\r\r\n"), [])

    def test_text_ohne_kopfzeile_ist_leer(self):
        self.assertEqual(parse_disks("irgendwas\r\nC:,NTFS,1,2\r\n"), [])

    def test_fehlende_zahl_bleibt_none(self):
        text = (
            "Node,Caption,DriveType,FileSystem,FreeSpace,Size,VolumeName\n"
            "SOUNDSTATION,X:,3,NTFS,,,leer\n"
        )
        disks = parse_disks(text)
        self.assertEqual(len(disks), 1)
        self.assertIsNone(disks[0]["size_bytes"])
        self.assertIsNone(disks[0]["free_bytes"])


class StatusTest(unittest.TestCase):
    def test_fat32_ist_nur_lesbar(self):
        self.assertEqual(status_for("FAT32", 1000, True), "readonly")

    def test_ohne_repo_uninitialized(self):
        self.assertEqual(status_for("NTFS", 1000, False), "uninitialized")

    def test_mit_repo_ok(self):
        self.assertEqual(status_for("NTFS", 1000, True), "ok")

    def test_kein_platz_ist_full(self):
        self.assertEqual(status_for("NTFS", 0, True), "full")


class TargetEntryTest(unittest.TestCase):
    def test_felder_nach_api_vertrag(self):
        disk = parse_disks(WMIC_TEXT)[1]
        entry = target_entry(disk, "aihq01-server-host", True, checked_at="2026-12-24T12:00:00Z")
        self.assertEqual(entry["id"], "drive-e")
        self.assertEqual(entry["label"], "BUDISC (E:)")
        self.assertEqual(entry["host"], "SOUNDSTATION")
        self.assertEqual(entry["mount"], "E:\\")
        self.assertEqual(entry["status"], "ok")
        self.assertTrue(entry["repo_present"])
        self.assertIsNone(entry["encrypted"])
        self.assertEqual(entry["checked_at"], "2026-12-24T12:00:00Z")

    def test_ohne_volumenamen_bleibt_der_buchstabe(self):
        disk = parse_disks(WMIC_TEXT)[0]
        entry = target_entry(disk, "host", False)
        self.assertEqual(entry["label"], "C:")
        self.assertEqual(entry["id"], "drive-c")


class ListTargetsTest(unittest.TestCase):
    def test_fragt_je_laufwerk_das_repo_ab(self):
        runner = _Runner(repo_drives=("E:",))
        targets = list_targets("aihq01-server-host", "Backup 01", runner=runner)

        self.assertEqual(len(targets), 4)
        by_id = {item["id"]: item for item in targets}
        self.assertTrue(by_id["drive-e"]["repo_present"])
        self.assertEqual(by_id["drive-e"]["status"], "ok")
        self.assertFalse(by_id["drive-c"]["repo_present"])
        self.assertEqual(by_id["drive-k"]["status"], "readonly")

        repo_calls = [cmd for _host, cmd in runner.calls if "repo.json" in cmd]
        self.assertEqual(len(repo_calls), 4)
        self.assertIn(r'E:\Backup 01\repo.json', repo_calls[1])

    def test_anderer_zielordner_wird_gefragt(self):
        runner = _Runner(WMIC_TEXT, repo_drives=())
        list_targets("host", "Anderes Ziel", runner=runner)
        repo_calls = [cmd for _host, cmd in runner.calls if "repo.json" in cmd]
        self.assertIn(r'C:\Anderes Ziel\repo.json', repo_calls[0])

    def test_keine_laufwerke_ist_ein_fehler(self):
        runner = _Runner(wmic="")
        with self.assertRaises(TargetScanError):
            list_targets("host", runner=runner)


if __name__ == "__main__":
    unittest.main()
