import 'package:flutter/material.dart';

import '../data/backup_runner.dart';
import '../data/engine_settings.dart';
import '../data/folder_picker.dart';
import '../data/job_source.dart';
import '../data/source_source.dart';
import '../data/source_store.dart';
import '../data/target_source.dart';
import '../models/job.dart';
import '../models/source.dart';
import '../models/source_status.dart';
import '../models/target.dart';
import '../util/format.dart';
import '../util/status_colors.dart';

/// Tooltip der Aktionen, die den Motor brauchen (Ticket #3, Schritt 5).
const String _motorHint = 'Motor noch nicht angebunden';

/// Screen „Quellen" (Ticket #3; Motor-Anbindung Ticket #5).
///
/// Zeigt je Quelle Name · Pfad · zugeordnetes Ziel · Status und lässt Quellen
/// anlegen sowie Ziele zuordnen. Sichtbare Zustände: lädt / Fehler / leer /
/// geladen. „Sichern" ist aktiv, sobald ein [BackupRunner] übergeben wurde –
/// ohne Motor bleibt der Knopf mit Hinweis deaktiviert.
class SourceScreen extends StatefulWidget {
  const SourceScreen({
    super.key,
    required this.sourceSource,
    required this.jobSource,
    required this.targetSource,
    required this.sourceSink,
    required this.folderPicker,
    this.engineStore,
    this.backupRunner,
    this.onDataChanged,
  });

  final SourceSource sourceSource;
  final JobSource jobSource;
  final TargetSource targetSource;
  final SourceSink sourceSink;
  final FolderPicker folderPicker;

  /// Meldet, dass sich die Daten im Repo geändert haben (nach einem
  /// erfolgreichen Lauf) – der „Änderungen"-Screen lädt dann neu (Ticket #11).
  final VoidCallback? onDataChanged;

  /// Einstellungen (Ziel-Rechner, Zielordner, Repo-Pfad). Ohne Angabe bleibt
  /// „Sichern" aus – das ist der Mock-Zustand aus Ticket #3.
  final EngineSettingsSink? engineStore;

  /// Führt den echten Lauf aus. Ohne Angabe bleibt „Sichern" aus.
  final BackupRunner? backupRunner;

  @override
  State<SourceScreen> createState() => _SourceScreenState();
}


class _SourceScreenState extends State<SourceScreen> {
  bool _loading = true;
  String? _loadError;
  List<Source> _sources = const <Source>[];
  List<Target> _targets = const <Target>[];
  List<Job> _jobs = const <Job>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Lädt zuerst die eigene Ablage; ist sie leer, gelten die Mock-Quellen.
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final stored = await widget.sourceSink.loadSources();
      final sources = stored ?? await widget.sourceSource.loadSources();
      final targets = await widget.targetSource.loadTargets();
      final jobs = await widget.jobSource.loadJobs();
      if (!mounted) {
        return;
      }
      setState(() {
        _sources = sources;
        _targets = targets;
        _jobs = jobs;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loadError = error.toString();
        _loading = false;
      });
    }
  }

  /// Übernimmt die neue Liste sofort in die Anzeige und schreibt sie weg.
  Future<void> _persist(List<Source> sources, String failureText) async {
    setState(() => _sources = sources);
    try {
      await widget.sourceSink.saveSources(sources);
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$failureText: $error')),
      );
    }
  }

  Future<void> _assignTarget(Source source, String? targetId) {
    final updated = <Source>[
      for (final entry in _sources)
        entry.id == source.id ? entry.withTargetId(targetId) : entry,
    ];
    return _persist(updated, 'Zuordnung konnte nicht gespeichert werden');
  }

  /// Entfernt eine Quelle aus der Liste – erst nach Rückfrage.
  ///
  /// Nur die Zuordnung in `sources.json` verschwindet; im Repo bleibt alles
  /// (Snapshots und Packs werden nicht angefasst).
  Future<void> _removeSource(Source source) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => _RemoveSourceDialog(source: source),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final updated = <Source>[
      for (final entry in _sources)
        if (entry.id != source.id) entry,
    ];
    await _persist(updated, 'Quelle konnte nicht entfernt werden');
  }

  Future<void> _addSource() async {
    final path = await showDialog<String>(
      context: context,
      builder: (context) => _AddSourceDialog(
        folderPicker: widget.folderPicker,
        existingPaths: <String>[for (final source in _sources) source.path],
      ),
    );
    if (path == null) {
      return;
    }
    final source = Source(
      id: Source.suggestId(path, _sources.map((each) => each.id)),
      // Der Ordner liegt immer auf dieser Maschine; das Ziel ist der Server.
      kind: SourceKind.local,
      path: path,
    );
    await _persist(
      <Source>[..._sources, source],
      'Quelle konnte nicht gespeichert werden',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Backup-Quellen'),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              key: const Key('source-add'),
              onPressed: _loading || _loadError != null ? null : _addSource,
              icon: const Icon(Icons.create_new_folder),
              label: const Text('Quelle hinzufügen'),
            ),
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: CircularProgressIndicator(key: Key('sources-loading')),
        ),
      );
    }
    if (_loadError != null) {
      return _SourcesErrorView(message: _loadError!, onRetry: _load);
    }
    if (_sources.isEmpty) {
      return const _SourcesEmptyView();
    }
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Text('Was soll gesichert werden?', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          'Quelle anlegen, Ziel zuordnen – die Liste bleibt nach einem '
          'Neustart erhalten.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        for (final source in _sources)
          _SourceCard(
            source: source,
            targets: _targets,
            status: SourceStatus.fromJobs(source, _jobs),
            onAssign: (targetId) => _assignTarget(source, targetId),
            onBackup: _canRunBackup ? () => _runBackup(source) : null,
            onRemove: () => _removeSource(source),
          ),
      ],
    );
  }

  /// Motor vorhanden? Nur dann darf „Sichern" gedrückt werden.
  bool get _canRunBackup =>
      widget.backupRunner != null && widget.engineStore != null;

  /// Ziel der Quelle aus der geladenen Liste – `null`, wenn keins zugeordnet.
  Target? _targetFor(Source source) {
    for (final target in _targets) {
      if (target.id == source.targetId) {
        return target;
      }
    }
    return null;
  }

  /// Klartext, warum dieses Ziel nicht taugt – `null` heißt: taugt.
  static String? _blockReason(Target target) {
    switch (target.status) {
      case TargetStatus.readonly:
        return '${target.displayLabel} ist als Backup-Ziel nicht geeignet '
            '(Dateisystem ${target.filesystem ?? 'unbekannt'}) – bitte ein '
            'anderes Ziel wählen.';
      case TargetStatus.full:
        return '${target.displayLabel} ist voll – bitte ein anderes Ziel '
            'wählen.';
      case TargetStatus.missing:
        return '${target.displayLabel} ist nicht angeschlossen.';
      case TargetStatus.error:
        return '${target.displayLabel} konnte nicht geprüft werden.';
      case TargetStatus.ok:
      case TargetStatus.uninitialized:
        return null;
    }
  }

  void _say(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// Echter Lauf: Einstellungen laden, Ziel prüfen, Dialog öffnen, Motor starten.
  Future<void> _runBackup(Source source) async {
    final store = widget.engineStore;
    final runner = widget.backupRunner;
    if (store == null || runner == null) {
      return;
    }
    // Ohne zugeordnetes Ziel wird nichts gesichert – nie auf eine Platte raten.
    final target = _targetFor(source);
    if (target == null) {
      _say('Kein Backup-Ziel zugeordnet – bitte bei der Quelle ein Ziel wählen.');
      return;
    }
    final mount = target.mount;
    if (mount == null || EngineSettings.driveLetterOf(mount).isEmpty) {
      _say('Das Ziel ${target.displayLabel} meldet kein Laufwerk.');
      return;
    }
    final blocked = _blockReason(target);
    if (blocked != null) {
      _say(blocked);
      return;
    }
    final EngineSettings settings;
    try {
      settings = await store.load();
    } catch (error) {
      if (!mounted) {
        return;
      }
      _say('Einstellungen nicht lesbar: $error');
      return;
    }
    if (!mounted) {
      return;
    }
    final succeeded = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _BackupRunDialog(
        source: source,
        settings: settings,
        runner: runner,
        mount: mount,
      ),
    );
    if (!mounted || succeeded != true) {
      return;
    }
    // Nach einem erfolgreichen Lauf zeigen Karte und Liste sofort die neuen
    // Zahlen – ohne Neustart (Ticket #11).
    await _load();
    widget.onDataChanged?.call();
  }
}

/// Wert des Eintrags „nicht zugeordnet" in der Ziel-Auswahl.
///
/// `DropdownButton` behandelt `null` als „keine Auswahl" und zeigt dann keinen
/// Eintrag an – deshalb ein eigener, unmöglicher Kennungswert.
const String _noTarget = '';

/// Eine Quelle als Karte: Kopf, Ziel-Zuordnung, Status, Aktionen.
class _SourceCard extends StatelessWidget {
  const _SourceCard({
    required this.source,
    required this.targets,
    required this.status,
    required this.onAssign,
    required this.onRemove,
    this.onBackup,
  });

  final Source source;
  final List<Target> targets;
  final SourceStatus status;
  final ValueChanged<String?> onAssign;

  /// Nimmt die Quelle aus der Liste (mit Rückfrage im Screen).
  final VoidCallback onRemove;

  /// Startet eine echte Sicherung; `null` = Motor nicht angebunden.
  final VoidCallback? onBackup;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final known = targets.any((target) => target.id == source.targetId);
    return Card(
      key: Key('source-tile-${source.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(Icons.folder_open, color: theme.colorScheme.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        source.displayLabel,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
                      Text(_placeLine(), style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                if (!source.enabled) const _HintBadge(text: 'aus'),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: Key('source-target-select-${source.id}'),
              initialValue: known ? source.targetId! : _noTarget,
              decoration: const InputDecoration(
                labelText: 'Backup-Ziel',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: <DropdownMenuItem<String>>[
                const DropdownMenuItem<String>(
                  value: _noTarget,
                  child: Text('nicht zugeordnet'),
                ),
                for (final target in targets)
                  DropdownMenuItem<String>(
                    value: target.id,
                    child: Text(target.displayLabel),
                  ),
              ],
              onChanged: (value) =>
                  onAssign(value == null || value == _noTarget ? null : value),
            ),
            if (!source.hasTarget)
              Padding(
                key: Key('source-no-target-${source.id}'),
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: <Widget>[
                    Icon(
                      Icons.warning_amber,
                      size: 18,
                      color: warningColor(theme),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Kein Ziel zugeordnet – sichern erst nach Zuordnung',
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: warningColor(theme)),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            _StatusCard(status: status),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                Tooltip(
                  message: _motorHint,
                  child: OutlinedButton.icon(
                    key: Key('source-dry-run-${source.id}'),
                    onPressed: null,
                    icon: const Icon(Icons.play_circle_outline),
                    label: const Text('Trockenlauf'),
                  ),
                ),
                Tooltip(
                  message: onBackup == null
                      ? _motorHint
                      : 'Sichert den Ordner über den Motor auf das Ziel',
                  child: FilledButton.icon(
                    key: Key('source-backup-${source.id}'),
                    onPressed: onBackup,
                    icon: const Icon(Icons.save_alt),
                    label: const Text('Sichern'),
                  ),
                ),
                OutlinedButton.icon(
                  key: Key('source-remove-${source.id}'),
                  onPressed: onRemove,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Entfernen'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// „auf diesem Rechner · SOUNDSTATION" (Pfad nur, wenn er nicht schon oben
  /// als Name steht).
  String _placeLine() {
    return <String>[
      source.kind.label,
      if (source.host != null) source.host!,
      if (source.displayLabel != source.path) source.path,
    ].join(' · ');
  }
}

/// Status-Karte einer Quelle (Ticket #3, Schritt 4).
///
/// Zeigt letzter Snapshot, +neu / geändert / −gelöscht, Dauer und übertragene
/// Bytes. Ohne Lauf steht dort „Noch keine Sicherung" – keine erfundenen Nullen.
class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.status});

  final SourceStatus status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final failed = status.failed;
    return Container(
      key: Key('source-status-${status.sourceId}'),
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: (failed ? theme.colorScheme.error : theme.colorScheme.surface)
            .withValues(alpha: failed ? 0.08 : 0.0),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: failed
              ? theme.colorScheme.error.withValues(alpha: 0.5)
              : theme.colorScheme.outlineVariant,
        ),
      ),
      child: status.hasRun
          ? _buildRun(theme)
          : Text(
              'Noch keine Sicherung',
              key: Key('source-status-none-${status.sourceId}'),
              style: theme.textTheme.bodyMedium,
            ),
    );
  }

  Widget _buildRun(ThemeData theme) {
    final lines = <Widget>[
      Row(
        children: <Widget>[
          Icon(
            status.failed ? Icons.error_outline : Icons.history,
            size: 18,
            color: status.failed
                ? theme.colorScheme.error
                : theme.colorScheme.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              status.failed
                  ? 'Letzter Lauf fehlgeschlagen: '
                      '${status.errorCode ?? 'Fehler'}'
                  : 'Letzter Lauf: ${status.mode?.label ?? 'unbekannt'}',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
      if (status.errorMessage != null) ...<Widget>[
        const SizedBox(height: 4),
        Text(status.errorMessage!, style: theme.textTheme.bodySmall),
      ],
      const SizedBox(height: 6),
      Text(
        'Letzter Snapshot: ${status.lastSnapshotId ?? 'kein Snapshot'} · '
        '${formatTimestamp(status.lastRunAt)}',
        style: theme.textTheme.bodySmall,
      ),
      Text(
        '+${_count(status.newFiles)} neu · '
        '${_count(status.changedFiles)} geändert · '
        '−${_count(status.deletedFiles)} gelöscht',
        style: theme.textTheme.bodySmall,
      ),
      Text(
        'Dauer ${formatDuration(status.durationMs)} · '
        '${formatBytes(status.bytesTransferred)} übertragen',
        style: theme.textTheme.bodySmall,
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: lines,
    );
  }

  /// Unbekannte Zahl bleibt „?" – niemals 0.
  String _count(int? value) => value?.toString() ?? '?';
}

/// Kleines Etikett, z. B. „aus" bei deaktivierter Quelle.
class _HintBadge extends StatelessWidget {
  const _HintBadge({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.outline.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(text, style: theme.textTheme.labelMedium),
    );
  }
}

/// Dialog „Quelle hinzufügen": Ordner-Dialog (`file_selector`) **oder** Pfad
/// eintippen – beides landet in derselben Prüfung. Liefert den Pfad oder
/// `null` bei Abbruch.
///
/// Kein Rechner-Feld: gesichert wird immer von dieser Maschine auf das
/// Serverziel (Ziel kommt aus den Einstellungen, nicht aus der Quelle).
class _AddSourceDialog extends StatefulWidget {
  const _AddSourceDialog({
    required this.folderPicker,
    required this.existingPaths,
  });

  final FolderPicker folderPicker;
  final List<String> existingPaths;

  @override
  State<_AddSourceDialog> createState() => _AddSourceDialogState();
}

class _AddSourceDialogState extends State<_AddSourceDialog> {
  final TextEditingController _pathController = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _pathController.dispose();
    super.dispose();
  }

  Future<void> _pickFolder() async {
    try {
      final path = await widget.folderPicker.pickFolder();
      if (path == null || path.isEmpty || !mounted) {
        return;
      }
      setState(() {
        _pathController.text = path;
        _error = null;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _error = 'Ordner-Dialog nicht verfügbar: $error');
    }
  }

  void _submit() {
    final path = _pathController.text.trim();
    if (path.isEmpty) {
      setState(
        () => _error = 'Bitte einen Ordner wählen oder einen Pfad eintippen',
      );
      return;
    }
    if (widget.existingPaths.contains(path)) {
      setState(() => _error = 'Diese Quelle gibt es schon');
      return;
    }
    Navigator.of(context).pop(path);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      key: const Key('add-source-dialog'),
      title: const Text('Quelle hinzufügen'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            TextField(
              key: const Key('add-source-path'),
              controller: _pathController,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Ordner / Pfad',
                hintText: r'z. B. K:\BACKUP oder /home/tohan',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 4),
            TextButton.icon(
              key: const Key('add-source-pick'),
              onPressed: _pickFolder,
              icon: const Icon(Icons.folder_open),
              label: const Text('Ordner wählen…'),
            ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                _error!,
                key: const Key('add-source-error'),
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('add-source-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          key: const Key('add-source-confirm'),
          onPressed: _submit,
          child: const Text('Hinzufügen'),
        ),
      ],
    );
  }
}

/// Rückfrage vor dem Entfernen einer Quelle.
///
/// Klarstellung in der Meldung: nur die Zuordnung in `sources.json` geht weg,
/// im Repo bleibt alles.
class _RemoveSourceDialog extends StatelessWidget {
  const _RemoveSourceDialog({required this.source});

  final Source source;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      key: const Key('remove-source-dialog'),
      title: const Text('Quelle entfernen?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(source.displayLabel, style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          const Text(
            'Die Quelle verschwindet aus der Liste. Im Repo bleibt alles '
            'erhalten – Snapshots und Packs werden nicht gelöscht.',
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('remove-source-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          key: const Key('remove-source-confirm'),
          style: FilledButton.styleFrom(
            backgroundColor: theme.colorScheme.error,
            foregroundColor: theme.colorScheme.onError,
          ),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Entfernen'),
        ),
      ],
    );
  }
}

class _SourcesErrorView extends StatelessWidget {
  const _SourcesErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      key: const Key('sources-error'),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.error_outline, size: 48, color: theme.colorScheme.error),
            const SizedBox(height: 12),
            Text(
              'Quellen konnten nicht geladen werden',
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('sources-retry'),
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Erneut versuchen'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SourcesEmptyView extends StatelessWidget {
  const _SourcesEmptyView();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      key: const Key('sources-empty'),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.folder_off_outlined,
              size: 48,
              color: theme.colorScheme.outline,
            ),
            const SizedBox(height: 12),
            Text(
              'Noch keine Quellen',
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Mit „Quelle hinzufügen" einen Ordner anlegen.',
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// Dialog für den echten Sicherungslauf (Ticket #5).
///
/// Startet den Motor beim Öffnen, zeigt während des Laufs einen Fortschritt und
/// danach die Zahlen des Snapshots. Fehler werden im Klartext genannt – die
/// Oberfläche behauptet nie einen Erfolg, den es nicht gab.
class _BackupRunDialog extends StatefulWidget {
  const _BackupRunDialog({
    required this.source,
    required this.settings,
    required this.runner,
    required this.mount,
  });

  final Source source;
  final EngineSettings settings;
  final BackupRunner runner;

  /// Laufwerk des gewählten Ziels (z. B. `E:\`) – bestimmt den Pfad am Ziel.
  final String mount;

  @override
  State<_BackupRunDialog> createState() => _BackupRunDialogState();
}

class _BackupRunDialogState extends State<_BackupRunDialog> {
  bool _running = true;
  BackupOutcome? _outcome;
  String? _failure;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    BackupOutcome? outcome;
    String? failure;
    try {
      outcome = await widget.runner.run(
        sourcePath: widget.source.path,
        settings: widget.settings,
        mount: widget.mount,
      );
    } catch (error) {
      failure = error.toString();
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _outcome = outcome;
      _failure = failure;
      _running = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final outcome = _outcome;
    final lines = <String>[
      'Quelle: ${widget.source.path}',
      'Ziel  : ${widget.settings.remoteTargetFor(widget.mount)}',
      if (_failure != null) 'Fehler: $_failure',
      if (outcome != null) ...outcome.lines,
    ];

    return AlertDialog(
      key: const Key('backup-run-dialog'),
      title: Text(_running ? 'Sicherung läuft …' : 'Sicherung'),
      content: SizedBox(
        width: 520,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (_running)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: <Widget>[
                    CircularProgressIndicator(key: Key('backup-running')),
                    SizedBox(width: 16),
                    Expanded(child: Text('Der Motor liest, hashed und überträgt.')),
                  ],
                ),
              ),
            for (final line in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  line,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            if (outcome != null && !outcome.ok)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Es wurde nichts als Erfolg gemeldet.',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.error),
                ),
              ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('backup-run-close'),
          onPressed: _running
              ? null
              : () => Navigator.of(context).pop(_outcome?.ok ?? false),
          child: const Text('Schließen'),
        ),
      ],
    );
  }
}

