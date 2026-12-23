import 'package:flutter/material.dart';

import 'data/folder_picker.dart';
import 'data/job_source.dart';
import 'data/selection_store.dart';
import 'data/source_source.dart';
import 'data/source_store.dart';
import 'data/target_source.dart';
import 'ui/source_screen.dart';
import 'ui/target_screen.dart';

/// GUI-Version. Muss zum Feld `version:` in `pubspec.yaml` passen.
///
/// Getrennte Versionierung: Der Agent hat eine eigene Nummer
/// (`agent/VERSION`, noch nicht angelegt) – nie dieselbe Nummer für beides.
const String appVersion = '0.2.0';

void main() {
  runApp(const EasyBackupApp());
}

class EasyBackupApp extends StatelessWidget {
  const EasyBackupApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Easy Backup',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
      ),
      home: const HomeShell(),
    );
  }
}

/// Rahmen mit Navigationsschiene: „Ziele" (Ticket #1) und „Quellen" (#3).
///
/// Beide Screens bleiben geladen ([IndexedStack]), damit ein Wechsel die
/// Liste nicht neu einliest und die Auswahl erhalten bleibt.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(
        children: <Widget>[
          NavigationRail(
            key: const Key('home-rail'),
            selectedIndex: _index,
            labelType: NavigationRailLabelType.all,
            onDestinationSelected: (index) => setState(() => _index = index),
            destinations: const <NavigationRailDestination>[
              NavigationRailDestination(
                icon: Icon(Icons.storage),
                label: Text('Ziele'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.folder_open),
                label: Text('Quellen'),
              ),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: IndexedStack(
              index: _index,
              children: <Widget>[
                TargetScreen(
                  source: TargetRepository(),
                  selectionSink: SelectionStore(),
                ),
                SourceScreen(
                  sourceSource: SourceRepository(),
                  jobSource: JobRepository(),
                  targetSource: TargetRepository(),
                  sourceSink: SourceStore(),
                  folderPicker: const FileSelectorFolderPicker(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

