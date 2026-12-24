import 'dart:async';

import 'package:flutter/material.dart';

import '../data/engine_settings.dart';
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
  });

  final TargetSource source;
  final SelectionSink selectionSink;

  /// Einstellungen des Motors. Ohne Angabe bleibt der Zielordner-Abschnitt aus
  /// (Mock-Zustand aus Ticket #1).
  final EngineSettingsSink? engineStore;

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
      ),
      body: _buildBody(),
    );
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

/// Einstellungen des Ziels: Rechner und Zielordner (Ticket #5, GUI 0.10.0).
///
/// Hier wird der Ordner festgelegt, den die Sicherung auf dem Backup-Laufwerk
/// anlegt (z. B. „Backup 01"). Die Werte liegen in `engine.json` und werden
/// beim Sichern und beim Ziel-Scan gelesen – der Ordner entsteht beim ersten
/// Lauf.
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
  final TextEditingController _host = TextEditingController();
  final TextEditingController _folder = TextEditingController();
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
      // Letzte Eingabe nicht verlieren: vor dem Freigeben der Felder sichern.
      _save();
    }
    _host.dispose();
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
        _host.text = settings.host;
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
    final host = _host.text.trim().isEmpty
        ? EngineSettings.defaultHost
        : _host.text.trim();
    final folder = _folder.text.trim().isEmpty
        ? EngineSettings.defaultFolder
        : _folder.text.trim();
    if (folder.contains('/') || folder.contains('\\')) {
      _dirty = false;
      if (mounted) {
        setState(() => _note = 'Der Zielordner ist ein einzelner Name, keine Pfadangabe.');
      }
      return;
    }
    final settings = EngineSettings(host: host, folder: folder);
    _dirty = false;
    try {
      await widget.store.save(settings);
      if (!mounted) {
        return;
      }
      setState(() => _note = 'Gespeichert: ${settings.remoteTarget}');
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
            Text('Zielordner auf dem Backup-Laufwerk',
                style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Der Ordner wird beim ersten Sichern auf dem Ziel angelegt '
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
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      key: const Key('engine-host-field'),
                      controller: _host,
                      onChanged: (_) => _onChanged(),
                      decoration: const InputDecoration(
                        labelText: 'Rechner (SSH-Ziel)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      key: const Key('engine-folder-field'),
                      controller: _folder,
                      onChanged: (_) => _onChanged(),
                      decoration: const InputDecoration(
                        labelText: 'Zielordner',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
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

