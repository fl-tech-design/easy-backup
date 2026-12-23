# Easy Backup – GUI (Flutter)

Desktop-GUI für Easy Backup auf **Windows** und **Linux** (ein Code, gleiche
Bedienung). Aktueller Stand: **Ticket #1** – Gerüst und Start-Screen
„Backup-Ziel wählen" mit **Mock-Daten**. Kein Netz, kein Motor, keine echte
Platten-Erkennung.

* GUI-Version: **0.1.0** (`pubspec.yaml` → `version:`, `lib/main.dart` → `appVersion`)
* Datenvertrag: `docs/api.md` (Repo-Root)

## Starten

```bash
cd app
flutter run -d linux      # Linux / WSL mit WSLg
flutter run -d windows    # Windows
```

Voraussetzungen: Flutter 3.47.9 (Dart 3.13.7); Linux-Desktop-Toolchain
(`clang`, `cmake`, `ninja`, `pkg-config`, `libgtk-3-dev`).

## Prüfen

```bash
cd app
flutter analyze     # muss „No issues found!" melden
flutter test        # 36 Tests, muss grün sein
```

## Keine Fremdpakete

Absichtlich nur `flutter` (Laufzeit) und `flutter_test` + `flutter_lints`
(Entwicklung). Kein `shared_preferences`, kein `intl`, keine Datenbank:

* **Bytes/Datum** werden in `lib/util/format.dart` selbst formatiert.
* **Auswahl** liegt in einer JSON-Datei, die `lib/data/selection_store.dart`
  schreibt – atomar (temp-Datei + `rename`).

Ablageort der Auswahl:

| System | Datei |
|---|---|
| Linux | `$XDG_CONFIG_HOME/easy_backup/selection.json` bzw. `~/.config/easy_backup/selection.json` |
| Windows | `%APPDATA%\easy_backup\selection.json` |

Datei löschen = keine Auswahl. Inhalt: `{"target_id": "budisc", "saved_at": "…"}`.

## Mock-Daten tauschen

`assets/mock/targets.json` – eine JSON-Liste von `Target`-Objekten, Aufbau
**identisch** zur späteren Live-Antwort von `GET /targets` (`docs/api.md`):

| Feld | Typ | Hinweis |
|---|---|---|
| `id` | String | Pflicht, stabil (`budisc`) |
| `label` | String | fehlt → Anzeige der `id` |
| `host`, `mount`, `filesystem` | String | `mount` z. B. `"E:\\"` |
| `size_bytes`, `free_bytes` | int | **Bytes**; fehlt → „unbekannt", nie 0 |
| `encrypted` | bool \| null | `null` = unbekannt (kein Repo) |
| `repo_present` | bool | liegt dort ein Repository? |
| `status` | enum | `ok` `full` `readonly` `missing` `uninitialized` `error` |
| `checked_at` | String | ISO-8601 UTC |
| `error` | Objekt \| null | nur bei `status: error` (`code`, `message`) |

Unbekannte Felder werden ignoriert; unbekannter `status` oder falscher Typ
führt zum sichtbaren Fehlerzustand (kein Raten).

Momentan zwei Ziele: `budisc` (NTFS, `uninitialized`) und `tera-t2`
(FAT32, `readonly`). Die `free_bytes` von `tera-t2` sind ein **Mock-Wert**.

## Struktur

```
lib/
  main.dart                 App-Einstieg, GUI-Version
  models/target.dart        Target + TargetStatus (Parsing, Validierung)
  data/target_source.dart   TargetSource (Schnittstelle) + Mock-Repository
  data/selection_store.dart SelectionSink (Schnittstelle) + JSON-Datei
  ui/target_screen.dart     Start-Screen (lädt / Fehler / leer / geladen)
  util/format.dart          Bytes und Zeitstempel
test/                       Modell, Quelle, Speicher, Format, Widget-Tests
assets/mock/targets.json    Mock-Ziele
```

## Version bumpen

1. `pubspec.yaml`: `version: 0.1.0` erhöhen
2. `lib/main.dart`: `appVersion` auf **denselben** Wert setzen
3. `flutter pub get`, `flutter analyze`, `flutter test`
4. Bump vor dem Build bestätigen lassen (Projektregel)

Agent-Version ist getrennt (`agent/VERSION`, noch nicht angelegt) – **nie**
dieselbe Nummer für GUI und Agent.

## Nicht hier

Echte Platten-Erkennung, Motor (D5), Transport (D6), Quellen-Auswahl (#3),
Änderungs-Anzeige (#4) – siehe `PROJECT.md` im Repo-Root.


## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
