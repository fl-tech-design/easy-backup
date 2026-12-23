import 'package:flutter/material.dart';

import '../data/selection_store.dart';
import '../data/target_source.dart';
import '../models/target.dart';
import '../util/format.dart';
import '../util/status_colors.dart';

/// Start-Screen: „Backup-Ziel wählen" (Ticket #1, Mock-Daten).
///
/// Zeigt die Ziele mit Name · Dateisystem · frei/gesamt · Status und merkt
/// sich die Auswahl. Sichtbare Zustände: lädt / Fehler / leer / geladen.
class TargetScreen extends StatefulWidget {
  const TargetScreen({
    super.key,
    required this.source,
    required this.selectionSink,
  });

  final TargetSource source;
  final SelectionSink selectionSink;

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
      ],
    );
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
              'Mock-Daten: app/assets/mock/targets.json',
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
