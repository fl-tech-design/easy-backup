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

## D5 · Motor / Snapshot-Engine — **entschieden: eigenes Chunk-Format** (23.12.2026)

Eigenes Repository-Format nach **`docs/format.md` v1**: Dateien werden in feste
**1-MiB-Blöcke** geteilt, je Block `SHA-256` über die **Originalbytes**, bereits
bekannte Blöcke werden nur referenziert (**Dedupe**), neue Blöcke mit `zlib`
komprimiert in **Pack-Dateien** (max. 1 GiB) geschrieben, Index in **SQLite**,
Snapshots und Manifeste als JSON.
Sprache: **Python 3.12 im `.venv`**, **nur Standardbibliothek** – keine
Installation im System, keine zusätzlichen Pakete (`hashlib`, `zlib`, `sqlite3`
sind eingebaut).

*Begründung:* volle Kontrolle über Format und Bedienung („super einfach, super
schnell"), kein Fremdprogramm auf SOUNDSTATION, **null Installationen** auf
beiden Systemen, derselbe Code auf Windows und Linux, und die GUI liest
dieselben JSON-Dateien, die der Motor schreibt. Die Reihenfolge **„Format vor
Code"** ist eingehalten: die Spezifikation liegt vor der ersten Codezeile.

*Verworfen:*
- **restic** – technisch die stärkste Option (Dedupe, `check`, `restore`,
  verschlüsselt), aber Fremd-Binary auf dem Ziel, Format nicht selbst
  beherrschbar. Bleibt **Referenz** für Vergleiche und Notfall-Idee.
- **kopia** – technisch gleichwertig, aber weniger verbreitet und dünnere Doku.
- **Rust single-binary** – würde Windows-Target **plus** mingw-w64 im System
  verlangen (zwei Installationen) und 2–3× mehr Code für dasselbe Ergebnis. Das
  Format ist sprachneutral – ein späterer Wechsel der Sprache erfordert **keine**
  Neu-Sicherung.
- **Eigenbau ohne Blöcke** (Datei als Ganzes) – kein Dedupe, jede Änderung zieht
  die ganze Datei nach.

*Folgen:* Ticket #5 legt **kein** restic-Repo an, sondern initialisiert
`E:\backup-repo` im eigenen Format. Verschlüsselung (`enc`) und
inhaltsabhängige Blockgrenzen (`chunking`) sind im Format **reserviert**, aber
nicht Teil von v1. Tests laufen mit `unittest` (Standard), nicht mit `pytest`.

## D6 · Transport — **entschieden: SSH/SFTP über das System-OpenSSH** (23.12.2026)

SSH ist vorhanden und gehärtet (key-only). SMB ist **nicht** nutzbar: Port 445
auf SOUNDSTATION nicht erreichbar, Firewall in allen drei Profilen aktiv, in WSL
fehlt CIFS.

*Entscheidung:* Die Engine läuft **beim Client** (Python, Standardbibliothek,
kein SSH-Client im Code), baut das Repo **lokal** auf und überträgt es mit dem
vorhandenen `sftp`/`ssh` als Unterprozess nach `host:/E:/<Zielordner>`.
Gemessen (23.12.): **1,9 MB/s** hoch, 2,9 MB/s herunter – das 2,4-GHz-WLAN
(Signal 60 %) ist der Flaschenhals, nicht die Kompression.

*Begründung:* kein eigenes Netzprotokoll, keine Installation, dasselbe
gehärtete SSH wie die Administration. `paramiko` wäre ein Paket und damit nach
D5 ausgeschlossen.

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

## D11 · Mehrere Geräte auf demselben Stand — **entschieden: bidirektional mit Original-Knoten** (23.12.2026)

Wunsch: ein Datensatz (~120 GB) auf allen Geräten gleich, und **jedes Gerät darf
seine Dateien bearbeiten** (nicht nur holen). SOUNDSTATION bleibt das
**Original**; zusätzlich wird das Repo **wöchentlich offline** auf eine externe
Platte kopiert. Bearbeitung: **Issue #8**, Beschreibung in
`docs/architektur.md` → „Mehrere Geräte auf demselben Stand".

*Entscheidung:* Abgleich **nur auf Auslösung** (D3 unverändert) per SSH/SFTP
(D6) gegen das Repo auf `E:`. Verglichen wird **dreiseitig**: `base` (Manifest
des letzten gemeinsamen Stands, über `parent` erreichbar) · `lokal` (Scan des
Geräts) · `original` (Hub-Stand) – über die vorhandenen Prüfsummen (Datei-Hash
`h`, Block-IDs; `docs/format.md` § 10/§ 11). Jedes Gerät sichert unter eigenem
`tag`; geschrieben wird nur **nacheinander** (Sperrdatei, Format § 16).

**Konfliktregel „nichts überschreiben":** Haben beide Seiten denselben Pfad
unterschiedlich geändert – oder löscht eine Seite, während die andere ändert –
bleibt der **Original-Stand** im Pfad stehen. Die **Geräte-Fassung** wird
daneben als `name (Konflikt <gerät> <JJJJ-MM-TT HHMM>).<endung>` abgelegt und
beim nächsten Lauf mitgesichert. Beide Fassungen liegen im Repo, nichts
verschwindet automatisch.

*Begründung:* Reines Holen (Hub-only) deckt den Wunsch nicht ab, weil auf den
Arbeitsplätzen bearbeitet wird. Die Prüfsummen des Formats beantworten „ist das
dieselbe Datei?" und „wer ist veraltet" bereits – es fehlt nur die Regel für den
Fall, dass **beide** geändert haben. „Nichts überschreiben" ist die einzige
Variante **ohne Datenverlust** und ohne Automatik: mtime ist auf FAT32 und über
Zeitzonen hinweg unzuverlässig (2-Sekunden-Auflösung, lokale Zeit), „neuester
gewinnt" könnte still Arbeit verwerfen. Die Konfliktkopie liegt im selben
Ordner → sie wird ohne Zusatzmechanik gesichert und in der GUI sichtbar.

*Verworfen:*
- **Hub-only (Geräte holen nur)** – der Nutzer bearbeitet Dateien auch auf den
  Arbeitsplätzen.
- **„Neuester Stand gewinnt" (mtime)** – einfach, aber mtime ist zwischen FAT32,
  NTFS und Linux kein verlässlicher Vergleich; stiller Verlust möglich.
- **„SOUNDSTATION gewinnt" ohne Kopie** – überschreibt Arbeit des Geräts.
- **Automatischer Peer-to-Peer-Sync (Syncthing-artig)** – kein Hintergrund-Dienst
  (D3) und kein zweiter Zustandsspeicher neben dem Repo.

*Folgen:* **Kein Formatbruch** – alles läuft über Manifeste und das bestehende
Repo; „mehrere Clients" heißt hier *nacheinander*, wie in Format § 16
vorgesehen. Neuer Code (Drei-Wege-Vergleich, Konfliktkopie, Geräte-Zustand
„letzter gemeinsamer Snapshot") gehört in ein **eigenes Ticket**; #8 selbst
bleibt Doku. Offen in diesem Eintrag: **Frage 4** (Mobilgeräte – nur holen oder
auch schreiben?) und die Aufbewahrung der Offline-Kopie (**D9**).
