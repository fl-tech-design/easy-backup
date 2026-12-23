"""Tests für den Datei-Vergleich (Ticket #15, `docs/api.md`)."""

import os
import shutil
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from eb_engine import backup
from eb_filediff import MAX_LINES, MAX_TEXT_BYTES, PathNotFound, diff_file
from eb_repo import Repo


def _zeilen(count: int, prefix: str = "Zeile") -> str:
    return "".join("%s %d\n" % (prefix, index) for index in range(1, count + 1))


class FileDiffTest(unittest.TestCase):
    def setUp(self) -> None:
        self.base = tempfile.mkdtemp(prefix="eb-filediff-")
        self.source = os.path.join(self.base, "Testordner1")
        os.makedirs(self.source)
        self._write("a.txt", _zeilen(10))
        self.repo = Repo.init(os.path.join(self.base, "repo"), "0.4.0")
        self.repo.connect()

    def tearDown(self) -> None:
        self.repo.close()
        shutil.rmtree(self.base, ignore_errors=True)

    def _write(self, name: str, text: str) -> None:
        with open(os.path.join(self.source, name), "w", encoding="utf-8") as handle:
            handle.write(text)

    def _backup(self) -> dict:
        return backup(self.repo, self.source, tag="testordner1")

    # -------------------------------------------------------- Textvergleich

    def test_text_vergleich_mit_kontext(self) -> None:
        self._backup()
        self._write("a.txt", _zeilen(10).replace("Zeile 5\n", "Zeile fünf\n"))
        second = self._backup()
        result = diff_file(self.repo, second["id"], "a.txt", context=1)
        self.assertEqual(result["mode"], "text")
        self.assertEqual(result["path"], "a.txt")
        self.assertEqual(result["to_snapshot_id"], second["id"])
        self.assertEqual(
            [line["op"] for line in result["lines"]], [" ", "-", "+", " "]
        )
        minus = result["lines"][1]
        plus = result["lines"][2]
        self.assertEqual(minus["text"], "Zeile 5")
        self.assertEqual(minus["old_line"], 5)
        self.assertIsNone(minus["new_line"])
        self.assertEqual(plus["text"], "Zeile fünf")
        self.assertIsNone(plus["old_line"])
        self.assertEqual(plus["new_line"], 5)
        self.assertFalse(result["truncated"])
        self.assertEqual(result["context"], 1)

    def test_neue_datei_hat_keine_alte_seite(self) -> None:
        self._backup()
        self._write("neu.txt", "frisch\n")
        second = self._backup()
        result = diff_file(self.repo, second["id"], "neu.txt")
        self.assertIsNone(result["old"])
        self.assertEqual(result["new"]["size_bytes"], len("frisch\n"))
        self.assertEqual([line["op"] for line in result["lines"]], ["+"])

    def test_geloeschte_datei_hat_keine_neue_seite(self) -> None:
        self._backup()
        os.remove(os.path.join(self.source, "a.txt"))
        second = self._backup()
        result = diff_file(self.repo, second["id"], "a.txt")
        self.assertIsNone(result["new"])
        self.assertIsNotNone(result["old"])
        self.assertEqual({line["op"] for line in result["lines"]}, {"-"})

    def test_against_waehlt_den_stand(self) -> None:
        first = self._backup()
        self._write("a.txt", _zeilen(10).replace("Zeile 5\n", "Zeile fünf\n"))
        self._backup()
        self._write("a.txt", _zeilen(10).replace("Zeile 5\n", "Zeile fünf\n")
                    .replace("Zeile 7\n", "Zeile sieben\n"))
        third = self._backup()
        gegen_ersten = diff_file(
            self.repo, third["id"], "a.txt", against=first["id"], context=0
        )
        self.assertEqual(gegen_ersten["from_snapshot_id"], first["id"])
        self.assertEqual(
            [line["op"] for line in gegen_ersten["lines"]], ["-", "+", "-", "+"]
        )


    # ------------------------------------------------------------ Grenzen

    def test_binaerdatei_nach_endung(self) -> None:
        with open(os.path.join(self.source, "bild.jpg"), "wb") as handle:
            handle.write(b"\xff\xd8\xff\xe0" + bytes(range(64)))
        self._backup()
        with open(os.path.join(self.source, "bild.jpg"), "wb") as handle:
            handle.write(b"\xff\xd8\xff\xe0" + bytes(range(128)))
        second = self._backup()
        result = diff_file(self.repo, second["id"], "bild.jpg")
        self.assertEqual(result["mode"], "binary")
        self.assertEqual(result["lines"], [])
        self.assertIsNotNone(result["old"])
        self.assertIsNotNone(result["new"])
        self.assertNotEqual(result["old"]["size_bytes"], result["new"]["size_bytes"])

    def test_nul_bytes_sind_binaer(self) -> None:
        with open(os.path.join(self.source, "daten.txt"), "wb") as handle:
            handle.write(b"a\0bb")
        self._backup()
        with open(os.path.join(self.source, "daten.txt"), "wb") as handle:
            handle.write(b"a\0ccc")
        second = self._backup()
        result = diff_file(self.repo, second["id"], "daten.txt")
        self.assertEqual(result["mode"], "binary")
        self.assertEqual(result["lines"], [])

    def test_kappung_auf_200_zeilen(self) -> None:
        self._backup()
        self._write("a.txt", _zeilen(300, prefix="Anders"))
        second = self._backup()
        result = diff_file(self.repo, second["id"], "a.txt", context=0)
        self.assertTrue(result["truncated"])
        self.assertEqual(len(result["lines"]), MAX_LINES)
        self.assertEqual(result["lines"][0]["op"], "-")

    def test_grosse_textdatei_wird_nicht_verglichen(self) -> None:
        gross = "x" * (MAX_TEXT_BYTES + 1024) + "\n"
        self._write("gross.txt", gross)
        self._backup()
        self._write("gross.txt", gross + "noch eine Zeile\n")
        second = self._backup()
        result = diff_file(self.repo, second["id"], "gross.txt")
        self.assertEqual(result["mode"], "text")
        self.assertEqual(result["lines"], [])
        self.assertTrue(result["truncated"])

    def test_unbekannter_pfad_meldet_path_not_found(self) -> None:
        snapshot = self._backup()
        with self.assertRaises(PathNotFound):
            diff_file(self.repo, snapshot["id"], "gibtsnicht.txt")

    def test_erster_snapshot_hat_keinen_vorgaenger(self) -> None:
        snapshot = self._backup()
        result = diff_file(self.repo, snapshot["id"], "a.txt")
        self.assertIsNone(result["from_snapshot_id"])
        self.assertIsNone(result["old"])
        # Ohne Vorgänger ist die Datei „neu" – also nur `+`-Zeilen, keine Lüge.
        self.assertEqual({line["op"] for line in result["lines"]}, {"+"})
        self.assertFalse(result["truncated"])


if __name__ == "__main__":
    unittest.main()
