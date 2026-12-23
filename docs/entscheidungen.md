# Entscheidungen (ADR)

Format je Eintrag: **ID · Thema · Status · Entscheidung · Begründung**.
Status: `entschieden` (gilt) · `offen` (braucht deine Freigabe) · `verworfen`.

---

## D1 · VM als Backup-Knoten — **entschieden: verworfen**

Die VM `Xebian1_02` wird nicht mehr genutzt (23.12.2026).
*Begründung:* CPU zu schwach für Host+VM parallel, Ressourcenverschwendung,
Nutzen geringer als gedacht. Backups laufen direkt gegen das Windows-System.

## D2 · Zielvolume — **entschieden: `E:` (BUDISC, NTFS)**

2 TB WD Red, seit 23.12.2026 13:38 als NTFS nutzbar, 1,82 TiB frei.
*Begründung:* NTFS kennt große Dateien/ACLs/lange Pfade – FAT32 auf `K:`/`L:`
kann das nicht. SMART sauber (197 = 0, 5 = 0).

## D3 · Kein Auto-Backup — **entschieden**

Sicherung nur auf bewusste Auslösung („Push"), keine Hintergrund-Snapshots.
*Begründung:* Erfahrung mit Automatik-Tools (AirSync u. a.) war unzuverlässig;
Nachvollziehbarkeit geht vor Komfort.

## D4 · GUI = Flutter-Desktop (Windows + Linux) — **entschieden** (23.12.2026)

Beide Systeme zeigen dieselbe Oberfläche („wie GitHub, aber lokal").
Technologie ist **Flutter**; eine **Web-GUI ist ausgeschlossen**.
*Begründung:* ein Code für Windows/Linux (später Android), Nutzer will Flutter
lernen und einsetzen. Built mit `flutter analyze` + `flutter test`.

## D5 · Motor / Snapshot-Engine — **offen**

Kandidaten: `restic` (Empfehlung: single binary, Win+Linux, Dedupe, `diff`,
`check`), `kopia` (ähnlich, GUI dünn), eigener Hash-Baum (kein Restore-Komfort).
*Zu klären:* Ist `restic.exe` auf SOUNDSTATION akzeptabel (eine Datei, kein Dienst)?

## D6 · Transport — **offen (Vorschlag SSH/SFTP)**

SSH ist vorhanden und gehärtet (key-only). SMB würde eine Freigabe *und* eine
Firewall-Ausnahme im Profil *Public* brauchen.

## D7 · Umfang der Quellen — **offen**

Heute: `K:` und `L:` (FAT32, nur lesen). Später evtl. WSL-Home `renderstation`.
*Zu entscheiden:* ganze Laufwerke oder ausgewählte Ordner (`BACKUP`, `BU-Data`,
`ai-hq`, `homeBACKUP_RSYNC`)?

## D8 · GitHub-Remote — **entschieden** (23.12.2026)

Remote existiert: `fl-tech-design/easy-backup`, **public**, `origin/main`.
*Begründung:* Issues und Verlauf zentral, Zugriff per `gh`. Keine Secrets im
Repo (`.gitignore` schützt `.env`, `*.key`, `*.pem`, `repo-password*`).

## D9 · Retention — **offen**

Wie viele Snapshots bleiben? Vorschlag: letzte 10 + 6 monatliche.

## D10 · Was wird *nicht* gesichert — **offen**

Vorschlag: Systemordner (`C:\Windows`, `Program Files`), `$RECYCLE.BIN`,
`System Volume Information`, Browser-Caches, VM-Images.

## D11 · Mehrere Geräte auf demselben Stand — **offen**

Wunsch: ein Datensatz (~120 GB) gleich auf allen Geräten, ohne dass jedes Gerät
alles lokal hält. *Zu klären:* zentrales Manifest mit Prüfsummen oder
Verteilung der Dateien selbst; Konfliktfall (zwei Geräte, zwei Änderungen);
Mobilgeräte. Bearbeitung: **Issue #8**.
