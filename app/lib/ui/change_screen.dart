import 'package:flutter/material.dart';

import '../data/diff_file_source.dart';
import '../data/diff_source.dart';
import '../data/source_source.dart';
import '../models/diff.dart';
import '../models/diff_file.dart';
import '../models/source.dart';
import '../util/format.dart';
import '../util/status_colors.dart';

/// Schreibschrift für den Datei-Vergleich (nur Bordmittel, kein Fremdpaket).
const TextStyle _monoStyle = TextStyle(
  fontFamily: 'monospace',
  fontFamilyFallback: <String>['Courier New', 'DejaVu Sans Mono'],
  fontSize: 12.5,
);

/// Screen „Änderungen" (Ticket #4, Mock-Daten).
///
/// Zeigt je Quelle drei Gruppen (neu / geändert / gelöscht) mit Anzahl und je
/// Datei **alt** und **neu** (Größe + Datum). Der Vergleich einer Datei
/// entsteht erst auf Klick – nie vorab für die ganze Liste.
class ChangeScreen extends StatefulWidget {
  const ChangeScreen({
    super.key,
    required this.diffSource,
    required this.diffFileSource,
    required this.sourceSource,
  });

  final DiffSource diffSource;
  final DiffFileSource diffFileSource;
  final SourceSource sourceSource;

  @override
  State<ChangeScreen> createState() => _ChangeScreenState();
}

class _ChangeScreenState extends State<ChangeScreen> {
  bool _loading = true;
  String? _loadError;
  List<Diff> _diffs = const <Diff>[];
  List<Source> _sources = const <Source>[];
  String? _selectedSourceId;
  _Filter _filter = _Filter.all;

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
      final diffs = await widget.diffSource.loadDiffs();
      final sources = await widget.sourceSource.loadSources();
      if (!mounted) {
        return;
      }
      setState(() {
        _diffs = diffs;
        _sources = sources;
        _selectedSourceId = _resolveSourceId(diffs, _selectedSourceId);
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

  /// Behält die gewählte Quelle, wenn es sie noch gibt – sonst die erste.
  static String? _resolveSourceId(List<Diff> diffs, String? wanted) {
    if (diffs.isEmpty) {
      return null;
    }
    for (final diff in diffs) {
      if (diff.sourceId == wanted) {
        return wanted;
      }
    }
    return diffs.first.sourceId;
  }

  Diff _currentDiff() {
    for (final diff in _diffs) {
      if (diff.sourceId == _selectedSourceId) {
        return diff;
      }
    }
    return _diffs.first;
  }

  /// Anzeigename der Quelle; ohne Treffer die Kennung selbst.
  String _labelOf(String sourceId) {
    for (final source in _sources) {
      if (source.id == sourceId) {
        return source.displayLabel;
      }
    }
    return sourceId;
  }

  /// Flache Liste aus Gruppen-Köpfen und Einträgen – so bleibt die Anzeige
  /// auch bei 500 Einträgen flüssig (`ListView.builder`).
  List<_Row> _rowsFor(Diff diff) {
    final rows = <_Row>[];
    for (final kind in ChangeKind.values) {
      if (!_filter.matches(kind)) {
        continue;
      }
      rows.add(_GroupRow(kind, diff.countOf(kind)));
      for (final entry in diff.entriesOf(kind)) {
        rows.add(_EntryRow(entry));
      }
    }
    return rows;
  }

  Future<void> _openDetail(DiffEntry entry) async {
    await showDialog<void>(
      context: context,
      builder: (context) => _FileDiffDialog(
        entry: entry,
        source: widget.diffFileSource,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Änderungen je Quelle')),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: CircularProgressIndicator(key: Key('changes-loading')),
        ),
      );
    }
    if (_loadError != null) {
      return _ChangesErrorView(message: _loadError!, onRetry: _load);
    }
    if (_diffs.isEmpty) {
      return const _ChangesEmptyView();
    }

    final theme = Theme.of(context);
    final diff = _currentDiff();
    final rows = _rowsFor(diff);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Quelle',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    key: const Key('change-source-select'),
                    value: diff.sourceId,
                    isExpanded: true,
                    items: <DropdownMenuItem<String>>[
                      for (final each in _diffs)
                        DropdownMenuItem<String>(
                          value: each.sourceId,
                          child: Text(_labelOf(each.sourceId)),
                        ),
                    ],
                    onChanged: (value) =>
                        setState(() => _selectedSourceId = value),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Stand ${diff.fromSnapshotId ?? '—'} → '
                '${diff.toSnapshotId ?? '—'}',
                key: const Key('change-stand'),
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              SegmentedButton<_Filter>(
                key: const Key('change-filter'),
                showSelectedIcon: false,
                segments: <ButtonSegment<_Filter>>[
                  for (final filter in _Filter.values)
                    ButtonSegment<_Filter>(
                      value: filter,
                      label: Text(
                        filter.label,
                        key: Key('change-filter-${filter.name}'),
                      ),
                    ),
                ],
                selected: <_Filter>{_filter},
                onSelectionChanged: (selection) =>
                    setState(() => _filter = selection.first),
              ),
              if (diff.truncated) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  'Liste gekürzt: ${diff.entries.length} von '
                  '${diff.totalCount ?? '?'} Einträgen – die Zahlen der '
                  'Gruppen sind vollständig.',
                  key: const Key('change-truncated'),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView.builder(
            key: const Key('change-list'),
            padding: const EdgeInsets.only(bottom: 24),
            itemCount: rows.length,
            itemBuilder: (context, index) {
              final row = rows[index];
              return switch (row) {
                _GroupRow() => _GroupHeader(kind: row.kind, count: row.count),
                _EntryRow() => _EntryTile(
                    entry: row.entry,
                    onTap: () => _openDetail(row.entry),
                  ),
              };
            },
          ),
        ),
      ],
    );
  }
}

/// Filter über der Liste: alle Gruppen oder nur eine.
enum _Filter {
  all('Alle'),
  added('Neu'),
  changed('Geändert'),
  deleted('Gelöscht');

  const _Filter(this.label);

  final String label;

  /// Zeigt dieser Filter die Gruppe [kind]?
  bool matches(ChangeKind kind) {
    if (this == _Filter.all) {
      return true;
    }
    return name == kind.wire;
  }
}

/// Eine Zeile der flachen Liste: Gruppen-Kopf oder Datei-Eintrag.
sealed class _Row {
  const _Row();
}

class _GroupRow extends _Row {
  const _GroupRow(this.kind, this.count);

  final ChangeKind kind;
  final int? count;
}

class _EntryRow extends _Row {
  const _EntryRow(this.entry);

  final DiffEntry entry;
}

/// Kopf einer Gruppe: „Neu · 1203" (Zahl aus `counts`, `?` = unbekannt).
class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.kind, required this.count});

  final ChangeKind kind;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = _changeColor(theme, kind);
    return Container(
      key: Key('change-group-${kind.wire}'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Row(
        children: <Widget>[
          Icon(_changeIcon(kind), size: 18, color: color),
          const SizedBox(width: 8),
          Text(
            '${kind.label} · ${count ?? '?'}',
            style: theme.textTheme.titleSmall
                ?.copyWith(color: color, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// Eine Datei in der Liste: Pfad · alt (Größe + Datum) · neu (Größe + Datum).
class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry, required this.onTap});

  final DiffEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = _changeColor(theme, entry.change);
    final muted = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return InkWell(
      key: Key('change-entry-${entry.path}'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
        child: Row(
          children: <Widget>[
            Icon(_changeIcon(entry.change), size: 18, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    entry.path,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'alt: ${_sideText(entry.oldSizeBytes, entry.oldModifiedAt)}',
                    key: Key('change-old-${entry.path}'),
                    style: muted,
                  ),
                  Text(
                    'neu: ${_sideText(entry.newSizeBytes, entry.newModifiedAt)}',
                    key: Key('change-new-${entry.path}'),
                    style: muted,
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: theme.colorScheme.outline),
          ],
        ),
      ),
    );
  }
}

/// Symbol der Änderungsart.
IconData _changeIcon(ChangeKind kind) => switch (kind) {
      ChangeKind.added => Icons.add_circle_outline,
      ChangeKind.changed => Icons.edit_outlined,
      ChangeKind.deleted => Icons.delete_outline,
    };

/// Farbe der Änderungsart (dark-fähig über `status_colors.dart`).
Color _changeColor(ThemeData theme, ChangeKind kind) => switch (kind) {
      ChangeKind.added => addedColor(theme),
      ChangeKind.changed => warningColor(theme),
      ChangeKind.deleted => removedColor(theme),
    };

/// „812 B · 20.12.2026 09:14"; fehlt beides (z. B. bei „neu"), steht „—".
String _sideText(int? bytes, DateTime? at) {
  if (bytes == null && at == null) {
    return '—';
  }
  return '${formatBytes(bytes)} · ${formatTimestamp(at)}';
}

/// Dialog „Datei-Vergleich": lädt den Vergleich **erst beim Öffnen** – für
/// Textdateien Zeilen alt → neu mit Kontext, sonst nur Größe und Datum.
class _FileDiffDialog extends StatefulWidget {
  const _FileDiffDialog({required this.entry, required this.source});

  final DiffEntry entry;
  final DiffFileSource source;

  @override
  State<_FileDiffDialog> createState() => _FileDiffDialogState();
}

class _FileDiffDialogState extends State<_FileDiffDialog> {
  bool _loading = true;
  String? _error;
  DiffFile? _file;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final file = await widget.source.loadFile(widget.entry.path);
      if (!mounted) {
        return;
      }
      setState(() {
        _file = file;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      key: const Key('change-detail-dialog'),
      title: Row(
        children: <Widget>[
          Icon(
            _changeIcon(widget.entry.change),
            color: _changeColor(theme, widget.entry.change),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              widget.entry.path,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 760,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 520),
          child: _buildContent(theme),
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('change-detail-close'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Schließen'),
        ),
      ],
    );
  }

  Widget _buildContent(ThemeData theme) {
    if (_loading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: CircularProgressIndicator(key: Key('change-detail-loading')),
        ),
      );
    }
    if (_error != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            'Vergleich konnte nicht geladen werden',
            key: const Key('change-detail-error'),
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          Text(
            _error!,
            style: theme.textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const Key('change-detail-retry'),
            onPressed: _load,
            icon: const Icon(Icons.refresh),
            label: const Text('Erneut versuchen'),
          ),
        ],
      );
    }

    final file = _file;
    if (file == null) {
      return Text(
        'Vergleich nicht verfügbar – für diese Datei liegt kein Vergleich vor.',
        key: const Key('change-detail-missing'),
        style: theme.textTheme.bodyMedium,
      );
    }

    if (file.mode == DiffFileMode.binary) {
      return Column(
        key: const Key('change-detail-binary'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(_summaryText(file), style: theme.textTheme.bodySmall),
          const SizedBox(height: 12),
          Text(
            'Kein Textvergleich – Binärdatei',
            style: theme.textTheme.bodyMedium,
          ),
        ],
      );
    }

    if (file.lines.isEmpty) {
      return Text(
        'Kein Textvergleich – keine Zeilen vorhanden.',
        key: const Key('change-detail-no-lines'),
        style: theme.textTheme.bodyMedium,
      );
    }

    return Column(
      key: const Key('change-detail-text'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(_summaryText(file), style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (var index = 0; index < file.lines.length; index++)
                  _diffLine(theme, index, file.lines[index]),
              ],
            ),
          ),
        ),
        if (file.truncated) ...<Widget>[
          const SizedBox(height: 8),
          Text(
            'Gekürzt – höchstens 200 Zeilen',
            key: const Key('change-detail-truncated'),
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
    );
  }

  /// Eine Zeile des Vergleichs: alte/neue Zeilennummer, `-`/`+`, Text.
  Widget _diffLine(ThemeData theme, int index, DiffLine line) {
    final background = switch (line.op) {
      DiffLineOp.removed => removedColor(theme).withValues(alpha: 0.14),
      DiffLineOp.added => addedColor(theme).withValues(alpha: 0.14),
      DiffLineOp.context => null,
    };
    final foreground = switch (line.op) {
      DiffLineOp.removed => removedColor(theme),
      DiffLineOp.added => addedColor(theme),
      DiffLineOp.context => theme.colorScheme.onSurface,
    };
    final numberStyle = _monoStyle.copyWith(color: theme.colorScheme.outline);
    return Container(
      key: Key('change-detail-line-$index'),
      color: background,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 34,
            child: Text(line.oldLine?.toString() ?? '', style: numberStyle),
          ),
          SizedBox(
            width: 34,
            child: Text(line.newLine?.toString() ?? '', style: numberStyle),
          ),
          SizedBox(
            width: 16,
            child: Text(
              line.op.wire,
              style: _monoStyle.copyWith(
                color: foreground,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: Text(
              line.text.isEmpty ? ' ' : line.text,
              style: _monoStyle.copyWith(color: foreground),
            ),
          ),
        ],
      ),
    );
  }

  /// „alt: 812 B · 20.12.2026 09:14  →  neu: 918 B · 23.12.2026 21:05".
  String _summaryText(DiffFile file) {
    final oldText = _sideText(file.oldSizeBytes, file.oldModifiedAt);
    final newText = _sideText(file.newSizeBytes, file.newModifiedAt);
    return 'alt: $oldText  →  neu: $newText';
  }
}

class _ChangesErrorView extends StatelessWidget {
  const _ChangesErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      key: const Key('changes-error'),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.error_outline, size: 48, color: theme.colorScheme.error),
            const SizedBox(height: 12),
            Text(
              'Änderungen konnten nicht geladen werden',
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
              key: const Key('changes-retry'),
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

class _ChangesEmptyView extends StatelessWidget {
  const _ChangesEmptyView();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      key: const Key('changes-empty'),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.difference_outlined,
              size: 48,
              color: theme.colorScheme.outline,
            ),
            const SizedBox(height: 12),
            Text(
              'Noch keine Änderungen',
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Sobald es zwei Stände einer Quelle gibt, steht hier, was neu, '
              'geändert oder gelöscht ist. Mock-Daten: '
              'app/assets/mock/diffs.json',
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

