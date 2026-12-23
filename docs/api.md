# API-Vertrag (Entwurf für Ticket #1)

> Status: **Entwurf**, gültig für die Flutter-App mit Mock-Daten.
> Er legt fest, **welche Daten** die App liest und schreibt – nicht, **womit**
> sie erzeugt werden.
>
> **„Motor-neutral" heißt:** Der Vertrag nennt kein bestimmtes Programm. Ob
> später `restic` oder etwas anderes die Sicherung macht (Frage **D5** in
> `docs/entscheidungen.md`) und wie die Daten zum Ziel kommen (Frage **D6**),
> ist hier bewusst offen – die App lässt sich mit Mock-Daten trotzdem bauen.

## Zwei Betriebsarten (gleiche Felder, gleiche Bedeutung)

| Modus | Quelle der Daten | Wann |
|---|---|---|
| **Mock** | JSON-Dateien im App-Paket (`app/assets/mock/*.json`) | jetzt, ohne Agent, ohne `restic`, ohne `E:` |
| **Live** | HTTP-JSON der Gegenseite | nach D5/D6, nach `restic init` auf `E:` |

Die App spricht **nur** diese Felder an. Wechsel Mock → Live ist ein
Austausch der Datenquelle, kein Umbau der Screens. Mock-Dateien und
Live-Antworten sind **byte-gleich aufgebaut**.

## Annahmen (noch nicht entschieden – hier nur als Vertragsgrundlage)

- **A1:** Es gibt eine Gegenseite, die HTTP-JSON liefert („Agent"). In
  `docs/architektur.md` ist „Agent/API: Python FastAPI auf SOUNDSTATION" mit
  **(offen)** markiert. Der Vertrag ist so gehalten, dass auch eine direkte
  Motor-Anbindung (App ruft `restic` selbst) ihn erfüllen kann – dann
  implementiert die App den Client-Teil.
- **A2:** Transport ist HTTP über den vorhandenen SSH-Zugang (Tunnel) oder im
  LAN. D6 entscheidet das; der Vertrag ist transportunabhängig (nur JSON über
  HTTP, kein SMB-/SFTP-Detail).
- **A3:** Keine Secrets in Responses. Repo ist **public**.

## Versionierung des Vertrags

- Pfad-Präfix: **`/api/v1`** – `v1` ändert sich nur bei brechenden Änderungen.
- `GET /api/v1/health` liefert `api_version` (z. B. `"1.0"`) und
  `agent_version`. Die App zeigt bei Abweichung einen Hinweis, statt zu raten.

## Konventionen

| Regel | Festlegung |
|---|---|
| Basis-URL | `http://<host>:8787/api/v1` (Port ist Vorschlag, nicht entschieden) |
| Format | JSON, `Content-Type: application/json; charset=utf-8` |
| Zeit | ISO-8601 in **UTC**, z. B. `2026-12-24T00:12:33Z` |
| Größen | ganze Zahlen in **Bytes** (kein „GB"-Text in der API) |
| Dauer | ganze Zahlen in **Millisekunden** |
| IDs | kleingeschrieben, `[a-z0-9_-]`, stabil (nicht der Anzeigename) |
| Unbekannte Felder | Client **ignoriert** sie (vorwärtskompatibel) |
| Fehlende Felder | Client zeigt „unbekannt" – **niemals** 0 oder leer raten |

## Datenobjekte

### Target (Ziel-Datenträger)

```json
{
  "id": "budisc",
  "label": "BUDISC (E:)",
  "host": "SOUNDSTATION",
  "mount": "E:\\",
  "filesystem": "NTFS",
  "size_bytes": 2000397791232,
  "free_bytes": 2000227909632,
  "encrypted": true,
  "repo_present": false,
  "status": "uninitialized",
  "checked_at": "2026-12-23T16:09:00Z"
}
```

| Feld | Typ | Bedeutung |
|---|---|---|
| `id` | string | stabile Kennung, z. B. `budisc` |
| `label` | string | Anzeigename |
| `host` | string | Rechner, auf dem die Platte hängt |
| `mount` | string | Pfad/Bookstab des Volumes |
| `filesystem` | string | `NTFS`, `FAT32`, `ext4` … wie gemeldet |
| `size_bytes` / `free_bytes` | int | Volumen-Größe / frei |
| `encrypted` | bool \| null | `true` = Repo meldet Verschlüsselung; `null` = **unbekannt** (kein Repo) |
| `repo_present` | bool | liegt dort ein Backup-Repository? |
| `status` | enum | `ok` · `full` · `readonly` · `missing` · `uninitialized` · `error` |
| `checked_at` | string | wann zuletzt geprüft |

`status`-Bedeutung:

| Wert | Anzeige in der App |
|---|---|
| `ok` | „bereit" (grün) |
| `full` | „Platte voll" (rot) – Sicherung nicht möglich |
| `readonly` | „nur lesbar" (gelb) – z. B. FAT32-Quelle |
| `missing` | „nicht angeschlossen" (grau) |
| `uninitialized` | „kein Repository" (gelb) – erst `init` nötig |
| `error` | „Fehler beim Prüfen" (rot) + `error`-Objekt |

### Source (Quelle)

```json
{
  "id": "k-backup",
  "label": "K:\\BACKUP",
  "kind": "local",
  "origin": {
    "host": "SOUNDSTATION",
    "path": "K:\\BACKUP"
  },
  "target_id": "budisc",
  "enabled": true,
  "last_snapshot_id": "a1b2c3d4",
  "last_run_at": "2026-12-24T02:41:10Z"
}
```

| Feld | Typ | Bedeutung |
|---|---|---|
| `id` | string | stabile Kennung (nicht der Pfad!) |
| `label` | string | Anzeigename |
| `kind` | enum | `local` (liegt auf dem Ziel-Rechner) · `remote` (anderer Rechner, Transport nötig) |
| `origin.host` / `origin.path` | string | wo die Daten liegen |
| `target_id` | string \| null | **genau ein** Ziel-Datenträger; `null` = noch nicht zugeordnet |
| `enabled` | bool | aus = wird nicht gesichert (bleibt aber in der Liste) |
| `last_snapshot_id` | string \| null | letzter erfolgreicher Snapshot |
| `last_run_at` | string \| null | Zeitpunkt des letzten Laufs |

Das ist die Datei `sources.json` aus `docs/plan.md` – die API liefert genau
diesen Inhalt, damit App und Agent dieselbe Registry sehen.

### Snapshot

```json
{
  "id": "a1b2c3d4",
  "source_id": "k-backup",
  "target_id": "budisc",
  "created_at": "2026-12-24T02:41:10Z",
  "files_total": 128443,
  "bytes_total": 94218334208,
  "dry_run": false,
  "tags": ["quelle-k-backup"]
}
```

### Job (ein Lauf: Trockenlauf oder echte Sicherung)

```json
{
  "id": "job-20261224-0240-01",
  "source_id": "k-backup",
  "target_id": "budisc",
  "mode": "backup",
  "state": "running",
  "phase": "scan",
  "started_at": "2026-12-24T02:40:02Z",
  "finished_at": null,
  "progress": {
    "files_done": 51200,
    "files_total": 128443,
    "bytes_done": 31457280000,
    "bytes_total": 94218334208
  },
  "result": null,
  "error": null
}
```

| Feld | Typ | Bedeutung |
|---|---|---|
| `mode` | enum | **`dry_run`** oder **`backup`** – die Trennung Trockenlauf/echt läuft ausschließlich hierüber |
| `state` | enum | `queued` · `running` · `done` · `failed` · `cancelled` |
| `phase` | enum \| null | `scan` · `compare` · `transfer` · `verify` · `cleanup` |
| `progress` | object \| null | Fortschritt; `null` wenn (noch) unbekannt |
| `result` | object \| null | nur bei `done` (siehe unten) |
| `error` | object \| null | nur bei `failed` (siehe Fehlerformat) |

`result` bei `state = done`:

```json
{
  "snapshot_id": "a1b2c3d4",
  "new_files": 1203,
  "changed_files": 87,
  "deleted_files": 12,
  "bytes_transferred": 2411724800,
  "duration_ms": 691000,
  "wrote_anything": true
}
```

- Bei `mode = dry_run` ist **`wrote_anything` immer `false`** und
  `snapshot_id` bleibt `null`. Ein Snapshot entsteht nur bei `mode = backup`.
- `bytes_transferred` = **wirklich übertragen**, nicht „Quellgröße".

### Diff (Änderungen zwischen zwei Ständen)

```json
{
  "source_id": "k-backup",
  "from_snapshot_id": "9f8e7d6c",
  "to_snapshot_id": "a1b2c3d4",
  "counts": { "new": 1203, "changed": 87, "deleted": 12 },
  "entries": [
    { "change": "new",     "path": "2026/neu.pdf",   "size_bytes": 40122 },
    { "change": "changed", "path": "archiv/a.txt",   "size_bytes": 918 },
    { "change": "deleted", "path": "alt/weg.doc",    "size_bytes": null }
  ],
  "truncated": false
}
```

`truncated: true` heißt: `entries` ist gekürzt (`counts` bleibt vollständig).
Pfade sind **relativ zur Quelle**, immer mit `/` als Trenner.

## Endpunkte

Legende: **MVP** = wird für Ticket #1 gebraucht (Mock reicht) · **später** =
vorgesehen, nicht Teil dieses Tickets.

| Methode | Pfad | Zweck | Stand |
|---|---|---|---|
| GET | `/health` | Lebenszeichen + Versionen | **MVP** |
| GET | `/targets` | alle Ziel-Datenträger | **MVP** |
| PUT | `/targets/{id}` | Ziel neu prüfen (Größe/frei/Repo) | **MVP** (Mock: statisch) |
| GET | `/sources` | alle Quellen inkl. `target_id` | **MVP** |
| PUT | `/sources/{id}` | Ziel zuordnen / aktivieren | **MVP** |
| POST | `/sources` | neue Quelle anlegen | später |
| GET | `/sources/{id}/status` | Zustandsanzeige der Quelle | **MVP** |
| POST | `/jobs` | Lauf starten (`dry_run`/`backup`) | **MVP** |
| GET | `/jobs/{id}` | Fortschritt/Ergebnis | **MVP** |
| GET | `/jobs` | Historie (Filter `source_id`, `mode`) | **MVP** |
| GET | `/snapshots` | Snapshots (Filter `source_id`) | **MVP** |
| GET | `/snapshots/{id}/diff` | Änderungen (`?against=<id>`) | später |
| POST | `/restore` | Punkte zurückholen | später (M5) |

### GET `/health`

```json
{
  "ok": true,
  "api_version": "1.0",
  "agent_version": "0.0.0",
  "host": "SOUNDSTATION",
  "time": "2026-12-23T17:30:00Z"
}
```

Im **Mock-Modus** antwortet die App selbst mit `"agent_version": "mock"` –
so ist im Log/Screenshot sofort erkennbar, dass keine echten Daten fließen.

### GET `/sources/{id}/status`

Genau die Werte, die das Ticket unter „Zustandsanzeige" verlangt:

```json
{
  "source_id": "k-backup",
  "target_id": "budisc",
  "last_snapshot": {
    "id": "a1b2c3d4",
    "created_at": "2026-12-24T02:41:10Z",
    "bytes_total": 94218334208,
    "files_total": 128443
  },
  "changes_since_last": { "new": 1203, "changed": 87, "deleted": 12 },
  "last_run": {
    "job_id": "job-20261224-0240-01",
    "mode": "backup",
    "duration_ms": 691000,
    "bytes_transferred": 2411724800,
    "finished_at": "2026-12-24T02:41:31Z"
  }
}
```

`last_snapshot`, `changes_since_last` oder `last_run` dürfen `null` sein
(noch nie gelaufen). Die App zeigt dann „noch keine Sicherung".

### POST `/jobs`

Anfrage:

```json
{ "source_id": "k-backup", "mode": "dry_run", "target_id": null }
```

- `mode` ist **Pflicht** (`dry_run` oder `backup`). Fehlt es → `422`.
- `target_id: null` = die in `sources.json` gespeicherte Zuordnung verwenden.
- Antwort: **`202 Accepted`** mit dem Job-Objekt (`state: "queued"`).
- Ein Lauf pro Quelle gleichzeitig. Zweiter Aufruf → `409 JOB_BUSY`.
- `mode = dry_run` erzeugt **kein** Snapshot und schreibt **nichts** auf das
  Ziel. Nur Scan + Vergleich + Anzeige.

## Fehlerformat

Jede Fehlerantwort hat diese Form (kein Freitext, kein HTML):

```json
{
  "error": {
    "code": "TARGET_FULL",
    "message": "Ziel BUDISC hat weniger freien Platz als die Quelle groß ist.",
    "details": { "target_id": "budisc", "free_bytes": 1024, "needed_bytes": 94218334208 }
  }
}
```

| HTTP | `code` | Bedeutung / Verhalten der App |
|---|---|---|
| 400 | `BAD_REQUEST` | Aufruf fehlerhaft gebaut (Programmfehler) |
| 401 | `UNAUTHORIZED` | Token fehlt/falsch (Auth noch offen, siehe unten) |
| 404 | `SOURCE_NOT_FOUND` | Quelle gibt es nicht → Liste neu laden |
| 404 | `TARGET_NOT_FOUND` | Ziel gibt es nicht → Liste neu laden |
| 404 | `JOB_NOT_FOUND` | Job-ID unbekannt |
| 409 | `JOB_BUSY` | für diese Quelle läuft schon ein Job |
| 409 | `REPO_NOT_INITIALIZED` | Ziel hat kein Repository |
| 409 | `TARGET_READONLY` | Ziel nicht beschreibbar |
| 422 | `VALIDATION_FAILED` | Feld fehlt/ungültig (z. B. `mode`), `details` nennt das Feld |
| 429 | `TARGET_FULL` | zu wenig Platz – **vor** dem Lauf geprüft, nicht mittendrin |
| 500 | `MOTOR_ERROR` | Motor meldet Fehler, `details.stderr_tail` (gekürzt) |
| 503 | `AGENT_UNREACHABLE` | Gegenseite antwortet nicht (client-seitig erzeugt) |

Regeln:
- **Keine Secrets** in `message`/`details` (kein Passwort, kein Token, keine
  vollständigen Kommandozeilen mit `RESTIC_PASSWORD`).
- Pfade in `details` sind relativ, wo möglich.
- Ein Fehler **ändert keinen Zustand**: `sources.json` bleibt unverändert.

## Mock-Daten (für Ticket #1)

Die App bringt vier Dateien mit, Aufbau **identisch** zu den Live-Antworten:

| Datei | entspricht |
|---|---|
| `app/assets/mock/health.json` | `GET /health` |
| `app/assets/mock/targets.json` | `GET /targets` (Liste) |
| `app/assets/mock/sources.json` | `GET /sources` (Liste) |
| `app/assets/mock/jobs.json` | `GET /jobs` + `GET /sources/{id}/status` |

Mindestinhalt, damit der Screen etwas zu zeigen hat:
- **2 Ziele**: `budisc` (`NTFS`, `uninitialized`, `encrypted: null`) und
  `tera-t2` (`FAT32`, `readonly`).
- **3 Quellen**: `k-backup` → `budisc`, `k-ai-hq` → `budisc`,
  `wsl-home` → **`null`** (noch nicht zugeordnet, damit die Zuordnung
  bedienbar ist).
- **1 abgeschlossener Trockenlauf** (`mode: dry_run`, `wrote_anything: false`)
  und **1 fehlgeschlagener** Job mit `TARGET_FULL`, damit die Fehleranzeige
  einmal sichtbar ist.

## Was Ticket #1 damit abdeckt

| Ticket-Anforderung | Vertrags-Teil |
|---|---|
| 1. Geräte-/Ziel-Auswahl, gespeichert in `sources.json` | `GET/PUT /sources`, Feld `target_id` |
| 2. Trockenlauf, der nichts schreibt | `POST /jobs` mit `mode: dry_run`, `wrote_anything: false` |
| 3. Mehrere Ziele: Dateisystem, frei, verschlüsselt | `Target` (`filesystem`, `free_bytes`, `encrypted`) |
| 4. Windows + Linux gleich | keine Plattform-Felder in der API |
| 5. Letzter Snapshot, Änderungen, Dauer, Bytes | `GET /sources/{id}/status` |
| Offene Frage „Trockenlauf trennen" | eigenes `mode`-Feld + eigenes `result`, kein Snapshot |

## Offene Punkte dieses Vertrags (nicht geraten, hier festgehalten)

1. **Port** (`8787`) – Vorschlag, nicht entschieden.
2. **Auth**: Wie schützt sich die Gegenseite? Vorschlag: Token-Datei außerhalb
   des Repos, Header `Authorization: Bearer …`. **Entscheidung nötig.**
3. **A1**: Agent auf SOUNDSTATION vs. App spricht direkt mit dem Motor – hängt
   an D5/D6.
4. **Mobile (Android)**: Der Vertrag ist HTTP-JSON und damit auch von Android
   nutzbar; „wie erreicht das Gerät das Ziel" ist eine eigene Entscheidung.
5. **`POST /restore`** (M5) ist bewusst noch nicht spezifiziert – erst wenn
   Sichern und Diff stabil laufen.

