import 'package:flutter/material.dart';

import 'data/backup_runner.dart';
import 'data/catalog_source.dart';
import 'data/engine_diff_file_source.dart';
import 'data/engine_settings.dart';
import 'data/engine_target_source.dart';
import 'data/folder_picker.dart';
import 'data/selection_store.dart';
import 'data/settings_store.dart';
import 'data/source_source.dart';
import 'data/source_store.dart';
import 'data/target_source.dart';
import 'models/app_theme.dart';
import 'ui/change_screen.dart';
import 'ui/source_screen.dart';
import 'ui/target_screen.dart';

/// GUI-Version. Muss zum Feld `version:` in `pubspec.yaml` passen.
///
/// Getrennte Versionierung: Der Agent hat eine eigene Nummer (`agent/VERSION`,
/// derzeit 0.4.0) – nie dieselbe Nummer für beides.
const String appVersion = '0.10.0';

/// Erscheinungsbild beim ersten Start, solange nichts gespeichert ist.
const AppThemeMode defaultThemeMode = AppThemeMode.dark;

void main() {
  runApp(const EasyBackupApp());
}

/// Wurzel der App: hält das Erscheinungsbild (Standard **dunkel**,
/// umschaltbar) und merkt die Wahl in `settings.json`.
class EasyBackupApp extends StatefulWidget {
  const EasyBackupApp({super.key, this.settings, this.targetSource});

  /// Ablage der Einstellungen; ohne Angabe `settings.json` im Config-Ordner.
  final SettingsSink? settings;

  /// Woher die Ziele kommen; ohne Angabe der Motor (`targets`).
  final TargetSource? targetSource;

  @override
  State<EasyBackupApp> createState() => _EasyBackupAppState();
}

class _EasyBackupAppState extends State<EasyBackupApp> {
  late final SettingsSink _settings = widget.settings ?? SettingsStore();
  AppThemeMode _mode = defaultThemeMode;

  @override
  void initState() {
    super.initState();
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    try {
      final stored = await _settings.loadThemeMode();
      if (!mounted || stored == null) {
        return;
      }
      setState(() => _mode = stored);
    } catch (error) {
      // Keine Einstellung lesbar: der Standard (dunkel) bleibt.
      debugPrint('Erscheinungsbild konnte nicht gelesen werden: $error');
    }
  }

  Future<void> _toggleTheme() async {
    final next = _mode.opposite;
    setState(() => _mode = next);
    try {
      await _settings.saveThemeMode(next);
    } catch (error) {
      // Die Anzeige bleibt umgeschaltet, nur die Dauerhaftigkeit fehlt.
      debugPrint('Erscheinungsbild konnte nicht gespeichert werden: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Easy Backup',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.teal,
          brightness: Brightness.dark,
        ),
      ),
      // Bewusst kein `system`: gewünscht ist dunkel als Standard, nicht das
      // Schema des Betriebssystems.
      themeMode:
          _mode == AppThemeMode.dark ? ThemeMode.dark : ThemeMode.light,
      home: HomeShell(
        themeMode: _mode,
        onToggleTheme: _toggleTheme,
        targetSource: widget.targetSource,
      ),
    );
  }
}

/// Rahmen mit Navigationsschiene: „Quellen" (#3), „Ziele" (#1) und
/// „Änderungen" (#4).
///
/// Reihenfolge: **Quellen zuerst** – man wählt zuerst, was gesichert werden
/// soll, danach das Ziel. „Änderungen" steht unten.
///
/// Alle Screens bleiben geladen ([IndexedStack]), damit ein Wechsel die
/// Liste nicht neu einliest und die Auswahl erhalten bleibt.
class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.themeMode,
    required this.onToggleTheme,
    this.targetSource,
  });

  /// Aktuelles Erscheinungsbild (bestimmt Symbol und Tooltip des Umschalters).
  final AppThemeMode themeMode;

  /// Schaltet zwischen dunkel und hell um.
  final VoidCallback onToggleTheme;

  /// Ziele vom Motor; ohne Angabe `EngineTargetSource` (Scan am Ziel).
  final TargetSource? targetSource;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  /// Ein Motor-Aufruf je Bildschirm-Aufbau – beide Screens teilen sich die
  /// Anbindung, damit `catalog` nicht doppelt gestartet wird.
  late final CatalogSource _catalog = EngineCatalogSource();

  /// Quellen aus der eigenen Ablage, sonst die Mock-Liste (Ticket #11).
  late final SourceSource _sources = StoredSourceSource();

  /// Ziele: Scan am Ziel über den Motor (GUI 0.10.0) – nicht mehr die
  /// Beispiel-Datei im App-Paket.
  late final TargetSource _targets =
      widget.targetSource ?? EngineTargetSource();

  /// Zählt erfolgreiche Läufe. Ein neuer Wert gibt dem „Änderungen"-Screen
  /// einen neuen Key – er lädt damit die echten Daten nach (Ticket #11).
  int _dataToken = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(
        children: <Widget>[
          NavigationRail(
            key: const Key('home-rail'),
            selectedIndex: _index,
            labelType: NavigationRailLabelType.all,
            onDestinationSelected: (index) => setState(() {
              _index = index;
              // Beim Öffnen der Änderungen immer den letzten Stand holen.
              if (index == 2) {
                _dataToken++;
              }
            }),
            destinations: const <NavigationRailDestination>[
              NavigationRailDestination(
                icon: Icon(Icons.folder_open),
                label: Text('Quellen'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.storage),
                label: Text('Ziele'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.difference_outlined),
                label: Text('Änderungen'),
              ),
            ],
            trailing: Expanded(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: IconButton(
                    key: const Key('theme-toggle'),
                    onPressed: widget.onToggleTheme,
                    tooltip:
                        widget.themeMode == AppThemeMode.dark
                            ? 'Hell umschalten'
                            : 'Dunkel umschalten',
                    icon: Icon(
                      widget.themeMode == AppThemeMode.dark
                          ? Icons.light_mode
                          : Icons.dark_mode,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: IndexedStack(
              index: _index,
              children: <Widget>[
                SourceScreen(
                  sourceSource: _sources,
                  jobSource: CatalogJobSource(
                    catalogSource: _catalog,
                    sources: _sources,
                  ),
                  targetSource: TargetRepository(),
                  sourceSink: SourceStore(),
                  folderPicker: const FileSelectorFolderPicker(),
                  engineStore: EngineSettingsStore(),
                  backupRunner: EngineBackupRunner(),
                  onDataChanged: () => setState(() => _dataToken++),
                ),
                TargetScreen(
                  source: _targets,
                  selectionSink: SelectionStore(),
                  engineStore: EngineSettingsStore(),
                ),
                ChangeScreen(
                  key: ValueKey<int>(_dataToken),
                  diffSource: CatalogDiffSource(
                    catalogSource: _catalog,
                    sources: _sources,
                  ),
                  diffFileSource: EngineDiffFileSource(),
                  sourceSource: _sources,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

