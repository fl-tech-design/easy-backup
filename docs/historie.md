# Historie – Easy Backup

Ausgelagert aus `PROJECT.md` (Ticket #21, 2026-12-24) – **Inhalt 1:1 übernommen**,
nichts umformuliert. Hier steht die Ticket-Chronologie mit Messwerten und Abnahmen;
**was jetzt gilt, steht in `PROJECT.md`**.
Tickets selbst leben ausschließlich in GitHub:
`gh issue list -R fl-tech-design/easy-backup --state all`

- **Ticket-Neuordnung + Befund „Bibliothek bricht nach 1 GiB ab" (24.12.2026,
  16:25; keine Code-Änderung, kein Versions-Bump):**
  * **Befund (read-only aus Repo, Log und Ziel):** aktives Repo ist
    **`~/.config/easy_backup/repo`** (nicht das Staging-Repo). `repo.json` 15:41:41
    angelegt (Motor 0.6.0) · **15:47:28** `packs/0001.pack` =
    1 073 905 570 B / **2578 Blöcke** (Pack voll bei 1 GiB) → **Abbruch**: kein
    Snapshot, kein Manifest, keine `jobs.jsonl`-Zeile für Bibliothek · **15:57:59**
    Conan **erfolgreich** (25 Dateien, 21 MiB, 31 neue Blöcke, 1,08 s, `complete`)
    · **16:02:51** Push: 7 Dateien, **1 096 497 878 B in ~5 min** – davon 1,02 GiB
    der **Waisen-Pack** aus dem abgebrochenen Lauf.
  * `verify` lokal: **2609 Blöcke, 2 Packs, 1 Snapshot · OK**; die 2578 Blöcke
    hängen an keinem Snapshot. Ziel `E:\Backup 01` hat dieselben Dateien
    (`repo.json`, `packs/0001.pack`, `packs/0002.pack`, 1 Snapshot, 1 Manifest,
    `logs/jobs.jsonl`). Kein OOM, kein Timeout in `backup_runner.dart`; der Motor
    schreibt bei Fehler **keinen** `failed`-Snapshot → Ursache noch offen.
  * **Quellen:** `/mnt/d/home_main/Bibliothek` = **44 005 896 192 B / 8113 Dateien**,
    `/mnt/d/home_main/Bilder/Conan` = 22 073 344 B · Tempo über `/mnt/d` (9p)
    ≈ **1 GiB je 6 min**.
  * **Klartext-Frage des Nutzers beantwortet:** im Repo liegen **keine** Dateien
    im Ordnerbaum – 1-MiB-Blöcke, SHA-256-adressiert, `zlib`, in Packs (max. 1 GiB);
    Namen/Pfade nur im Manifest-JSON; Herausholen nur über `restore`/GUI;
    `enc: none`.
  * **Tickets neu geordnet (Nutzerentscheidung, Nummer = Reihenfolge):**
    #25 Abbruch nach 1 GiB · #26 home_main auf `E:` · #27 Restore vom Ziel ·
    #28 Kompression/Transport · #29 Vorschau/Datamanager · #30 Bildvergleich ·
    #31 Manifest als Block · #32 Verschlüsselungskonzept · #33 Offline-Kopie ·
    #34 zweites Gerät/Spiegel · #35 3D-Konzept. **Geschlossen mit Verweis:**
    #10→#28, #12→#27, #13→#31, #14→#35, #16→#30, #17→#29, #18→#26,
    #19→#33+#34, #20→#32, #24→#34. Offen sind nur noch **#25–#35**.
- **Abschluss 24.12.2026, 15:45 (keine Code-Änderung, kein Versions-Bump):**
  Der Nutzer hat die App abgenommen („die App sieht gar nicht schlecht aus",
  „wir wären hier fertig"). **#22** und **#23** sind mit Kommentar
  **geschlossen**; **#24** ist angelegt (weiteres Gerät im Heimnetz als
  Backup-Server testen – die App ist dafür schon gebaut: kein festes Laufwerk,
  Assistent, ein `host`-Alias in `engine.json`). Bewusst offen und nur notiert:
  Status-Texte „nur lesbar"/„kein Repository", der deaktivierte
  „Trockenlauf"-Knopf, der Name „Agent" für den Motor (Verwechslung mit
  KI-Agent; Umbenennung in „Motor" nicht entschieden). Offene Tickets:
  #10, #12, #13, #14, #16, #17, #18, #19, #20, #24.

- **SSH-Assistent + Laufwerk aus dem Ziel + Backup-Name (24.12. 15:20, Motor
  0.5.0 → 0.6.0, GUI 0.10.0 → 0.11.0; kein Format-Wechsel; Ticket #23):**
  * **Kein festes `E:` mehr:** `EngineSettings.remoteTarget` (fest `…/E:/…`) ist
    durch `remoteTargetFor(mount)` ersetzt; die Platte kommt aus dem der Quelle
    zugeordneten Ziel. Beim Sichern wird das Ziel geprüft: kein Ziel, FAT32
    (`readonly`), `full`, `missing`, `error` → Klartext-Meldung, **nichts wird
    gesichert**.
  * **Karte in Alltagssprache:** Feld „Rechner (SSH-Ziel)" entfernt, aus
    „Zielordner" wird **„Backup-Name"**; Host und Pfade bleiben beim Speichern
    erhalten (`copyWith`).
  * **Motor-Befehl `setup`** (`agent/eb_setup.py`): erzeugt
    `~/.ssh/id_ed25519_easybackup` per `ssh-keygen`, prüft, ob der Schlüssel
    schon geht (`ssh -o BatchMode=yes`), hinterlegt ihn sonst **einmalig mit
    Passwort** (`SSH_ASKPASS`, kein TTY; Passwort nur in einer 0600-Datei im
    Temp-Ordner, sofort gelöscht): Linux `~/.ssh/authorized_keys` (700/600),
    Windows `C:\ProgramData\ssh\administrators_authorized_keys` + `icacls`
    nur SYSTEM/Administratoren; danach `~/.ssh/config`-Block
    (`easy-backup-<host>`) und Verbindungstest. Das Passwort kommt über
    **stdin** (nicht als Argument – sonst stünde es in der Prozessliste).
    Kein PowerShell.
  * **Messung 24.12. (SOUNDSTATION, Testdatei in `C:\Windows\Temp`, sofort
    gelöscht):** `findstr … || echo <key>>> datei` ist idempotent (2 Läufe →
    1 Eintrag), `icacls` setzt `SYSTEM:(F)` + `Administratoren:(F)`.
  * **GUI:** Knopf „Server einrichten" auf der Ziele-Seite → Dialog (Server,
    Benutzer, Passwort einmalig); nach Erfolg übernimmt die App den neuen
    Alias in `engine.json` und lädt die Ziele neu.
  * **Tests:** Motor 72 → **83** (`agent/tests/test_setup.py`), GUI 200 → **209**
    (`engine_setup_test.dart`, Dialog-Tests).

  GUI 0.9.0 → 0.10.0; kein Format-Wechsel):**
  * **Warum vorher nur E: und L: zu sehen waren:** Die Ziele kamen aus der
    fest eingebauten Beispieldatei `app/assets/mock/targets.json` (2 Einträge
    vom 23.12.) – kein Scan, `K:`/`C:` fehlten dort einfach.
  * **Motor-Befehl `targets`** (`agent/eb_targets.py`): fragt am Ziel per
    System-SSH `wmic logicaldisk get caption,volumename,filesystem,size,
    freespace,drivetype /format:csv` ab (nur `DriveType` 3 = lokale Platte),
    prüft je Laufwerk `cmd /c if exist "<LW>\<Zielordner>\repo.json"`.
    Status: FAT32/exFAT → `readonly`, 0 frei → `full`, Repo da → `ok`, sonst
    `uninitialized`. `encrypted` bleibt `null` (keine BitLocker-Abfrage).
  * **Messung 24.12. (SOUNDSTATION):** C: NTFS 521 GiB frei · **E: BUDISC**
    NTFS 1,82 TiB frei, kein Repo (`uninitialized`) · K: 4 TERA T1 FAT32
    `readonly` · L: 4 TERA T2 FAT32 `readonly`.
  * **GUI:** `EngineTargetSource` ruft `targets --host … --folder … --json`;
    die Beispieldatei bleibt nur für Tests, der „Mock-Daten"-Hinweis ist weg.
  * **Zielordner speichert automatisch:** Der Knopf „Zielordner merken" ist
    entfernt (600 ms nach der Eingabe wird `engine.json` geschrieben, danach
    werden die Ziele still neu gescannt); Pfadangaben mit `/` oder `\` werden
    weiter abgelehnt, leere Felder fallen auf die Vorgaben zurück.
  * **Tests:** Motor 58 → **72** (14 neue in `agent/tests/test_targets.py`),
    GUI 194 → **200** (3 Auto-Speichern, 3 `EngineTargetSource`).

  unverändert 0.4.0, kein Format-Wechsel; Arbeitsauftrag des Nutzers, Ticket
  noch nicht angelegt):**
  * **Navigationsreihenfolge:** links jetzt **Quellen → Ziele → Änderungen**
    (Quellen zuoberst; die App startet auf „Backup-Quellen").
  * **Quelle entfernen:** jede Quellen-Karte hat einen Knopf **Entfernen** mit
    Rückfrage; die Meldung stellt klar, dass nur der Eintrag in
    `sources.json` verschwindet und im Repo alles bleibt. Neue Schlüssel
    `source-remove-<id>`, `remove-source-dialog`, `remove-source-cancel`,
    `remove-source-confirm`.
  * **Rechner-Feld entfernt:** „Rechner (leer = dieser Rechner)" im Dialog
    „Quelle hinzufügen" (`add-source-host`) ist weg. Es war reine Beschriftung
    (`origin.host`, `kind: remote`) – der Motor bekam immer nur `source.path`,
    das Ziel kommt aus `engine.json`. Neue Quellen sind immer `kind: local`.
  * **Mock-Hinweis weg:** „Mock-Daten: app/assets/mock/sources.json" im leeren
    Zustand gelöscht.
  * **Daten aufgeräumt:** `~/.config/easy_backup/sources.json` = `[]`
    (die 4 Test-/Beispielquellen `k-backup`, `k-ai-hq`, `wsl-home`,
    `…testdata/Testordner1` sind entfernt; Sicherung unter
    `sources.json.bak-2026-12-24`). Wichtig: `[]` statt Datei löschen – sonst
    fällt die App auf die Mock-Liste zurück.
  * **Tests:** 191 → **194** (neu: Entfernen mit Rückfrage, Abbrechen,
    Dialog ohne Rechner-Feld); `flutter analyze` 0 Issues.

  abgeschlossen 2026-12-24 (nur Doku/Abnahme, kein Code, kein Versions-Bump,
  kein Repo-Format-Wechsel, `docs/plan.md` + `README.md` nachgezogen):**
  * **Vollformat erfolgreich:** Der um 00:00 geplante Task formtierte nicht
    (siehe Nachtrag unten); der Nutzer startete die Vollformatierung **manuell**
    – sie lief diesmal **komplett durch** und endete **24.12. 05:14:10**
    (Ntfs-Ereignis **Id 98**: „Volume „E:\" … ist fehlerfrei. Es ist keine
    Aktion erforderlich."). Dauer ≈ 5 h ⇒ **Vollformat**, kein Quickformat.
  * **Belege (11:2x gemessen):** `fsutil` → Volumename **BUDISC**, **NTFS**,
    Lese-/Schreibzugriff; **Volumeseriennummer 0x50398DA5** (vorher
    `F887-7509` ⇒ Volume neu erstellt); `wmic logicaldisk` → Size
    2 000 397 791 232 B, **frei 2 000 227 913 728 B (1,82 TiB)**; `dir E:\` →
    leer (altes `E:\Backup 01` ist weg, erwartet); kein `format`-Prozess in
    `tasklist`; Disk-Aktivität `2 E:` = 0 B/s.
  * **Eventlog** (System, ab 24.12. 00:00, Ids 7/51/153/129/157/98): **nur**
    das Id-98-Ereignis ⇒ **keine Sektor-/Disk-Fehler**.
  * **SMART:** WD20EFRX (E:) **5 = 0, 197 = 0, 198 = 0, 199 = 0**,
    PredictFailure **False**, 20 909 h, 29 °C · ST4000DM000 (K:/L:)
    **199 = 6107 konstant**, 5/197/198 = 0 · Samsung SSD 850 EVO (C:) 5 = 0,
    199 = 0, PredictFailure False.
  * **Altlasten auf SOUNDSTATION entfernt (24.12. 11:25):** Aufgabe
    `FormatE_Voll` **gelöscht** (`schtasks /delete /f`; Abfrage danach →
    „Das System kann die angegebene Datei nicht finden") und
    `C:\Users\hansp\format-e.bat` (672 B) **gelöscht** (`dir` → „Datei nicht
    gefunden"). Kein offenes Batch-Fenster (nur Session-0-`cmd.exe` der
    Dienste). **Nicht** angefasst: Eventlog-Einträge (bleiben als Nachweis).
    Dokumentiert mit Rückbaubefehl (Skriptinhalt 1:1) in
    `/home/tohan/backups/soundstation-aenderungen.md`.
  * **Fazit:** Der Hänger vom 23.12. (5,4 %) hat sich beim zweiten Lauf **nicht
    wiederholt**; die Ursache bleibt ungeklärt, ist aber nicht reproduzierbar.
- **Vorgemerkt, noch kein Code – Ticket #17 „Vorschau vor dem Sichern"
  (GitHub-Stil, Wunsch 24.12.):** Vor dem Lauf zeigt die App die Änderungen
  (neu/geändert/gelöscht), man hakt Dateien an (oder alle) und bestätigt mit
  grünem Haken – nur Angehaktes landet im Repo; Abbrechen lässt alles
  unberührt. Motor-Voraussetzung: `backup --include <pfad>` (heute gibt es nur
  `--exclude`); die Kandidatenliste liefert `diff` schon heute, ohne zu
  schreiben. Sinnvoll erst, wenn ein Grundbackup auf dem frisch formatierten
  `E:` steht (#7).
- **Ticket #15 „Datei-Vergleich auf echten Daten" (23.12., Motor 0.3.0 → 0.4.0,
  GUI 0.7.0 → 0.8.0, **Issue #15 CLOSED** – Text am Gerät abgenommen):** Der
  Klick auf eine Zeile zeigt jetzt den **echten** Vergleich aus dem Repo
  (vorher Mock → „Vergleich nicht verfügbar").
  * **Motor `agent/eb_filediff.py` (neu):** `diff_file()` setzt den Inhalt aus
    den Block-IDs des Manifests zusammen (`repo.get_block`, Symlink = Ziel),
    vergleicht mit `difflib.SequenceMatcher` und liefert exakt das Objekt aus
    `docs/api.md`: `path`, `mode` (`text`/`binary`), `from_snapshot_id`,
    `to_snapshot_id`, `context`, `old`/`new` (Größe/Datum), `lines`
    (`op`/`old_line`/`new_line`/`text`), `truncated`.
  * **Grenzen (Vertrag):** Kontext Vorgabe 5 (`--context`), **200 Zeilen**
    Antwort mit `truncated`, Binärdatei → `mode: binary` + `lines: []`
    (Endung aus `ALREADY_COMPRESSED`, NUL-Byte oder nicht UTF-8 lesbar),
    Textdateien **über 1 MiB** → `text` mit `lines: []` + `truncated: true`
    (dieselbe Grenze wie `DiffFile.maxTextDiffBytes`). Ohne `--against` gilt
    der `parent`; erster Snapshot ⇒ `from_snapshot_id: null`, Datei zählt als
    `neu` (alle Zeilen `+`).
  * **`agent/main.py`:** neuer Befehl `diff-file --repo … --snapshot … --path …
    [--against …] [--context 5] [--json]`; fehlender Pfad → JSON mit
    `"code": "PATH_NOT_FOUND"` und Exit 2 (GUI zeigt dann „nicht verfügbar").
    `VERSION` + `agent/VERSION` = **0.4.0**.
  * **GUI:** `DiffFileSource.loadFile()` hat jetzt `snapshotId`/
    `againstSnapshotId` (Mock sucht weiter nur über den Pfad);
    `lib/data/engine_diff_file_source.dart` (neu) ruft den Motor,
    `PATH_NOT_FOUND` ⇒ `null`, andere Fehler ⇒ `CatalogError` im Klartext.
    `change_screen.dart` gibt beide Stände aus dem gewählten `Diff` mit.
    `appVersion` + `pubspec.yaml` = **0.8.0**.
  * **Prüfstand 23.12.:** `unittest` **58 grün** (vorher 48; neu
    `tests/test_filediff.py` mit 10 Fällen: Kontext, neu, gelöscht,
    `--against`, Binär per Endung, Binär per NUL, Kappung 200, >1 MiB,
    unbekannter Pfad, erster Snapshot) · `flutter analyze` 0 Issues ·
    `flutter test` **191 grün** (vorher 186; neu `engine_diff_file_source_test`
    mit 5 Fällen, 2 Erwartungen in `change_screen_test`) ·
    `flutter build linux --debug` ok, App mit neuem Build gestartet.
  * **Gegen die Realität geprüft (read-only, Staging-Repo):** `diff-file` für
    `2026-12-23T233531` / `Notizen-1.txt` gegen `2026-12-23T233028` → Text mit
    Kontext, `+`-Zeilen „Version 2"; über `EngineDiffFileSource` dieselben
    Werte (169 → 239 Bytes), unbekannter Pfad ⇒ `null`.
  * **Bilddateien:** erscheinen als `binary` – Größe/Datum alt→neu, keine
    Vorschau. Der Bild-Vergleich (alt/neu nebeneinander, später Auswahl) ist
    **Ticket #16**.
  * **Kleinigkeit notiert (nicht gebaut):** Layout-Feinschliff im Diff-Dialog
    (z. B. ein kleiner Link), Wunsch des Nutzers vom 23.12. – kein Ticket,
    bei Gelegenheit.

- **Ticket #11, Schritte 1–3 „GUI auf echten Repo-Daten" (23.12., Motor
  0.2.0 → 0.3.0, GUI 0.6.0 → 0.7.0, noch kein Commit):** Die Screens lesen
  nicht mehr die Mock-Dateien, sondern das Repo.
  * **Motor `agent/eb_catalog.py` (neu):** `build_catalog(repo)` liest
    `snapshots/*.json` + `manifests/*.json` – **kein Scan der Quelle, kein
    Hashen, kein Schreiben.** Je Quelle: `last_snapshot` (Zeit, Dateien, Bytes,
    `new_files`/`changed_files`/`deleted_files`, `blocks_new`, `bytes_new`,
    `duration_ms`), `changes_since_last`, Änderungsliste Manifest↔Manifest
    (`new`/`changed`/`deleted`, Größe + Datum alt→neu, `is_text: null`),
    `truncated` (Grenze **500** Einträge) und `entries_unknown`. Gruppiert wird
    nach `source` (Absolutpfad), sortiert über `order_key()` (Snapshot-ID mit
    `-2`-Zusatz zählt als neuer als die Basis).
  * **`agent/main.py`:** neuer Befehl `catalog --repo … [--json]`
    (`{"ok":true,"motor_version":"0.3.0","catalog":{…}}`), Textausgabe mit
    Quelle · letzter Snapshot · Änderung · erster 20 Pfade; `VERSION = "0.3.0"`,
    `agent/VERSION` = 0.3.0. Nichts wird geraten: fehlt das Manifest des
    letzten Snapshots oder der Vorgänger, bleibt `entries: []` +
    `entries_unknown: true` (Zahlen aus `stats` bleiben stehen); nur
    `failed`-Snapshots ⇒ `last_snapshot: null`.
  * **GUI `app/lib/models/catalog.dart` (neu):** `Catalog`, `CatalogSource`,
    `CatalogSnapshot` nach `docs/api.md`; `Catalog.forPath()` vergleicht den
    **exakten** Pfad (nur schließende Trenner werden ignoriert) – kein Raten,
    kein Teilpfad. `Catalog.empty` = noch kein Repo.
  * **GUI `app/lib/data/catalog_source.dart` (neu):** `EngineCatalogSource`
    ruft `python3 <agentPath> catalog --repo … --json` (Muster wie
    `backup_runner.dart`), fehlendes `repo.json` ⇒ `Catalog.empty` **ohne**
    Motoraufruf, sonst `CatalogError` im Klartext. `parseCatalog()` prüfbar
    getrennt; `jobsFromCatalog()`/`diffsFromCatalog()` übersetzen in die
    vorhandenen Modelle `Job`/`Diff`; `StoredSourceSource` = eigene Ablage
    (`sources.json`), sonst Mock-Liste; `CatalogJobSource`/`CatalogDiffSource`
    bedienen die unveränderten Schnittstellen `JobSource`/`DiffSource`.
  * **`app/lib/main.dart`:** `JobRepository()`/`DiffRepository()` ersetzt,
    beide Screens teilen sich **eine** Anbindung; `Änderungen`-Screen bekommt
    die Quellen jetzt aus der echten Ablage. `appVersion` + `pubspec.yaml`
    = **0.7.0**.
  * **Nachladen nach einem Lauf (Nachtrag 23.12.):** `SourceScreen` lädt nach
    einem **erfolgreichen** Lauf selbst neu (`_load()`) und meldet es über
    `onDataChanged`; `HomeShell` zählt `_dataToken` hoch → `ChangeScreen`
    bekommt einen neuen `ValueKey` und lädt die echten Änderungen; beim Öffnen
    des „Änderungen"-Tabs wird der Token ebenfalls erhöht (immer letzter
    Stand). Fehlgeschlagene Läufe lösen kein Nachladen aus.
  * **Zahlen-Semantik (bewusst):** `bytes_transferred` = `bytes_new` (im Lauf
    **neu geschriebene** Bytes, nicht die Quellgröße); `mode` immer `backup`,
    `finishedAt` bleibt `null` – kein erfundenes Ende.
  * **Prüfstand 23.12.:** `unittest` **48 grün** (vorher 39; neu
    `tests/test_catalog.py` mit 9 Fällen: leerer Katalog, erster Snapshot,
    neu/geändert/gelöscht, nur-`failed`, fehlendes Manifest, fehlender
    Vorgänger, Kappung, Ordnung `-2`, `diff_manifests` ohne Hashes) ·
    `flutter analyze` 0 Issues · `flutter test` **186 grün** (vorher 173; neu
    `catalog_test` 4 Fälle, `catalog_source_test` 7 Fälle, 2 Fälle
    Nachladen in `source_screen_test`) ·
    `flutter build linux --debug` erfolgreich, App gestartet (Log ohne Fehler).
  * **Gegen die Realität geprüft:** `catalog` auf dem Staging-Repo
    `/home/tohan/easy-backup-repo` → 1 Quelle, `last_snapshot
    2026-12-23T205309`, 2 Dateien / 410,3 KiB, `+0/0/−0`, `duration_ms: 6`;
    End-to-End-Lauf (Temp-Repo, 2 Snapshots, eine Textänderung + ein JPG)
    über `EngineCatalogSource` → `new: c.jpg`, `changed: a.txt` ✓.
  * **Offen in #11:** Schritt 4 „Diff-Ansicht auf echte Manifeste" ist für die
    **Liste** erledigt; der **Klick-Vergleich** war offen und ist jetzt
    **Ticket #15** (Motor 0.4.0 + GUI 0.8.0, siehe oben).
    `E:\Backup 01` wird um 24.12. 00:00 gelöscht, danach neu sichern.
- **Nebenbefund (nicht geändert):** `Repo.snapshots()` sortiert nach Dateiname;
  bei zwei Sicherungen in derselben Sekunde (`…-2`) steht die ältere Fassung
  vorn, d. h. `repo.last_complete_snapshot()` kann den falschen Vorgänger
  liefern. Der Katalog umgeht das über `order_key()`; `backup`/`diff` selbst
  sind unverändert → gehört in ein eigenes Ticket (nicht ohne Freigabe
  angefasst).

- **Ticket #10, Schritt 3 „Delta-Push" (23.12., Motor 0.1.0 → 0.2.0):**
  `push` überträgt nur noch Dateien, die am Ziel fehlen oder eine **andere
  Größe** haben (Packs sind nach `seal_packs()` unveränderlich, Snapshots/
  Manifeste je Lauf neu).
  * `agent/eb_transfer.py`: neu `parse_listing()` (wertet `sftp ls -l` streng
    aus – Ordner, `sftp>`-Echo und Fehlerzeilen fallen weg), `local_sizes()`,
    `plan_push()` (rein rechnerisch, damit ohne Netz prüfbar), `remote_sizes()`
    (ein `ls -l` je Ordner, führendes `-` lässt Fehler übergehen), 
    `_log_transfer()` → `logs/jobs.jsonl` (`kind: transfer`, `files_sent`,
    `bytes_sent`, `files_skipped`, `files_total`, `delta`).
    `push(..., force=False)`: Ist die Ziel-Liste nicht lesbar, wird **alles**
    gesendet – nie ein unvollständiger Push. Ergebnis: `files`/`bytes` =
    tatsächlich übertragen, dazu `files_total`/`bytes_total`/`files_skipped`.
  * `agent/main.py`: `push --full` (Notausgang, alles übertragen); Textzeilen
    „X von Y Dateien (A von B), N unverändert übersprungen".
  * **Prüfstand:** `python3 -m unittest discover -s tests -t .` → **39 Tests
    grün** (vorher 20; neu `tests/test_transfer.py` mit 19 Fällen: Listing-
    Parser 6, Delta-Entscheidung 5, Ziel-Liste 2, `push` 6). `--version` zeigt
    `Easy Backup Motor 0.2.0`.
  * **Gegen die Realität geprüft (read-only):** `sftp`-Listing auf
    SOUNDSTATION liefert `drwx****** 1 - - 0 Dec 23 20:43 index` /
    `-rw-****** 1 - - 271 Dec 23 20:53 repo.json` → Parser liest
    `{'repo.json': 271}`, Ordner werden verworfen.
  * **Echter Delta-Nachweis auf `E:` steht aus** (Vollformat 24.12. 00:00 löscht
    das Repo). **Offen in #10:** Schritt 1 (5 GHz/Kabel messen), Schritt 2
    (`ssh -c`, `Compression=no`), Schritt 4 (parallele Kompression – CPU ist
    nicht der Flaschenhals). GUI bleibt unverändert gültig (liest `files`/
    `bytes`, Label „Übertragen" stimmt jetzt genauer).
- **Ticket #8, Konzept D11 (23.12., nur Doku – kein Code, kein Versions-Bump,
  Commit `3ec5e99`, **Issue #8 CLOSED**):**
  mehrere Geräte auf demselben Stand (Doku `docs/architektur.md` → „Mehrere
  Geräte", ADR **D11 entschieden** in `docs/entscheidungen.md`).
  * **Modell:** bidirektional mit **Original-Knoten**. SOUNDSTATION / `E:\Backup 01`
    ist das Original, jedes Gerät darf seine Dateien bearbeiten. Abgleich **nur
    auf Auslösung** (D3) per SSH/SFTP (D6).
  * **Verfahren:** Drei-Wege-Vergleich je Pfad – `base` (Manifest des letzten
    gemeinsamen Snapshot, über `parent`) · `lokal` (Scan, `diff`-Verfahren,
    schreibt nichts) · `original` (Hub-Stand) – entschieden über die vorhandenen
    Hashes (`h`, Block-IDs; `docs/format.md` § 10/§ 11). Jedes Gerät sichert
    unter eigenem `tag`, Schreiben nur **nacheinander** (Sperrdatei, § 16).
  * **Konfliktregel „nichts überschreiben":** Original-Stand bleibt, Geräte-Fassung
    daneben als `name (Konflikt <gerät> <JJJJ-MM-TT HHMM>).<endung>` im selben
    Ordner → beide im Repo, in der GUI sichtbar; nichts verschwindet automatisch.
    Löschung gegen Änderung = ebenfalls Konflikt, Löschung wird nicht vollzogen.
  * **Offline-Kopie:** **wöchentlich** externe Platte an SOUNDSTATION, Dateikopie
    des Repos (`repo.json`, `packs/`, `index/`, `snapshots/`, `manifests/`,
    `logs/`) + `verify` als Gegenprobe; Anzahl der Generationen → **D9 offen**.
  * **Grenzen (im Konzept benannt):** kein Text-Merge · ein Schreiber gleichzeitig ·
    1,9/2,9 MB/s → 120 GB ≈ 11–17 h je Richtung, **Delta-Push seit Motor 0.2.0
    vorhanden** (#10 Schritt 3) · kein selektives Block-Holen · FAT32-`mtime`
    unzuverlässig, Hashes entscheiden · **Mobilgeräte offen (Frage 4 des
    Tickets)** · `enc: none`.
  * **Code fehlt:** Drei-Wege-Vergleich, Konfliktkopie, Geräte-Zustand „letzter
    gemeinsamer Snapshot" → eigenes Ticket, **noch nicht angelegt**.
- **Ticket #6, grafische Diff-Ansicht (23.12., GUI 0.6.0, Commit `d8fbc80`,
  Doku `3254a21`, Issue #6 CLOSED):**
  der Klick-Vergleich aus #4 zeigt jetzt **zwei Spalten** – links alt, rechts
  neu (Standard), umschaltbar auf „vereint".
  * `lib/models/diff_pair.dart` (**neu**): `DiffPairRow` (links/rechts, eine
    Seite darf fehlen) + `pairDiffLines()` – Kontext-Zeilen stehen allein,
    alles zwischen zwei Kontext-Zeilen ist **ein** Änderungs-Block, darin
    werden `-` und `+` **paarweise** gegenübergestellt (Reihenfolge im Block
    egal, Rest-Zeilen einseitig). Rein rechnerisch, ohne Widget → prüfbar.
  * `lib/models/diff_file.dart`: `maxTextDiffBytes = 1 MiB` +
    `exceedsTextLimit` (alter **oder** neuer Stand über 1 MiB; unbekannte
    Größen zählen nicht als zu groß). **Nur GUI**, `docs/api.md` unverändert.
  * `lib/ui/change_screen.dart`: Dialog jetzt **fensterabhängig** (max.
    1180 × 720 px statt 760 × 520), Kopfzeile mit Zusammenfassung +
    `SegmentedButton` „Nebeneinander / Vereint" (`diff-view-toggle`,
    Segmente `diff-view-sideBySide` / `diff-view-unified`), Split-Ansicht
    `change-detail-split` (Spaltenköpfe `diff-split-label-old|-new`, Zeilen
    `diff-pair-$i`, Zellen `diff-cell-old-$i` / `diff-cell-new-$i`, gleiche
    Höhe je Paar über `IntrinsicHeight`, Farbe statt `-`/`+`, Zeilennummer je
    Seite). Über 1 MiB: `change-detail-too-large` mit „Kein Diff, nur
    Metadaten" + Größe/Datum. Vereinigt-Ansicht unverändert (`_diffLine`).
  * **Prüfstand 23.12.:** `flutter analyze` 0 Issues · `flutter test`
    **173 grün** (vorher 159; neu `diff_pair_test` 8 Fälle, 4 Fälle
    `exceedsTextLimit`, 2 Widget-Fälle für Umschalter und 1-MiB-Hinweis) ·
    `flutter build linux --debug` erfolgreich.
- **Ticket #5, Etappe 1 (23.12., Motor 0.1.0, GUI 0.5.0, Commit `1866e62`):
  erster echter Lauf.**
  * `agent/` nach `docs/format.md` v1, **nur Standardbibliothek**, 3.9+3.12-tauglich:
    `main.py` (CLI + `VERSION = "0.1.0"`, Exit-Codes 0/1/2/3, `--json` für die GUI),
    `eb_repo.py` (repo.json, Sperre, Packs mit `<IB`-Record + `fsync`, SQLite-Index
    mit WAL/`synchronous=FULL`, `index rebuild`), `eb_engine.py` (Scan, Backup,
    Diff, Restore mit Hash-Pflichtprüfung, Verify inkl. Datei-Hashes),
    `eb_transfer.py` (`sftp -b`-Push/Pull), `eb_util.py`.
  * **Dedupe greift auch innerhalb eines Laufs** (`PackWriter.pending_ids`) –
    ohne das wäre derselbe Block im offenen Pack doppelt geschrieben worden.
  * **Prüfstand:** `python -m unittest discover -s tests -t .` → **20 Tests grün**
    (Roundtrip 5 Dateien inkl. 0 Byte/1 MiB/>1 MiB/Umlaute, Leerlauf 0 neue
    Blöcke, Änderung mitten im Inhalt = 1 Block, Diff neu/geändert/gelöscht,
    Restore ohne `--force` überschreibt nicht, manipulierter Block erkannt,
    Index-Verlust + Rebuild, Sperre mit lebendem Prozess/verwaist).
  * **Echter Lauf:** `Testordner1` (2 Textdateien, 410 KiB) → Repo
    `/home/tohan/easy-backup-repo` (Staging) → `sftp`-Push nach
    **`E:\Backup 01`** auf SOUNDSTATION (`repo.json`, `packs/0001.pack`,
    `index/index.db`, `snapshots/`, `manifests/`, `logs/`). Zweiter Lauf:
    **0 neue Blöcke**, 10 Dateien / 49 KB übertragen.
  * Kompression wirkt: 420 169 B Text → **11 602 B** Pack.
  * **GUI 0.5.0:** `lib/data/engine_settings.dart` (`engine.json`: Rechner,
    Zielordner, Repo-Pfad, Motor-Pfad), `lib/data/backup_runner.dart`
    (`Process.run(python3, …)`, JSON-Auswertung, Fehler im Klartext),
    Ziel-Screen mit Karte „Zielordner merken", Quellen-Screen mit **aktiver**
    Schaltfläche „Sichern" + Ergebnisdialog. Ohne `backupRunner` bleibt alles
    wie in #3 (Mock) – die alten Tests laufen unverändert.
  * **Prüfstand GUI:** `flutter analyze` 0 Issues · `flutter test` **159 grün**
    (vorher 152; neu `engine_settings_test`, `backup_runner_test`).
  * **Testdaten:** `testdata/Testordner1/` (in `.gitignore`).
- **D6 entschieden (23.12.): SSH/SFTP über das System-OpenSSH.** Gemessen:
  **1,9 MB/s** hoch / 2,9 MB/s herunter; SMB ist zu (Port 445, Firewall in allen
  Profilen aktiv, kein CIFS in WSL), ICMP blockiert. WLAN: 144 Mbit/s, Signal
  60 %, Kanal 1 (2,4 GHz) → 100 GB ≈ 15 h. Eigene Ticket-Idee „Durchsatz".
- **Änderungen-Screen (Ticket #4, GUI 0.4.0, Issue #4 CLOSED, Commit `ca5a1f7`):**

  * `lib/models/diff.dart` (`ChangeKind` new/changed/deleted, `DiffEntry` mit
    **alt und neu getrennt**: `oldSizeBytes`/`newSizeBytes` +
    `oldModifiedAt`/`newModifiedAt` + `isText`, `Diff` mit `counts`,
    `entries`, `truncated`), `lib/models/diff_file.dart` (`DiffFileMode`
    text/binary, `DiffLineOp` Kontext/`-`/`+`, `DiffLine` mit alten/neuen
    Zeilennummern, `DiffFile`).
  * `lib/data/diff_source.dart` (`DiffRepository` → `assets/mock/diffs.json`),
    `lib/data/diff_file_source.dart` (`DiffFileRepository` →
    `assets/mock/diff_files.json`, Suchindex `path`, `null` = 404
    `PATH_NOT_FOUND`).
  * `lib/ui/change_screen.dart`: Zustände lädt/Fehler/leer/geladen,
    Quellen-Auswahl, Stand-Zeile (`from → to`), Filter
    (Alle/Neu/Geändert/Gelöscht), **drei Gruppen mit Anzahl** (Zahl aus
    `counts`, `?` wenn unbekannt), Zeile je Datei mit `alt:`/`neu:`
    (Größe + Datum, `—` wo der Stand fehlt) und Symbol.
  * **Vergleich erst auf Klick** (Dialog): lädt nur diese eine Datei über
    `DiffFileSource`; Textdateien zeigen Zeilen alt → neu mit Kontext
    (5 Zeilen), Zeilennummern und `-`/`+` (rot/grün), max. 200 Zeilen mit
    Hinweis „Gekürzt"; Binärdateien zeigen „Kein Textvergleich – Binärdatei"
    plus Größe/Datum; fehlender Vergleich → eigener Hinweis.
  * **Flüssig bei 500 Einträgen:** flache Liste aus Gruppen-Köpfen und
    Einträgen über `ListView.builder` (`SliverChildBuilderDelegate`), im Test
    mit 500 Einträgen bis zum letzten gescrollt.
  * `lib/util/status_colors.dart` um `addedColor`/`removedColor` erweitert
    (dark-fähig). `main.dart`: dritte Navigationsschiene „Änderungen",
    `appVersion = 0.4.0`; `pubspec.yaml` 0.4.0 + zwei neue Assets.
  * **Prüfstand 23.12.:** `flutter analyze` 0 Issues · `flutter test`
    **152 grün** (vorher 110) · neue Tests: `diff_test`,
    `diff_file_test`, `diff_source_test`, `diff_file_source_test`,
    `change_screen_test` (12 Fälle, davon 1 mit den echten Mock-Dateien), `home_shell_test` (+ Änderungen-Weg).
- **`docs/api.md` erweitert (23.12., Ticket #4):** Diff-Eintrag hat jetzt
  `old_size_bytes`/`new_size_bytes`/`old_modified_at`/`new_modified_at`/
  `is_text`; neuer Abschnitt „Datei-Vergleich (nur auf Klick)" mit
  `GET /snapshots/{id}/diff/file?path=…&against=…&context=5` (Vorgabe 5
  Zeilen Kontext, max. 200 Zeilen, `mode: text|binary`, `lines` mit `op`,
  `old_line`, `new_line`); `GET /snapshots/{id}/diff` von „später" auf
  **MVP**; Fehlercode `404 PATH_NOT_FOUND`; Mock-Dateien `diffs.json` und
  `diff_files.json` in der Tabelle.
- **D5 entschieden (23.12.2026, Ticket #2): eigenes Chunk-Format statt
  restic/kopia.** Spezifikation liegt vor: **`docs/format.md`** v1 (feste
  1-MiB-Blöcke, SHA-256 über Originalbytes, Dedupe, `zlib`, Pack-Dateien max.
  1 GiB, SQLite-Index, Snapshots/Manifeste als JSON, `enc`/`chunking`
  reserviert). Sprache: **Python 3.12 im `.venv`, nur Standardbibliothek** –
  keine Installation im System, keine Pakete. Tests mit `unittest`
  (`python -m unittest discover`), **nicht** `pytest`.
- **Gemessen (23.12.):** SHA-256 ≈ 1 786 MB/s (2 TB ≈ 20 min); Flaschenhals ist
  die HDD (~100–150 MB/s), nicht die Sprache. `python3 -m venv` funktioniert in
  WSL, `.venv/` ist bereits in `.gitignore`. Windows hat Python 3.9.13 **als
  Store-App** (pip 23.0.1 vorhanden, 3.9 ist seit 10/2025 ohne Updates).
- Projektbasis steht: `README.md`, `.gitignore`, `docs/*` (Plan, Optionen,
  Systeminventar, Architektur, Entscheidungen, Roadmap, Ticket-Prompt,
  **Startprompt Flutter** (Ticket #1) und **Startprompt Harddisk** (E:/SMART)).
- **`docs/api.md` liegt als Entwurf** – API-Vertrag v1, motor-neutral: Objekte,
  Endpunkte, Fehlercodes, Mock-Daten. Bewusst **nicht** entschieden: Port,
  Authentifizierung, Agent-vs.-direkter-Motor.
- **Ticket #1 fertig und abgeschlossen (23.12., Issue #1 CLOSED, Commit
  `cf7c3d8`):** `app/` ist ein
  Flutter-Projekt (0.1.0, Linux + Windows) mit Start-Screen „Backup-Ziel
  wählen" auf Mock-Daten – keine Fremdpakete. `flutter analyze`: 0 Issues,
  `flutter test`: 36 grün, `flutter build linux --debug` erfolgreich.
- **GUI-Aufbau (Ticket #1):** `lib/models/target.dart` (Target + `TargetStatus`,
  alle Felder aus `docs/api.md`), `lib/data/target_source.dart`
  (`TargetSource`-Schnittstelle + Mock-Repository), `lib/data/selection_store.dart`
  (`SelectionSink` + JSON-Datei, atomar geschrieben), `lib/ui/target_screen.dart`
  (Zustände lädt/Fehler/leer/geladen), `lib/util/format.dart`.
- **Auswahl-Ablage (eigene JSON-Datei, keine DB, kein `shared_preferences`):**
  Linux `~/.config/easy_backup/selection.json`, Windows
  `%APPDATA%\easy_backup\selection.json`, Inhalt `{"target_id":…,"saved_at":…}`.
  Im selben Ordner liegen `sources.json` (Quellen + Zuordnung, #3) und
  `settings.json` (Erscheinungsbild, #9).
- **Dark Mode (23.12., GUI 0.3.0, Issue #9 CLOSED, Commit `fee458f`):** Die App
  startet **dunkel**
  (`darkTheme` + `themeMode`, bewusst **kein** `system`-Modus). Umschalter
  unten in der Navigationsschiene (Mond/Sonne, Tooltip „Hell umschalten" /
  „Dunkel umschalten"); die Wahl liegt in `settings.json`
  (`SettingsStore`, Bauart wie `selection.json`, kaputte Datei → Standard
  dunkel, kein Absturz). Feste Farben sind dark-fähig gemacht:
  `lib/util/status_colors.dart` (`warningColor`/`okColor` wählen je
  Helligkeit `amber.shade400`/`green.shade400` statt `…900`/`…700`).
  Prüfstand: `flutter analyze` 0 Issues · `flutter test` **110 grün** ·
  Linux-Debug-Build erfolgreich und gestartet.
- **Ticket #3 fertig und abgeschlossen (23.12., GUI 0.2.0, Issue #3 CLOSED,
  Commit `e33e283`):** Screen „Quellen" mit Anlegen, Ziel-Zuordnung und
  Status-Karte.
  * `lib/models/source.dart` (`Source`, `SourceKind` local/remote, `toJson`,
    `suggestId` aus dem Pfad), `lib/models/job.dart` (`Job`, `JobMode`,
    `JobState`, `JobResult`), `lib/models/source_status.dart`
    (`SourceStatus.fromJobs` = neuester Job je Quelle).
  * `lib/data/source_source.dart`, `job_source.dart` (Mock-Loader, Muster wie
    `target_source.dart`), `source_store.dart` (`sources.json` im
    Config-Verzeichnis, atomar), `folder_picker.dart`, `config_dir.dart`
    (Ortslogik, jetzt auch von `SelectionStore` genutzt).
  * `lib/ui/source_screen.dart`: Zustände lädt/Fehler/leer/geladen, Status-Karte
    (letzter Snapshot, +neu/geändert/−gelöscht, Dauer, Bytes), Warnung bei
    „nicht zugeordnet", „Trockenlauf"/„Sichern" **deaktiviert** mit Tooltip
    „Motor noch nicht angebunden", Dialog mit Ordner-Dialog **oder** Pfad,
    doppelte Pfade werden abgelehnt.
  * `main.dart`: `HomeShell` mit **Navigationsschiene „Ziele · Quellen"**
    (`IndexedStack`, beide Screens bleiben geladen).
  * **Erstes Fremdpaket im Projekt:** `file_selector ^1.1.0` (offiziell von
    flutter.dev, Windows + Linux nativ, kein `zenity`) – Entscheidung des
    Nutzers am 23.12. Mock-Daten: `app/assets/mock/sources.json` (3 Quellen,
    `wsl-home` ohne Ziel) und `jobs.json` (1 Sicherung `done`, 1 Trockenlauf
    `done`, 1 Lauf `failed` mit `TARGET_FULL`).
  * **Prüfstand 23.12.:** `flutter analyze` 0 Issues · `flutter test` **94
    grün** · `flutter build linux --debug` erfolgreich.
- **Mock-Daten:** `targets.json` (`budisc`, `tera-t2`), **`sources.json`**
  (3 Quellen), **`jobs.json`** (3 Läufe), **`diffs.json`** (Änderungen für
  `k-backup` – `truncated: true`, und `k-ai-hq`) und **`diff_files.json`**
  (7 Datei-Vergleiche, Suche über `path`) – alle im Aufbau identisch zu den
  Live-Antworten aus `docs/api.md`. Es fehlt nur noch `health.json`.
- **Remote existiert**: `origin` = `fl-tech-design/easy-backup`, **public**.
- **Auf `E:` liegt derzeit KEIN Repository** – der Vollformat-Lauf am 24.12. hat
  `E:\Backup 01` (vom 23.12., Motor 0.1.0) gelöscht; `E:` ist leer (NTFS, BUDISC,
  1,82 TiB frei). Staging-Repo des Clients: `/home/tohan/easy-backup-repo`
  (unberührt, weiter für Tests nutzbar).
- **Hinweis (erledigt 24.12. 05:14):** Der Vollformat-Lauf hat `E:` samt
  `E:\Backup 01` gelöscht – gewollt. Die **Neuanlage des Repos steht noch aus**.

- **Vollformat-Verlauf (24.12.):** Der Task `FormatE_Voll`
  (`C:\Users\hansp\format-e.bat`) ist **gelöscht** – es gibt auf SOUNDSTATION
  keine Format-Automatik mehr. Der zweite, manuell gestartete Lauf lief
  vollständig durch (siehe Ticket #7 oben).

- **Vollformat-Planung für 24.12. 00:00 (erledigt, Verlauf):** geplant war
  (Task `FormatE_Voll`, `C:\Users\hansp\format-e.bat`). Am 23.12. 17:09
  verifiziert: „Bereit", aktiviert, **nur interaktiv**, `hansp` an der Konsole
  angemeldet, Standby aus → **Repo-Init erst danach**, sonst löscht das
  Format das Repo. **Am 24.12. abgeschlossen: `E:` ist leer, Task und Skript
  sind entfernt.**
- **Nachtrag 24.12. 00:1x – erster Task-Lauf brachte nichts, manuell gestartet:**
  Der Task startete um 00:00 (Status „Wird ausgeführt", Ergebnis `267009` =
  läuft), aber **`E:` schrieb 0 B/s / 0 % DiskTime** (zweimal im Abstand von
  20 s gemessen) und es gab **keinen `format`-Prozess** → `format` ist sofort
  abgebrochen, das Batch blieb bei `pause` stehen.
  * **Falle im Skript:** Die letzte Zeile ist `pause` → der **Task-Ergebnis-Code
    ist immer 0**, egal ob `format` geklappt hat. „Ergebnis 0" ist damit **kein
    Erfolgsnachweis**; das Skript selbst sagt richtig „Ergebniscode siehe oben".
  * **System-Ereignisprotokoll enthält dazu nichts** (`format` schreibt nur auf
    die Konsole); dort stehen nur alte Fehler von 14:40–14:42 (`VBoxNetLwf`,
    Service Control Manager).
  * **Jetzt manuell gestartet (durch den Nutzer, ohne Schnellformat):**
    gemessen **137 MB/s, 90 % DiskTime** auf `E:`, `fsutil fsinfo volumeinfo E:`
    meldet **„Zugriff verweigert"** – das Volume ist exklusiv gesperrt, also
    läuft die Formatierung. Rechnung: 2 TB ÷ 137 MB/s ≈ **4 h** (Skript sagt
    3–8 h). **Nicht abbrechen**, Rechner nicht schlafen legen.
  * Solange formatiert wird, ist `E:` für Repo/Zugriffe gesperrt – kein Backup,
    kein `repo.json` dort. Danach **#7** (prüfen/freigeben), dann Repo neu.
  * **Ergebnis (24.12. 05:14:10):** Die manuelle Vollformatierung lief
    **vollständig durch** – kein Hänger. Belege, SMART-Werte und das Entfernen
    der Altlasten (Task `FormatE_Voll`, `format-e.bat`) stehen oben bei
    **Ticket #7** und in `/home/tohan/backups/soundstation-aenderungen.md`.
    `E:` ist **leer und freigegeben** – der Repo-Neuaufbau (`E:\Backup 01`) ist
    damit frei. **Achtung:** `format-e.bat` existiert nicht mehr; ein erneutes
    `format E:` würde das neue Repo löschen.
- Offen (Nummern = Fragen in `docs/entscheidungen.md`): **D7** (Umfang der
  Quellen), **D9** (Retention), **D10** (was nicht gesichert wird) sowie
  **Frage 4 aus #8** (Mobilgeräte – holen oder auch schreiben?). Entschieden:
  **D4** (Flutter, kein Web), **D5** (eigenes Chunk-Format), **D6** (SSH/SFTP),
  **D11** (mehrere Geräte, bidirektional + Konfliktkopie, #8), D1–D3, D8.

## Abnahme nach `docs/format.md` § 17 (Stand 23.12.2026, Motor 0.1.0)

| # | Kriterium | Belegt durch | Stand |
|---|---|---|---|
| 1 | Roundtrip, alle Hashes gleich | `test_engine.test_roundtrip_alle_hashes_gleich` (0 B, genau 1 MiB, >1 MiB, Umlaute, Unterordner, Nullen-Datei; Quelle gelöscht → Restore → `sha256` gleich) | ✅ |
| 2 | Leerlauf: 0 neue Blöcke, schneller | Test + echter Lauf (`blocks_new: 2 → 0`, 0,02 s → 0,01 s) | ✅ |
| 3 | Änderung mitten im Inhalt → nur betroffene Blöcke | Test (`blocks_new: 1`); echter Lauf `Notizen-1.txt` → 1 Block / 198 B | ✅ |
| 4 | `verify`: Blöcke lesbar, Hashes stimmen, Manipulation erkannt | `test_manipulierter_block_wird_erkannt` (Byte im Pack verfälscht → `verify` Exit 2) + `verify` auf echtem Repo OK | ✅ |
| 5 | Abbruch mitten im Lauf → Repo bleibt benutzbar | `test_leeres_repo_ist_gueltig` (Repo ohne Snapshot gültig); **echter `kill` nicht simuliert** | ⚠️ teilweise |
| 6 | Index-Verlust → `index rebuild` → `verify` grün | `test_index_verlust_und_neuaufbau` | ✅ |
| 7 | Diff neu/geändert/gelöscht, `--dry-run` ohne Schreibzugriff | `test_diff_erkennt_neu_geaendert_geloescht`; `diff` schreibt nie ins Repo | ✅ |
| 8 | Restore ohne `--force` überschreibt nicht; Repo nie Ziel | `test_restore_ueberschreibt_nicht_ohne_force`, `test_restore_ziel_darf_nicht_das_repo_sein` | ✅ |
| 9 | Nur Standardbibliothek | frische `.venv` (`python3 -m venv`), 39/39 grün (23.12., Motor 0.2.0); Importe: `argparse, calendar, json, os, socket, sqlite3, struct, subprocess, sys, tempfile, time, zlib, hashlib, datetime` | ✅ |
| 10 | Tests ohne Installation (`unittest`, kein `pytest`) | `cd agent && python3 -m unittest discover -s tests -t .` | ✅ |

**Offen bleibt bewusst:** Punkt 5 mit echtem Abbruch (Prozess `kill` bei > 1 GB)
→ gehört in ein Folgeticket; `verify`/`restore` **auf dem Ziel** → #12.

## Ticketabschluss #5 (23.12.2026)

`Erstes echtes Backup auf E: schreiben` ist **erfüllt und geschlossen**
(Motor-Commit `1866e62`, Doku-Commit `e37d934`): eigenes
Chunk-Format (Motor 0.1.0), Transport per System-OpenSSH (D6), `complete`-
Snapshot in `E:\Backup 01`, zweiter Lauf ohne neue Blöcke, Restore-Stichprobe
hashgleich auf dem Client, `verify` grün. **Nicht** Teil dieses Tickets und in
eigene Tickets übergeben: #11 (GUI auf echten Daten), #12 (Nachweis auf dem
Ziel), #13 (Manifest als Block), #14 (3D-Konzept), #10 (Durchsatz/Delta-Push).

## Offene Punkte und Risiken (Stand 23./24.12.2026)

0. **Transport ist langsam (gemessen):** 1,9 MB/s hoch, 2,9 MB/s herunter über
   das 2,4-GHz-WLAN (Signal 60 %). 100 GB ≈ 15 h. Erste Maßnahme: 5-GHz-Kanal
   oder Kabel; danach `ssh -c` und paralleles Komprimieren prüfen. Eigenes Ticket.
0b. **Manifeste werden (noch) nicht als Block gespeichert** (Format § 10 Punkt 3
   – Struktur-Dedupe). Bewusst offen gelassen, kein Korrektheitsproblem:
   Manifeste liegen als Datei in `manifests/`. Gehört in ein Folgeticket.
0c. ~~**Push lädt immer alle Repo-Dateien neu** (kein Delta)~~ → **erledigt
   23.12., Motor 0.2.0:** Delta-Push über Größenvergleich (Ticket #10,
   Schritt 3). Offen dort nur noch Schritt 1 (5 GHz/Kabel), 2 (`ssh -c`),
   4 (parallele Kompression).
1. **Vollformat `E:` blieb hängen** (23.12.): 109,95 GB (5,4 %) geschrieben, dann
   dauerhaft 0 B/s (Prozess-I/O-Zähler konstant, `DiskWriteBytesPerSec = 0`,
   keine neuen Disk-Events). Abgebrochen, Neustart, **Quickformat erfolgreich**.
   Ursache ungeklärt: Platte, SATA-Pfad oder Windows-I/O.
   **Nachtrag 24.12.:** Der geplante Task (`format-e.bat`, `J| format E:
   /fs:ntfs /v:BUDISC /p:1 /x`) hat um 00:00 **nicht** formatiert (0 B/s, kein
   `format`-Prozess, Fenster blieb bei `pause`); Task-Ergebnis 0 ist wegen
   `pause` wertlos. Der Nutzer hat die Formatierung **manuell ohne
   Schnellformat** gestartet – **am 24.12. um 05:14:10 ohne Fehler
   abgeschlossen** (≈ 5 h, keine Disk-Fehler, SMART unverändert gut). Der Task
   `FormatE_Voll` und `C:\Users\hansp\format-e.bat` sind am 24.12. **gelöscht**.
2. **Seagate ST4000DM000:** 6107 UDMA-CRC (kumuliert, seit der Hardware-Prüfung
   konstant), Rohwert Attribut 1 steigt bei Zugriffen. Strom wurde auf den
   zweiten Netzteil-Kanal umgelegt, Stecker kontrolliert. Beobachten.
3. **785-GiB-Partition ohne Buchstaben** auf der Seagate (`Index 4`) – vor dem
   Aufräumen einmal einsehen (Buchstabe zuweisen, Inhalt prüfen).
4. **`K:`/`L:` sind FAT32** → keine Dateien > 4 GB, keine ACLs, keine langen
   Pfade. Nur als Quelle nutzen.
5. **SOUNDSTATION-PowerShell hängt** bei `Get-PhysicalDisk`, `Get-Service` (bei
   STOP_PENDING), `Format-Volume`, `Get-ScheduledTask`. Ersatzbefehle in
   `docs/system-inventar.md` → „Hängende Aufrufe".
6. `schtasks /change` verlangt das Windows-Passwort → Task mit `/create /f`
   überschreiben (interaktiv, `/it`).

## Anhang · Backlog-Spiegel (Stand 24.12.2026) – ersetzt durch GitHub Issues

Dieser Spiegel war der Anlass für Ticket #21: er veraltet sofort. Maßgeblich ist
GitHub (`gh issue list -R fl-tech-design/easy-backup --state all`); der alte Stand
bleibt hier als Historie:

## Backlog (GitHub Issues)

**Stand 24.12. 12:10: neunzehn Issues – #1–#9, #11 und #15 CLOSED;
#10, #12, #13, #14, #16, #17, #18 und #19 offen.** **#7:** am 24.12.
abgeschlossen (Vollformat durchgelaufen, Platte gesund, `E:` freigegeben,
Altlasten auf SOUNDSTATION entfernt) – nur Doku, kein Code, kein Versions-Bump.
**#11:** am 24.12. geschlossen (Schritte 1–3 umgesetzt, Schritt 4 = Klick-Vergleich
erledigt in **#15**). **#15:** am 23.12. umgesetzt (Motor 0.4.0 `diff-file`,
GUI 0.8.0) – abgenommen.
**#10** (Transport) am 24.12. neu ausgerichtet: nicht Durchsatz, sondern
**Kompression vor der Übertragung** (Daten klein halten, am Ziel entpacken) –
Delta-Push (Schritt 3) ist seit Motor 0.2.0 umgesetzt.
**#17** (Vorschau vor dem Sichern) um das **Datamanager-Zielbild** erweitert:
nur Backup-Ordner + zu sichernde Ordner, Ordner wählen → Vorschau (neu/alt)
→ anhaken (GitHub-Stil) → sichern; Ordner einzeln sicherbar.
Neu angelegt am 23.12.: **#10** Durchsatz/Delta-Push, **#11** GUI auf echten
Repo-Daten, **#12** Restore vom Ziel beweisen, **#13** Manifest als Block,
**#14** Konzept 3D-Objekte vergleichen.
**Neu angelegt am 24.12.: #18 `home_main` von Platte `D:` (renderstation,
`/mnt/d/home_main`, aktueller bereinigter Home-Stand) auf das neue `E:` sichern;
#19 Offline-Backup auf externer Harddisk (wöchentlich) + Acer Home Station als
Spiegel`** (`home_main_fl-tech-design` ist gelöscht – AI-Reste, nicht relevant).

| # | Titel | Art | Abhängigkeit |
|---|---|---|---|
| **1** | Flutter-App: Gerüst + Start-Screen „Backup-Ziel wählen" (Mock) | Code | keine – **Einstieg**, fertig 23.12. (CLOSED) |
| **3** | Flutter-App: Backup-Ordner (Quelle) wählen + Status (Mock) | Code | #1 – **fertig 23.12.** (GUI 0.2.0, Commit `e33e283`, CLOSED) |
| **4** | Flutter-App: Änderungen anzeigen (alt → neu) je Datei | Code | #3 – **umgesetzt 23.12.** (GUI 0.4.0, Commit `ca5a1f7`, CLOSED) |
| **2** | Motor wählen: restic / kopia / eigenes Verfahren (D5) | Entscheidung | keine – **fertig 23.12.: eigenes Chunk-Format** (Commit `22c1c77`, CLOSED) |
| **5** | Erstes echtes Backup auf `E:` (Repo anlegen + Snapshot) | Code/System | **fertig 23.12.** (Motor 0.1.0, GUI 0.5.0, Commit `1866e62`, CLOSED) – Folgearbeit in #11/#12/#13 |
| **7** | Harddisk `E:` nach dem Vollformat prüfen und freigeben | Hardware | **fertig 24.12.** – Vollformat 05:14:10 durch, NTFS/BUDISC/1,82 TiB frei, SMART 5/197/198/199 = 0, keine Disk-Fehler; Task + Bat **gelöscht** (CLOSED) |
| **6** | Flutter-App: grafische Diff-Ansicht (GitHub-Stil) | Code, Prio 2 | #4 – **fertig 23.12.** (GUI 0.6.0: zwei Spalten, Umschalter, 1-MiB-Grenze, CLOSED); echte Manifeste mit #11 |
| **8** | Konzept: mehrere Geräte auf denselben Stand (D11) | Konzept | nach #2 – **fertig 23.12.** (D11 entschieden: bidirektional + Konfliktkopie, `docs/architektur.md`, **CLOSED**) |
| **9** | GUI: Dark Mode (Standard dunkel, umschaltbar auf hell) | Code | nach #1/#3 – **fertig 23.12.** (GUI 0.3.0, Commit `fee458f`, CLOSED) |

**Sofort startbar (ohne Hardware):** Sync-Code nach D11, Manifest-Dedupe (#13).
**#10:** Schritt 3 (Delta-Push) ist erledigt; offen bleiben die Messungen
(5 GHz/Kabel, `ssh -c`) und die parallele Kompression – ohne Hardware nicht
sinnvoll zu erledigen.
**#7 ist erledigt (24.12.) → jetzt startbar:** Wiederaufbau von `E:\Backup 01`
(Motor 0.4.0, Repo anlegen + erster Snapshot), danach #16 (Bild-Vergleich),
#12 (Restore vom Ziel beweisen), #17 (Vorschau vor dem Sichern).

**Noch kein Issue (bewusst klein, gehört in den Harddisk-Chat):**

- 785-GiB-Partition der Seagate (`Index 4`) einsehen
- Vollformat-Ursache eingrenzen (SATA-Tausch, Lauf mit Logging)

## Anhang · Sicherheits-, Arbeits- und Übergabenotizen (Stand 24.12.2026, 11:30)

Ebenfalls 1:1 aus `PROJECT.md` übernommen (Ticket #21), damit nichts verloren geht.

## Sicherheit

- SSH auf SOUNDSTATION: **nur Publickey**, `PasswordAuthentication`,
  `KbdInteractiveAuthentication`, `ChallengeResponseAuthentication` = `no`.
- Repo ist **public** → keine Passwörter, Tokens, Schlüssel committen
  (`.gitignore` schützt `.env`, `*.key`, `*.pem`).
- Backup-Repository wird **verschlüsselt**; das Passwort liegt in KeePassXC und
  wird nie im Repo oder in Chat-Ausgaben festgehalten.
- Änderungen an SOUNDSTATION werden mit Rückbaubefehl in
  `/home/tohan/backups/soundstation-aenderungen.md` dokumentiert (nicht im Repo).

## Arbeitsweise (aus dem Ticket-Prompt)

- **Niemals raten** – bei Unklarheit Buttons mit 2–5 Optionen und
  „(empfohlen)"-Tag.
- Erst **read-only Bericht**, dann Act-Mode.
- **Keine** Änderungen, Installationen, Löschungen, Commits oder Pushes ohne
  ausdrückliche Freigabe per Button.
- Versionierung je Arbeitsschritt dem Umfang anpassen und bestätigen lassen.
- Dieses `PROJECT.md` nach relevanten Änderungen aktualisieren.

## Übergabe an den nächsten Chat (Stand 24.12., 11:30)

**Zustand:** Motor **0.4.0** steht (`agent/`, 58 Tests grün, nur
Standardbibliothek, 3.9 + 3.12) mit **`catalog`** und **`diff-file`** für die
GUI, Transport ist **SSH/SFTP** (D6 entschieden) mit **Delta-Push** (#10
Schritt 3). GUI **0.8.0** mit aktivem „Sichern", echten Repo-Daten (#11) und
echtem Datei-Vergleich auf Klick (#15).
**Wichtig seit 24.12.:** `E:` wurde **vollformatiert** (#7 abgeschlossen) –
`E:\Backup 01` vom 23.12. existiert **nicht mehr**, `E:` ist **leer** (1,82 TiB
frei, NTFS/BUDISC). Das **Staging-Repo `/home/tohan/easy-backup-repo`** auf dem
Client ist unberührt und weiter für Tests nutzbar.
`main` == `origin/main`; **#7 und #15 sind abgeschlossen und geschlossen**, der
nächste sachliche Schritt ist der **Neuaufbau von `E:\Backup 01`** (Motor 0.4.0),
danach #16 (Bild-Vergleich).

**Loslegen im neuen Chat:**
```bash
cd /home/tohan/project_easy_backup/agent
python3 -m unittest discover -s tests -t .     # muss 58 Tests grün sein
python3 main.py catalog --repo /home/tohan/easy-backup-repo
python3 main.py diff-file --repo /home/tohan/easy-backup-repo \
  --snapshot <id> --path Notizen-1.txt

cd ../app
flutter analyze            # muss 0 Issues sein
flutter test               # muss 191 Tests grün sein
flutter build linux --debug
./build/linux/x64/debug/bundle/app   # startet über WSLg auf dem Windows-Desktop
```
- **Echter Lauf (einfachster Weg):**
  ```bash
  python3 agent/main.py backup --repo /home/tohan/easy-backup-repo \
    --source /home/tohan/project_easy_backup/testdata/Testordner1 \
    --tag testordner1 --remote 'aihq01-server-host:/E:/Backup 01'
  python3 agent/main.py verify --repo /home/tohan/easy-backup-repo
  python3 agent/main.py restore --repo /home/tohan/easy-backup-repo \
    --snapshot <id> --target /tmp/zurueck
  ```
- Log beim Start: `> /tmp/easy_backup_app.log 2>&1`; WSLg zeigt
  `libEGL`/`MESA`/`ZINK`-Warnungen – **normal**, kein Fehler.
- Prozess beenden: `pkill -f 'bundle/app'` (Fenster zumachen geht auch).
- Daten der App: `~/.config/easy_backup/` → `selection.json` (Ziel, #1),
  `sources.json` (Quellen + Zuordnung, #3), `settings.json`
  (dunkel/hell, #9), **`engine.json`** (Rechner, Zielordner, Repo-Pfad,
  Motor-Pfad; #5). Auf Windows `%APPDATA%\easy_backup\`.
  Löschen dieser Dateien setzt die App auf die Mock-Daten zurück.
- **Test-Fallstrick:** In Widget-Tests **kein** `pumpAndSettle`, wenn echte
  Dateien/Assets geladen werden (Fake-Async wird nie fertig) → `pump()`.
  `SourceScreen` nimmt alle Quellen und optional `engineStore` +
  `backupRunner`; ohne sie bleibt „Sichern" wie in #3 deaktiviert.
- Einziges Fremdpaket: `file_selector ^1.1.0` (nur für den Ordner-Dialog,
  hinter `FolderPicker` gekapselt). **Kein** `pytest`, **kein** `paramiko`.

**Als Nächstes sinnvoll:** (a) **Repo `E:\Backup 01` neu anlegen** und den ersten
echten Snapshot schreiben (jetzt möglich, #7 erledigt); (b) **Restore vom Ziel
beweisen** – Motor auf SOUNDSTATION ablegen (Rückbaubefehl dokumentieren), dort
`verify` und `pull` + `restore` auf Windows laufen lassen (#12); (c)
**WLAN-Durchsatz** (5 GHz/Kabel) vor dem ersten großen Lauf (#10); (d)
Manifest-Dedupe (§ 10 Punkt 3, #13) – Delta-Push ist erledigt (#10 Schritt 3);
(e) **Sync-Code nach D11** (Drei-Wege-Vergleich + Konfliktkopie, eigenes Ticket);
(f) #16 Bild-Vergleich, #17 Vorschau vor dem Sichern.
