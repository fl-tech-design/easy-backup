import 'package:flutter/material.dart';

import 'data/selection_store.dart';
import 'data/target_source.dart';
import 'ui/target_screen.dart';

/// GUI-Version. Muss zum Feld `version:` in `pubspec.yaml` passen.
///
/// Getrennte Versionierung: Der Agent hat eine eigene Nummer
/// (`agent/VERSION`, noch nicht angelegt) – nie dieselbe Nummer für beides.
const String appVersion = '0.1.0';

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
      home: TargetScreen(
        source: TargetRepository(),
        selectionSink: SelectionStore(),
      ),
    );
  }
}
