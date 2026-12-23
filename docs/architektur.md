# Architektur (Entwurf)

> Status: Entwurf. Die mit **(offen)** markierten Punkte stehen in
> `entscheidungen.md` und sind noch nicht festgelegt.

## Rollen

- **Ziel (Repo-Host):** SOUNDSTATION, Volume `E:` (NTFS, 1,82 TiB frei).
  Hier liegt das Backup-Repository.
- **Quellen:** lokale Rechner/Ordner – heute `K:`, `L:` und das WSL-Home
  (`renderstation`), später ggf. weitere Geräte im LAN.
- **Arbeitsplätze (Sync, D11):** jedes Gerät bearbeitet seine Dateien selbst;
  das **Original** liegt auf dem Ziel. Abgleich nach dem Abschnitt
  „Mehrere Geräte auf demselben Stand".
- **Bedienung:** GUI auf Windows **und** Linux, gleiche Oberfläche, plus CLI
  für Automatisierung durch den Agenten.

## Baukasten

| Schicht | Aufgabe | Stand |
|---|---|---|
| Transport | Bytes von Quelle zu Ziel | SSH/SFTP (vorhanden, key-only) · SMB (bräuchte Freigabe + Firewall) **(entschieden – D6: SSH/SFTP)** |
| Motor | Snapshots, Dedupe, Historie, Restore | **eigenes Chunk-Format** – Python 3.12 im `.venv`, nur Standardbibliothek (**entschieden – D5**; Spezifikation: `docs/format.md`) |
| Katalog | „was wurde wann gesichert, was hat sich geändert" | Snapshot + Manifest + Index des Motors, dazu eigene JSON-Registry |
| Agent/API | Befehle vom Client annehmen, Jobs ausführen, Status liefern | CLI zuerst (Python, Standardbibliothek); FastAPI-Agent erst, wenn er wirklich gebraucht wird **(offen)** |
| GUI | Änderungen anzeigen, Push/Pull je Punkt | **Flutter Desktop** (Windows + Linux), kein Web (**entschieden – D4**) |
| Sync mehrere Geräte | Geräte ↔ Original auf demselben Stand halten | **D11 entschieden:** Drei-Wege-Vergleich über Manifeste, Konfliktkopie statt Überschreiben; Code in eigenem Ticket |

## Datenfluss (Variante „Hybrid", Vorschlag)

```
Quelle (K:, L:, WSL-Home)
      │  (1) Scan: Hashes/Manifest
      ▼
Client (GUI/CLI) ──(2) Auftrag "sichern"──► Motor auf SOUNDSTATION
                                                   │ (3) Blöcke bilden, hashen,
                                                   │     dedupen, komprimieren
                                                   ▼
                              E:\backup-repo (Packs + Index + Snapshots)
                                                   │ (4) Status/Diff
      ◄──(5) „neu/geändert/gleich" + Verlauf ──────┘
```

Der Scan kann lokal beim Client laufen (kein Vollzugriff auf fremde Dateien),
der Motor liest entweder direkt am Target (Windows-Quellen) oder über SFTP
(Linux-Quellen).

## Mehrere Geräte auf demselben Stand (D11, entschieden 23.12.2026 · Issue #8)

**Rollen**

| Rolle | Wer | Aufgabe |
|---|---|---|
| **Original (Hub)** | SOUNDSTATION, `E:\Backup 01` | einziges Repo; Wahrheit über alle Stände |
| **Arbeitsplatz** | renderstation (WSL), später weitere Geräte | Dateien bearbeiten, sichern, nachziehen |
| **Offline-Kopie** | externe Platte an SOUNDSTATION, **wöchentlich** | Dateikopie des Repos für den Fall „LAN/Gerät weg" |

Jedes Gerät bearbeitet seine Dateien **selbst** – der Abgleich läuft **in beide
Richtungen**. Es gibt keinen Hintergrund-Dienst (D3): der Abgleich wird
ausgelöst und läuft per SSH/SFTP (D6) gegen das Repo auf `E:`.

**Ablauf eines Abgleichs (ein Lauf je Gerät)**

1. **Stand lesen:** Snapshot-Liste und Manifest des letzten `complete`-Snapshots
   per `pull` – klein, verändert das Repo nicht.
2. **Lokal prüfen:** Scan mit Größe + mtime, Hashes nur für Kandidaten
   (`diff`-Verfahren, schreibt nichts).
3. **Drei-Wege-Vergleich** je Pfad: `base` (Manifest des letzten gemeinsamen
   Stands, über `parent` erreichbar) · `lokal` (Scan) · `original` (Hub-Stand).

| `base` → `lokal` | `base` → `original` | Ergebnis |
|---|---|---|
| unverändert | unverändert | nichts tun |
| **geändert** | unverändert | lokal gewinnt → sichern (Snapshot mit `tag` des Geräts) |
| unverändert | **geändert** | vom Original holen (`restore` je Datei) |
| geändert | geändert, **gleicher Hash** | nichts tun (beide haben dasselbe Ergebnis) |
| geändert | geändert, **verschiedener Hash** | **Konflikt** → Regel unten |
| gelöscht | geändert (oder umgekehrt) | **Konflikt** – die Löschung wird **nicht** vollzogen |

4. **Schreiben:** Der Snapshot des Geräts geht per `push` ins Original. Geschrieben
   wird nur **nacheinander**: die Sperrdatei (Format § 16) erlaubt genau einen
   schreibenden Lauf. Ist das Repo belegt, bricht der Lauf ab (Exit 3) und wird
   später wiederholt. Jedes Gerät sichert unter eigenem `tag` – fremde Snapshots
   werden nie überschrieben.

**Konfliktregel „nichts überschreiben" (entschieden)**

- Der **Original-Stand** bleibt im Pfad stehen.
- Die **Geräte-Fassung** wird daneben abgelegt:
  `name (Konflikt <gerät> <JJJJ-MM-TT HHMM>).<endung>` – im **selben Ordner**,
  damit sie beim nächsten Lauf mitgesichert wird (kein Extrasystem).
- Beide Fassungen liegen im Repo → beide wiederherstellbar, in der GUI als
  „neu"/„geändert" sichtbar.
- Nichts verschwindet automatisch: die Kopie bleibt, bis der Nutzer sie
  zusammenführt oder löscht.

**Offline-Kopie (wöchentlich)**

- Externe Platte an SOUNDSTATION, **Dateikopie** des Repos (`repo.json`,
  `packs/`, `index/`, `snapshots/`, `manifests/`, `logs/`) – der Motor ist dazu
  **nicht** nötig. Gegenprobe: `verify` gegen die Kopie.
- Nicht während eines laufenden Backups kopieren (Sperrdatei beachten).
- Wie viele Kopien/Generationen aufgehoben werden, regelt **D9** (offen).

**Grenzen**

- **Kein Text-Merge:** ein Konflikt ergibt **zwei vollständige Dateien**, keine
  zeilenweise Zusammenführung.
- **Ein Schreiber gleichzeitig:** zwei Geräte laufen hintereinander; keine
  Warteschlange, kein Server.
- **Durchsatz:** 1,9 MB/s hoch / 2,9 MB/s runter (gemessen 23.12., 2,4 GHz) →
  120 GB ≈ 11–17 h je Richtung. Die Messung über 5 GHz und Kabel steht noch aus.
- **Delta-Push (umgesetzt, Motor 0.2.0, Ticket #10):** `push` liest die Größen am
  Ziel (`sftp ls -l` je Ordner) und überträgt nur Dateien, die dort fehlen oder
  eine andere Größe haben; `push --full` erzwingt die vollständige Übertragung.
  Ist die Ziel-Liste nicht lesbar, wird alles gesendet (nie unvollständig).
  Jeder Lauf schreibt `files_sent`/`bytes_sent`/`files_skipped` nach
  `logs/jobs.jsonl`. Der **erste** Lauf einer großen Quelle bleibt langsam –
  dort hilft nur Kabel/5 GHz.
- **Holen nur auf Datei-/Repo-Ebene:** Block-Dedupe ist im Format angelegt
  (Snapshots teilen Blöcke), selektives **Block**-Holen ist nicht umgesetzt
  (#10).
- **FAT32-Quellen (`K:`, `L:`):** max. 4 GB je Datei, keine ACLs, mtime nur
  2-Sekunden-Auflösung in lokaler Zeit → **Hashes entscheiden**, mtime ist nur
  Vorfilter. Groß-/Kleinschreibung kann zwischen Windows und Linux scheinbar
  „gelöscht + neu" erzeugen (Format § 10 Regel 1).
- **Mobilgeräte:** Frage 4 des Tickets ist **offen**. Flutter (D4) erlaubt
  später Android, heute gibt es keinen Android-Build – bis zur Entscheidung
  gilt: mobil höchstens **holen**, nie schreiben.
- **Verschlüsselung:** v1 `enc: none` → wer Repo oder Offline-Kopie lesen kann,
  liest alles.

## Sicherheitsmodell

- **Keine neuen offenen Dienste ohne Not:** SSH ist bereits gehärtet
  (key-only). SMB-Freigaben im Profil *Public* sind eingehend blockiert; eine
  Freigabe wäre eine bewusste Firewall-Änderung.
- Repository **verschlüsselt** (Motor-Passwort), Passwort nicht im Repo
  (`.gitignore` schützt `*.key`, `.env`).
- Kein Dienst schreibt ungefragt: Jobs nur auf Anforderung.
- Rückgängig-Prinzip: Jede Änderung an SOUNDSTATION wird in
  `/home/tohan/backups/soundstation-aenderungen.md` mit Rückbaubefehl notiert.

## Nicht-Ziele

- Kein Cloud-Sync, kein Internet-Transport.
- Kein „stilles" Dauer-Backup, keine Hintergrund-Snapshots ohne Auslösung.
- Kein automatischer Peer-to-Peer-Sync zwischen Geräten (D11: Abgleich nur auf
  Auslösung gegen das Original).
- Keine VM (`Xebian1_02` entfällt).
- Keine Änderung an FAT32-Quellen (nur lesen).

## Offene Architekturfragen

1. ~~Motor: `restic` vs. `kopia` vs. eigener Hash-Baum~~ → **entschieden (D5):
   eigenes Chunk-Format**, Spezifikation in `docs/format.md`. Offen bleibt nur
   der **Ort**: Motor auf SOUNDSTATION oder im WSL-Client (D6).
2. ~~GUI: Flutter-Desktop vs. Web-GUI~~ → **entschieden (D4): Flutter-Desktop**,
   kein Web.
3. Agent nötig? Für reine Windows-Quellen genügt CLI + GUI; für Linux-Quellen
   braucht es einen Weg auf das Ziel (SFTP direkt oder Agent).
4. Umfang: nur `K:`/`L:` konsolidieren oder zusätzlich WSL-Home (und was davon:
   `~/Documents`, Projekte, `~/.ssh` **nein**)?
5. Aufbewahrung: Anzahl Snapshots / Retention-Policy (z. B. letzte 10, monatlich 6).
6. ~~Mehrere Geräte auf demselben Stand~~ → **entschieden (D11): bidirektional
   mit Original-Knoten**, Konfliktkopie statt Überschreiben. Offen bleibt
   **Frage 4 des Tickets #8**: Mobilgeräte nur holen oder auch schreiben?
