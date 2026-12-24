"""Tests für den SSH-Assistenten (Motor 0.6.0).

Kein Netz nötig: das Verhalten von `ssh` wird ersetzt (`eb_setup._run`),
der Schlüssel kommt aus dem Test.
"""

import os
import shutil
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

import eb_setup
from eb_setup import (
    SetupError,
    alias_for,
    config_block,
    posix_commands,
    setup,
    windows_commands,
    write_config,
)

PUBLIC_KEY = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAITestKey easy-backup"


def _read(path):
    with open(path, encoding="utf-8") as handle:
        return handle.read()


class BuilderTest(unittest.TestCase):
    def test_alias_aus_ip_und_hostname(self):
        self.assertEqual(alias_for("192.168.1.25"), "easy-backup-192-168-1-25")
        self.assertEqual(alias_for("SOUNDSTATION"), "easy-backup-soundstation")
        self.assertEqual(alias_for("  "), "easy-backup-server")

    def test_config_block(self):
        block = config_block("easy-backup-x", "192.168.1.25", "hansp", 22, "/k/id")
        self.assertIn("Host easy-backup-x\n", block)
        self.assertIn("    HostName 192.168.1.25\n", block)
        self.assertIn("    User hansp\n", block)
        self.assertIn("    IdentityFile /k/id\n", block)

    def test_posix_befehle_schuetzen_vor_doppelten_eintraegen(self):
        commands = posix_commands(PUBLIC_KEY)
        self.assertTrue(any("authorized_keys" in c for c in commands))
        self.assertTrue(any("grep -qxF" in c for c in commands))
        self.assertTrue(any("chmod 600" in c for c in commands))

    def test_windows_befehle_nutzen_admin_schluesseldatei_und_acl(self):
        commands = windows_commands(PUBLIC_KEY)
        joined = " ".join(commands)
        self.assertIn(r"C:\ProgramData\ssh\administrators_authorized_keys", joined)
        self.assertIn("icacls", joined)
        self.assertIn("*S-1-5-32-544", joined)
        self.assertIn("*S-1-5-18", joined)
        self.assertNotIn("powershell", joined.lower())

    def test_windows_befehle_lehnen_unsichere_zeichen_ab(self):
        with self.assertRaises(SetupError):
            windows_commands("ssh-ed25519 AAAA&calc easy-backup")


class WriteConfigTest(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp(prefix="eb-setup-test-")
        self.config = os.path.join(self.dir, "config")

    def tearDown(self):
        shutil.rmtree(self.dir, ignore_errors=True)

    def test_neue_datei_bekommt_den_block(self):
        write_config("easy-backup-x", "1.2.3.4", "user", 22, "/k", config_path=self.config)
        text = _read(self.config)
        self.assertIn("Host easy-backup-x", text)
        self.assertIn("HostName 1.2.3.4", text)

    def test_bestehende_eintraege_bleiben_und_block_wird_ersetzt(self):
        with open(self.config, "w", encoding="utf-8") as handle:
            handle.write("Host aihq01-server-host\n    HostName 192.168.1.25\n")
        write_config("easy-backup-x", "1.2.3.4", "user", 22, "/k", config_path=self.config)
        write_config("easy-backup-x", "5.6.7.8", "user", 22, "/k", config_path=self.config)
        text = _read(self.config)
        self.assertIn("Host aihq01-server-host", text)
        self.assertIn("HostName 5.6.7.8", text)
        self.assertNotIn("1.2.3.4", text)
        self.assertEqual(text.count("Host easy-backup-x"), 1)


class SetupAblaufTest(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp(prefix="eb-setup-test-")
        self.config = os.path.join(self.dir, "config")

    def tearDown(self):
        shutil.rmtree(self.dir, ignore_errors=True)

    def _key(self, _path):
        return PUBLIC_KEY

    def test_schluessel_klappt_schon_dann_kein_passwort(self):
        calls = []

        def fake_run(argv, password=None, timeout=60):
            calls.append((argv, password))
            return (0, "ok", "")

        with mock.patch.object(eb_setup, "ensure_key", self._key), mock.patch.object(
            eb_setup, "_run", fake_run
        ):
            result = setup("1.2.3.4", "user", config_path=self.config)

        self.assertTrue(result["ok"])
        self.assertEqual(result["alias"], "easy-backup-1-2-3-4")
        self.assertTrue(all(password is None for _argv, password in calls))
        text = _read(self.config)
        self.assertIn("Host easy-backup-1-2-3-4", text)

    def test_windows_ziel_bekommt_passwort_einmalig(self):
        calls = []

        def fake_run(argv, password=None, timeout=60):
            calls.append((argv, password))
            if password is None:
                return (1, "", "Permission denied")
            if argv[-1] == "uname -s":
                return (1, "", "'uname' is not recognized")
            return (0, "", "")

        with mock.patch.object(eb_setup, "ensure_key", self._key), mock.patch.object(
            eb_setup, "_run", fake_run
        ), mock.patch.object(eb_setup, "_key_login_works", side_effect=[False, True]):
            result = setup(
                "192.168.1.25", "hansp", password="geheim", config_path=self.config
            )

        self.assertTrue(result["ok"])
        password_calls = [argv for argv, password in calls if password == "geheim"]
        joined = " ".join(" ".join(argv) for argv in password_calls)
        self.assertIn("administrators_authorized_keys", joined)
        self.assertIn("icacls", joined)
        self.assertIn("Windows", " ".join(result["steps"]))

    def test_ohne_passwort_und_ohne_schluessel_ist_es_ein_fehler(self):
        with mock.patch.object(eb_setup, "ensure_key", self._key), mock.patch.object(
            eb_setup, "_key_login_works", return_value=False
        ):
            with self.assertRaises(SetupError):
                setup("1.2.3.4", "user", config_path=self.config)

    def test_fehlender_host_ist_ein_fehler(self):
        with self.assertRaises(SetupError):
            setup("", "user")


if __name__ == "__main__":
    unittest.main()

