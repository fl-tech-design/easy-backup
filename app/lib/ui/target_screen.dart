import 'dart:async';

import 'package:flutter/material.dart';

import '../data/engine_settings.dart';
import '../data/engine_setup.dart';
import '../data/selection_store.dart';
import '../data/target_source.dart';
import '../models/target.dart';
import '../util/format.dart';
import '../util/status_colors.dart';

/// Start-Screen: „Backup-Ziel wählen" (Ticket #1, Mock-Daten).
///
/// Zeigt die Ziele mit Name · Dateisystem · frei/gesamt · Status und merkt
/// sich die Auswahl. Sichtbare Zustände: lädt / Fehler / leer / geladen.
/// Mit [engineStore] kommt unten das Feld für den Zielordner auf dem echten
/// Ziel (Ticket #5) dazu.
class TargetScreen extends StatefulWidget {
  const TargetScreen({
    super.key,
    required this.source,
    required this.selectionSink,
    this.engineStore,
    this.setupRunner,
  });

  final TargetSource source;
  final SelectionSink selectionSink;

  /// Einstellungen des Motors. Ohne Angabe bleibt der Zielordner-Abschnitt aus
  /// (Mock-Zustand aus Ticket #1).
  final EngineSettingsSink? engineStore;

  /// Assistent für den SSH-Zugang; ohne Angabe `EngineSetupRunner`.
  final SetupRunner? setupRunner;

  @override
  State<TargetScreen> createState() => _TargetScreenState();
}

class _TargetScreenState extends State<TargetScreen> {
  bool _loading = true;
  String? _loadError;
  List<Target> _targets = const <Target>[];
  String? _selectedId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final targets = await widget.source.loadTargets();
      final savedId = await widget.selectionSink.loadSelectedId();
      if (!mounted) {
        return;
      }
      setState(() {
        _targets = targets;
        // Eine gespeicherte Kennung, die es nicht mehr gibt, wird verworfen –
        // nicht auf ein anderes Ziel umgebogen.
        _selectedId = targets.any((target) => target.id == savedId)
            ? savedId
            : null;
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

  Future<void> _select(Target target) async {
    setState(() => _selectedId = target.id);
    try {
      await widget.selectionSink.saveSelectedId(target.id);
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Auswahl konnte nicht gespeichert werden: $error'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Backup-Ziel wählen'),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton.icon(
              key: const Key('target-setup'),
              onPressed: _openSetup,
              icon: const Icon(Icons.vpn_key),
              label: const Text('Server einrichten'),
            ),
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  /// Öffnet den Assistenten für den Server-Zugang und lädt danach neu.
  Future<void> _openSetup() async {
    final runner = widget.setupRunner ?? EngineSetupRunner();
    final done = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _SetupDialog(runner: runner),
    );
    if (done == true && mounted) {
      await _load();
    }
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: CircularProgressIndicator(key: Key('targets-loading')),
        ),
      );
    }
    if (_loadError != null) {
      return _ErrorView(message: _loadError!, onRetry: _load);
    }
    if (_targets.isEmpty) {
      return const _EmptyView();
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Text(
          'Ziel für die Sicherung auswählen',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        Text(
          'Die Auswahl wird gespeichert und beim nächsten Start markiert.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        for (final target in _targets)
          _TargetCard(
            target: target,
            selected: target.id == _selectedId,
            onTap: () => _select(target),
          ),
        if (widget.engineStore != null) ...<Widget>[
          const SizedBox(height: 8),
          _EngineSettingsCard(
            store: widget.engineStore!,
            onSaved: _refreshTargets,
          ),
        ],
      ],
    );
  }

  /// Ziele still nachladen (nachdem der Zielordner gespeichert wurde).
  ///
  /// Bewusst ohne Ladezustand: der Fokus im Textfeld bleibt erhalten. Geht der
  /// Scan schief, bleibt die bisherige Liste stehen – der nächste Aufruf von
  /// [_load] (oder „Erneut versuchen") zeigt den Fehler im Klartext.
  Future<void> _refreshTargets() async {
    try {
      final targets = await widget.source.loadTargets();
      if (!mounted) {
        return;
      }
      setState(() {
        _targets = targets;
        _selectedId = targets.any((target) => target.id == _selectedId)
            ? _selectedId
            : null;
      });
    } catch (error) {
      debugPrint('Ziele konnten nicht neu geladen werden: $error');
    }
  }
}

class _TargetCard extends StatelessWidget {
  const _TargetCard({
    required this.target,
    required this.selected,
    required this.onTap,
  });

  final Target target;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final border = selected
        ? BorderSide(color: theme.colorScheme.primary, width: 2)
        : BorderSide(color: theme.colorScheme.outlineVariant);

    return Card(
      key: Key('target-tile-${target.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: border,
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(Icons.storage, color: theme.colorScheme.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          target.displayLabel,
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _spaceLine(),
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  if (selected)
                    Icon(
                      Icons.check_circle,
                      key: Key('selected-marker-${target.id}'),
                      color: theme.colorScheme.primary,
                    )
                  else
                    Icon(
                      Icons.radio_button_unchecked,
                      color: theme.colorScheme.outline,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  _StatusBadge(status: target.status),
                  Text(_detailsLine(), style: theme.textTheme.bodySmall),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// „NTFS · 1,82 TiB frei von 2,00 TiB" – fehlende Werte als „unbekannt".
  String _spaceLine() {
    final filesystem = target.filesystem ?? 'Dateisystem unbekannt';
    if (target.freeBytes == null && target.sizeBytes == null) {
      return '$filesystem · Platz unbekannt';
    }
    return '$filesystem · ${formatBytes(target.freeBytes)} frei von '
        '${formatBytes(target.sizeBytes)}';
  }

  /// „SOUNDSTATION · E:\ · verschlüsselt · geprüft 23.12.2026 16:09".
  String _detailsLine() {
    final parts = <String>[];
    final place = <String>[
      if (target.host != null) target.host!,
      if (target.mount != null) target.mount!,
    ].join(' · ');
    if (place.isNotEmpty) {
      parts.add(place);
    }
    parts.add(switch (target.encrypted) {
      true => 'verschlüsselt',
      false => 'unverschlüsselt',
      null => 'Verschlüsselung unbekannt',
    });
    parts.add('geprüft ${formatTimestamp(target.checkedAt)}');
    return parts.join(' · ');
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final TargetStatus status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = switch (status) {
      TargetStatus.ok => okColor(theme),
      TargetStatus.full => theme.colorScheme.error,
      TargetStatus.readonly => warningColor(theme),
      TargetStatus.missing => theme.colorScheme.outline,
      TargetStatus.uninitialized => warningColor(theme),
      TargetStatus.error => theme.colorScheme.error,
    };

    return Container(
      key: Key('status-badge-${status.wire}'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        status.label,
        style: theme.textTheme.labelMedium?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      key: const Key('targets-error'),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.error_outline, size: 48, color: theme.colorScheme.error),
            const SizedBox(height: 12),
            Text(
              'Ziele konnten nicht geladen werden',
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
              key: const Key('targets-retry'),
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

class _EmptyView extends StatelessWidget {
  const _EmptyView();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      key: const Key('targets-empty'),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.storage_outlined,
              size: 48,
              color: theme.colorScheme.outline,
            ),
            const SizedBox(height: 12),
            Text(
              'Keine Backup-Ziele gefunden',
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Der Scan auf dem Ziel hat keine Laufwerke geliefert.',
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// Einstellungen des Ziels: der **Backup-Name** (Ordner auf dem Laufwerk).
///
/// Alltagssprache statt Technik (GUI 0.11.0): kein „Rechner (SSH-Ziel)" mehr –
/// der Server steht fest in `engine.json`. Die **Platte** kommt aus dem oben
/// gewählten Ziel, nicht aus einer festen Annahme.
///
/// **Speichert automatisch** (wie Quellen-Zuordnung und Zielauswahl): kein
/// „Merken"-Knopf, 600 ms nach der letzten Eingabe wird geschrieben und
/// [onSaved] gerufen.
class _EngineSettingsCard extends StatefulWidget {
  const _EngineSettingsCard({required this.store, this.onSaved});

  final EngineSettingsSink store;

  /// Wird nach jedem erfolgreichen Speichern gerufen (Ziele neu scannen).
  final VoidCallback? onSaved;

  @override
  State<_EngineSettingsCard> createState() => _EngineSettingsCardState();
}

class _EngineSettingsCardState extends State<_EngineSettingsCard> {
  final TextEditingController _folder = TextEditingController();
  EngineSettings _loaded = const EngineSettings();
  Timer? _debounce;
  bool _dirty = false;
  bool _loading = true;
  String? _error;
  String? _note;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    if (_dirty) {
      // Letzte Eingabe nicht verlieren: vor dem Freigeben des Feldes sichern.
      _save();
    }
    _folder.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final settings = await widget.store.load();
      if (!mounted) {
        return;
      }
      setState(() {
        _loaded = settings;
        _folder.text = settings.folder;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  void _onChanged() {
    _dirty = true;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), _save);
  }

  Future<void> _save() async {
    _debounce?.cancel();
    final folder = _folder.text.trim().isEmpty
        ? EngineSettings.defaultFolder
        : _folder.text.trim();
    if (folder.contains('/') || folder.contains('\\')) {
      _dirty = false;
      if (mounted) {
        setState(
          () => _note = 'Bitte nur einen Namen eingeben, keinen Pfad '
              '(z. B. „Backup 01").',
        );
      }
      return;
    }
    // Host und Pfade bleiben, wie sie geladen wurden – nur der Name ändert sich.
    final settings = _loaded.copyWith(folder: folder);
    _loaded = settings;
    _dirty = false;
    try {
      await widget.store.save(settings);
      if (!mounted) {
        return;
      }
      setState(() => _note = 'Gespeichert: Backup-Name „${settings.folder}"');
      widget.onSaved?.call();
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _note = 'Nicht gespeichert: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: const Key('engine-settings-card'),
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('Backup-Ordner', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'So heißt der Ordner auf dem Laufwerk, in dem deine Backups '
              'liegen. Er wird beim ersten Sichern automatisch angelegt '
              '(Vorgabe: „${EngineSettings.defaultFolder}"). '
              'Änderungen werden automatisch gespeichert.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: LinearProgressIndicator(key: Key('engine-settings-loading')),
              )
            else
              TextField(
                key: const Key('engine-folder-field'),
                controller: _folder,
                onChanged: (_) => _onChanged(),
                decoration: const InputDecoration(
                  labelText: 'Backup-Name',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            if (_note != null) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                _note!,
                key: const Key('engine-settings-note'),
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (_error != null) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                'Nicht lesbar: $_error',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.error),
              ),
            ],
          ],
        ),
      ),
    );
  }
}


/// Assistent „Server einrichten" (Motor 0.6.0, Befehl `setup`).
///
/// Fragt Server, Benutzer und **einmalig** das Passwort ab. Der Motor erzeugt
/// den Schlüssel, hinterlegt ihn am Ziel und schreibt `~/.ssh/config`; das
/// Passwort wird nicht gespeichert.
class _SetupDialog extends StatefulWidget {
  const _SetupDialog({required this.runner});

  final SetupRunner runner;

  @override
  State<_SetupDialog> createState() => _SetupDialogState();
}

class _SetupDialogState extends State<_SetupDialog> {
  final TextEditingController _host = TextEditingController();
  final TextEditingController _user = TextEditingController();
  final TextEditingController _password = TextEditingController();
  bool _running = false;
  SetupOutcome? _outcome;
  String? _error;

  @override
  void dispose() {
    _host.dispose();
    _user.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final host = _host.text.trim();
    final user = _user.text.trim();
    if (host.isEmpty || user.isEmpty || _password.text.isEmpty) {
      setState(
        () => _error = 'Bitte Server, Benutzer und Passwort eingeben.',
      );
      return;
    }
    setState(() {
      _running = true;
      _error = null;
      _outcome = null;
    });
    SetupOutcome? outcome;
    String? failure;
    try {
      outcome = await widget.runner.run(
        host: host,
        user: user,
        password: _password.text,
      );
    } catch (error) {
      failure = error.toString();
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _running = false;
      _outcome = outcome;
      _error = failure;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final outcome = _outcome;
    return AlertDialog(
      key: const Key('setup-dialog'),
      title: const Text('Server einrichten'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Der Assistent erzeugt einen Schlüssel, hinterlegt ihn einmalig '
                'mit dem Passwort auf dem Server und trägt ihn in '
                '~/.ssh/config ein. Das Passwort wird nicht gespeichert.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('setup-host'),
                controller: _host,
                enabled: !_running,
                decoration: const InputDecoration(
                  labelText: 'Server (Name oder IP)',
                  hintText: 'z. B. 192.168.1.25',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('setup-user'),
                controller: _user,
                enabled: !_running,
                decoration: const InputDecoration(
                  labelText: 'Benutzer',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('setup-password'),
                controller: _password,
                enabled: !_running,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Passwort (nur einmalig)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              if (_running) ...<Widget>[
                const SizedBox(height: 12),
                const Row(
                  children: <Widget>[
                    CircularProgressIndicator(key: Key('setup-running')),
                    SizedBox(width: 12),
                    Expanded(child: Text('Verbindung wird eingerichtet …')),
                  ],
                ),
              ],
              if (_error != null) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  key: const Key('setup-error'),
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.error),
                ),
              ],
              if (outcome != null) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  outcome.ok
                      ? 'Fertig – die App nutzt jetzt „${outcome.alias}".'
                      : 'Das hat nicht geklappt.',
                  key: const Key('setup-result'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: outcome.ok ? null : theme.colorScheme.error,
                  ),
                ),
                for (final step in outcome.steps)
                  Text('· $step', style: theme.textTheme.bodySmall),
                if (outcome.error != null)
                  Text(
                    outcome.error!,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.colorScheme.error),
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('setup-close'),
          onPressed: _running
              ? null
              : () => Navigator.of(context).pop(_outcome?.ok ?? false),
          child: Text(outcome?.ok == true ? 'Fertig' : 'Schließen'),
        ),
        if (outcome?.ok != true)
          FilledButton(
            key: const Key('setup-start'),
            onPressed: _running ? null : _start,
            child: const Text('Einrichten'),
          ),
      ],
    );
  }
}

