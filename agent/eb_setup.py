"""SSH-Zugang einrichten (Assistent, ab Motor 0.6.0).

Macht aus „Server + Benutzer + Passwort" einen funktionierenden
Schlüssel-Zugang – ohne dass der Nutzer `ssh-keygen`, `authorized_keys` oder
`ssh/config` kennen muss:

1. Schlüssel erzeugen, falls nicht vorhanden (`ssh-keygen`).
2. Prüfen, ob der Schlüssel schon funktioniert (`ssh -o BatchMode=yes`).
3. Sonst den Public Key am Ziel hinterlegen – **einmalig mit Passwort**
   (`SSH_ASKPASS`, kein TTY; das Passwort steht nur in einer 0600-Datei im
   Temp-Ordner, die sofort gelöscht wird):
   * Linux: `~/.ssh/authorized_keys` (Rechte 700/600)
   * Windows: `C:\\ProgramData\\ssh\\administrators_authorized_keys` + ACL
     (nur SYSTEM und Administratoren – sonst verweigert Windows-OpenSSH den
     Schlüssel); kein PowerShell (`Get-*` hängt auf SOUNDSTATION).
4. `~/.ssh/config`-Eintrag schreiben (Alias, HostName, User, Port,
   IdentityFile) – bestehende Einträge bleiben.
5. Verbindung testen.
"""

from __future__ import annotations

import os
import shlex
import shutil
import subprocess
import tempfile

#: Schlüssel, den der Assistent anlegt/benutzt.
KEY_NAME = "id_ed25519_easybackup"

#: Kommentar im Public Key (auch als Wiedererkennung am Ziel).
KEY_COMMENT = "easy-backup"

#: Datei, in die Windows-OpenSSH die Schlüssel von Administratoren erwartet.
WINDOWS_ADMIN_KEYS = r"C:\ProgramData\ssh\administrators_authorized_keys"


class SetupError(RuntimeError):
    """Einrichtung gescheitert – der Aufrufer muss es im Klartext melden."""


def key_path_default() -> str:
    return os.path.expanduser("~/.ssh/%s" % KEY_NAME)


def alias_for(host: str) -> str:
    """Kurzname für `~/.ssh/config`, z. B. `easy-backup-192-168-1-25`."""
    cleaned = "".join(char if char.isalnum() else "-" for char in host.strip().lower())
    cleaned = "-".join(part for part in cleaned.split("-") if part)
    return "easy-backup-%s" % (cleaned or "server")


def ensure_key(key_path: str) -> str:
    """Legt den Schlüssel an, falls er fehlt; gibt den Public Key zurück."""
    public = key_path + ".pub"
    if not (os.path.exists(key_path) and os.path.exists(public)):
        os.makedirs(os.path.dirname(key_path), exist_ok=True)
        try:
            subprocess.run(
                [
                    "ssh-keygen",
                    "-t",
                    "ed25519",
                    "-f",
                    key_path,
                    "-N",
                    "",
                    "-C",
                    KEY_COMMENT,
                ],
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                timeout=60,
                check=True,
            )
        except FileNotFoundError:
            raise SetupError("`ssh-keygen` ist nicht vorhanden.")
        except subprocess.CalledProcessError as error:
            raise SetupError(
                "Schlüssel konnte nicht erzeugt werden: %s"
                % (error.stderr or b"").decode("utf-8", "replace").strip()[:200]
            )
    with open(public, "r", encoding="utf-8") as handle:
        return handle.read().strip()


def posix_commands(public_key: str) -> list[str]:
    """Befehle am Linux-Ziel (idempotent)."""
    key = shlex.quote(public_key)
    return [
        "mkdir -p ~/.ssh && chmod 700 ~/.ssh",
        "touch ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys",
        "grep -qxF %s ~/.ssh/authorized_keys || echo %s >> ~/.ssh/authorized_keys"
        % (key, key),
    ]


def windows_commands(public_key: str) -> list[str]:
    """Befehle am Windows-Ziel (cmd, kein PowerShell)."""
    line = public_key.strip()
    unsafe = [char for char in line if char in '&|<>^%"']
    if unsafe:
        raise SetupError(
            "Der Public Key enthält Zeichen, die die Windows-Shell nicht sicher "
            "überträgt: %s" % " ".join(sorted(set(unsafe)))
        )
    return [
        'cmd /c if not exist "C:\\ProgramData\\ssh" mkdir "C:\\ProgramData\\ssh"',
        # Anhängen nur, wenn der Kommentar noch nicht in der Datei steht.
        'cmd /c findstr /C:"%s" "%s" >nul 2>&1 || echo %s>> "%s"'
        % (KEY_COMMENT, WINDOWS_ADMIN_KEYS, line, WINDOWS_ADMIN_KEYS),
        # ACL: nur SYSTEM und Administratoren – sonst lehnt Windows den Schlüssel ab.
        'cmd /c icacls "%s" /inheritance:r /grant *S-1-5-32-544:F /grant *S-1-5-18:F'
        % WINDOWS_ADMIN_KEYS,
    ]


def config_block(alias: str, host: str, user: str, port: int, key_path: str) -> str:
    """Block für `~/.ssh/config`."""
    return (
        "Host %s\n"
        "    HostName %s\n"
        "    User %s\n"
        "    Port %d\n"
        "    IdentityFile %s\n"
    ) % (alias, host, user, port, key_path)


def write_config(
    alias: str,
    host: str,
    user: str,
    port: int,
    key_path: str,
    config_path: str | None = None,
) -> str:
    """Schreibt den Block in `~/.ssh/config` (vorhandener Block wird ersetzt)."""
    path = config_path or os.path.expanduser("~/.ssh/config")
    block = config_block(alias, host, user, port, key_path)
    existing = ""
    if os.path.exists(path):
        with open(path, "r", encoding="utf-8") as handle:
            existing = handle.read()
    lines = existing.splitlines(keepends=True)
    kept: list[str] = []
    skipping = False
    for line in lines:
        stripped = line.strip()
        if stripped.lower().startswith("host "):
            skipping = stripped.split(None, 1)[1].strip() == alias
        if not skipping:
            kept.append(line)
    text = "".join(kept)
    if text and not text.endswith("\n"):
        text += "\n"
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as handle:
        handle.write(text + ("\n" if text else "") + block)
    os.chmod(path, 0o600)
    return block


def _run(argv: list[str], *, password: str | None = None, timeout: int = 60):
    """Subprocess; mit `password` über SSH_ASKPASS (kein TTY, nichts bleibt liegen)."""
    if password is None:
        try:
            proc = subprocess.run(
                argv,
                stdin=subprocess.DEVNULL,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                timeout=timeout,
            )
        except subprocess.TimeoutExpired:
            raise SetupError("Verbindung hat das Zeitlimit überschritten.")
        except FileNotFoundError:
            raise SetupError("`ssh` ist nicht vorhanden.")
        return (
            proc.returncode,
            proc.stdout.decode("utf-8", "replace"),
            proc.stderr.decode("utf-8", "replace"),
        )
    tmpdir = tempfile.mkdtemp(prefix="eb-setup-")
    try:
        passfile = os.path.join(tmpdir, "pass")
        with open(passfile, "w", encoding="utf-8") as handle:
            handle.write(password)
        os.chmod(passfile, 0o600)
        script = os.path.join(tmpdir, "askpass.sh")
        with open(script, "w", encoding="utf-8") as handle:
            handle.write("#!/bin/sh\ncat %s\n" % shlex.quote(passfile))
        os.chmod(script, 0o700)
        env = dict(os.environ)
        env["SSH_ASKPASS"] = script
        env["SSH_ASKPASS_REQUIRE"] = "force"
        env.setdefault("DISPLAY", ":0")
        try:
            proc = subprocess.run(
                argv,
                env=env,
                stdin=subprocess.DEVNULL,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                start_new_session=True,
                timeout=timeout,
            )
        except subprocess.TimeoutExpired:
            raise SetupError("Verbindung hat das Zeitlimit überschritten.")
        except FileNotFoundError:
            raise SetupError("`ssh` ist nicht vorhanden.")
        return (
            proc.returncode,
            proc.stdout.decode("utf-8", "replace"),
            proc.stderr.decode("utf-8", "replace"),
        )
    finally:
        shutil.rmtree(tmpdir, ignore_errors=True)


def _key_login_works(dest: str, key_path: str, port: int) -> bool:
    """Klappt die Anmeldung schon mit dem Schlüssel (ohne Passwort)?"""
    code, out, _err = _run(
        [
            "ssh",
            "-o",
            "BatchMode=yes",
            "-o",
            "ConnectTimeout=8",
            "-o",
            "IdentitiesOnly=yes",
            "-o",
            "StrictHostKeyChecking=accept-new",
            "-i",
            key_path,
            "-p",
            str(port),
            dest,
            "echo ok",
        ]
    )
    return code == 0 and "ok" in out


def _password_ssh(dest: str, port: int, command: str) -> list[str]:
    """SSH-Aufruf mit Passwort (einmalig) – kein Schlüssel, kein TTY."""
    return [
        "ssh",
        "-T",
        "-o",
        "StrictHostKeyChecking=accept-new",
        "-o",
        "NumberOfPasswordPrompts=1",
        "-o",
        "PubkeyAuthentication=no",
        "-o",
        "PreferredAuthentications=password,keyboard-interactive",
        "-o",
        "ConnectTimeout=10",
        "-p",
        str(port),
        dest,
        command,
    ]


def is_windows_target(dest: str, port: int, password: str) -> bool:
    """`uname -s` antwortet nur auf Linux/macOS – sonst gilt Windows."""
    code, out, _err = _run(_password_ssh(dest, port, "uname -s"), password=password)
    return not (code == 0 and "linux" in out.lower())


def setup(
    host: str,
    user: str,
    password: str | None = None,
    port: int = 22,
    alias: str | None = None,
    key_path: str | None = None,
    config_path: str | None = None,
) -> dict:
    """Richtet den Schlüssel-Zugang ein (Ablauf siehe Modul-Docstring)."""
    if not host.strip() or not user.strip():
        raise SetupError("Host und Benutzer werden gebraucht.")
    steps: list[str] = []
    key = key_path or key_path_default()
    public_key = ensure_key(key)
    steps.append("Schlüssel: %s" % key)
    target_alias = alias or alias_for(host)
    dest = "%s@%s" % (user, host)

    if _key_login_works(dest, key, port):
        steps.append("Schlüssel-Anmeldung klappt bereits – kein Passwort nötig.")
    else:
        if not password:
            raise SetupError(
                "Der Schlüssel ist am Ziel noch nicht hinterlegt – für die "
                "erste Einrichtung wird das Passwort gebraucht."
            )
        windows = is_windows_target(dest, port, password)
        commands = windows_commands(public_key) if windows else posix_commands(public_key)
        for command in commands:
            code, out, err = _run(
                _password_ssh(dest, port, command), password=password
            )
            if code != 0:
                raise SetupError(
                    "Schritt am Ziel gescheitert: %s"
                    % (err or out or "unbekannter Fehler").strip()[:300]
                )
        steps.append(
            "Public Key am Ziel hinterlegt (%s)." % ("Windows" if windows else "Linux")
        )

    write_config(target_alias, host, user, port, key, config_path=config_path)
    steps.append("~/.ssh/config: Host %s" % target_alias)

    ok = _key_login_works(target_alias, key, port)
    steps.append("Verbindungstest: %s" % ("OK" if ok else "fehlgeschlagen"))
    return {"ok": ok, "alias": target_alias, "key": key, "steps": steps}


