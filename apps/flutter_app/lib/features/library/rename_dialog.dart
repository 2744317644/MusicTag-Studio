import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/library_repository.dart';
import '../../src/rust/api.dart' as rust;

const renameTemplatePresets = <String, String>{
  'Artist / Album / Track': '%artist%/%album%/%track2% - %title%',
  'Artist - Title': '%artist% - %title%',
  'Track - Title': '%track2% - %title%',
  'Album / Title': '%album%/%title%',
};

/// Opens the template rename planner. Returns true when at least one file was
/// renamed, so callers can refresh their lists.
Future<bool> showRenameDialog(
  BuildContext context, {
  required List<rust.SongRow> songs,
}) async {
  final changed = await showDialog<bool>(
    context: context,
    builder: (_) => RenameDialog(songs: songs),
  );
  return changed ?? false;
}

class RenameDialog extends ConsumerStatefulWidget {
  const RenameDialog({super.key, required this.songs});

  final List<rust.SongRow> songs;

  @override
  ConsumerState<RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends ConsumerState<RenameDialog> {
  final TextEditingController _template = TextEditingController(
    text: renameTemplatePresets.values.first,
  );
  rust.RenamePlan? _plan;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _template.dispose();
    super.dispose();
  }

  Future<void> _preview() async {
    final template = _template.text.trim();
    if (template.isEmpty) {
      setState(() => _error = 'Enter a filename template.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _plan = null;
    });
    try {
      final repository = await ref.read(libraryRepositoryProvider.future);
      final plan = await repository.planRenames(
        fileIds: widget.songs.map((song) => song.id).toList(),
        template: template,
      );
      if (!mounted) return;
      setState(() => _plan = plan);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _apply() async {
    final plan = _plan;
    if (plan == null || plan.ready == 0) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Rename ${plan.ready} file(s)?'),
        content: const Text(
          'Files are moved one by one. The library database is updated in the '
          'same transaction, and every rename is recorded so it can be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Rename'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repository = await ref.read(libraryRepositoryProvider.future);
      final report = await repository.applyRenames(
        fileIds: widget.songs.map((song) => song.id).toList(),
        template: _template.text.trim(),
      );
      if (!mounted) return;
      ref.read(libraryRevisionProvider.notifier).bump();
      await showDialog<void>(
        context: context,
        builder: (_) => _RenameReportDialog(report: report),
      );
      if (mounted && report.renamed > 0) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.drive_file_rename_outline_rounded),
          const SizedBox(width: 10),
          const Expanded(child: Text('Rename files from tags')),
          TextButton.icon(
            onPressed: _busy ? null : _openHistory,
            icon: const Icon(Icons.history_rounded, size: 18),
            label: const Text('History'),
          ),
        ],
      ),
      content: SizedBox(
        width: 860,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Templates use %title%, %artist%, %album%, %track2%, %year% and '
                'other tag tokens. Unknown tokens are rejected before anything '
                'moves.',
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final entry in renameTemplatePresets.entries)
                    ActionChip(
                      label: Text(entry.key),
                      onPressed: _busy
                          ? null
                          : () => setState(() => _template.text = entry.value),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _template,
                decoration: const InputDecoration(
                  labelText: 'Filename template',
                  hintText: '%artist%/%album%/%track2% - %title%',
                  border: OutlineInputBorder(),
                ),
                onSubmitted: (_) => _preview(),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 12),
              if (plan == null)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Text(
                    'Preview first. Nothing is moved until you press Rename.',
                    textAlign: TextAlign.center,
                  ),
                )
              else ...[
                Wrap(
                  spacing: 16,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${plan.ready} ready · ${plan.unchanged} unchanged · '
                      '${plan.conflicts} conflicts · ${plan.errors} errors',
                    ),
                    Text(
                      'Target: ${plan.targetRoot}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 320,
                  child: ListView.separated(
                    itemCount: plan.items.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final item = plan.items[index];
                      return ListTile(
                        dense: true,
                        leading: _statusIcon(context, item.status),
                        title: Text(
                          item.sourcePath,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          item.status == 'error'
                              ? (item.error ?? item.targetPath)
                              : item.targetPath,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Text(item.status),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        OutlinedButton(
          onPressed: _busy ? null : _preview,
          child: const Text('Preview'),
        ),
        FilledButton(
          onPressed: _busy || plan == null || plan.ready == 0 ? null : _apply,
          child: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Rename'),
        ),
      ],
    );
  }

  Widget _statusIcon(BuildContext context, String status) {
    final scheme = Theme.of(context).colorScheme;
    return switch (status) {
      'ready' => Icon(Icons.check_circle_outline, color: scheme.primary),
      'unchanged' => Icon(Icons.remove_circle_outline, color: scheme.outline),
      'conflict' => Icon(Icons.warning_amber_rounded, color: scheme.error),
      _ => Icon(Icons.error_outline, color: scheme.error),
    };
  }

  Future<void> _openHistory() async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => const RenameHistoryDialog(),
    );
    if (changed == true && mounted) {
      ref.read(libraryRevisionProvider.notifier).bump();
    }
  }
}

class _RenameReportDialog extends StatelessWidget {
  const _RenameReportDialog({required this.report});

  final rust.RenameReport report;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        report.renamed > 0 ? 'Rename complete' : 'Nothing was renamed',
      ),
      content: SizedBox(
        width: 620,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${report.renamed} renamed · ${report.unchanged} unchanged · '
              '${report.failed} failed',
            ),
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 300),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final item in report.items)
                    ListTile(
                      dense: true,
                      leading: Icon(
                        item.success
                            ? Icons.check_circle_outline
                            : Icons.error_outline,
                        color: item.success
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.error,
                      ),
                      title: Text(
                        item.targetPath,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: item.success
                          ? null
                          : Text(item.error ?? 'Rename failed'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

class RenameHistoryDialog extends ConsumerStatefulWidget {
  const RenameHistoryDialog({super.key});

  @override
  ConsumerState<RenameHistoryDialog> createState() =>
      _RenameHistoryDialogState();
}

class _RenameHistoryDialogState extends ConsumerState<RenameHistoryDialog> {
  List<rust.RenameHistoryEntry>? _entries;
  bool _busy = false;
  String? _error;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final repository = await ref.read(libraryRepositoryProvider.future);
      final entries = repository.renameHistory(limit: 100);
      if (mounted) setState(() => _entries = entries);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  Future<void> _undo(rust.RenameHistoryEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Undo this rename?'),
        content: Text(
          '${entry.newPath}\n\nwill move back to\n\n${entry.oldPath}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Undo'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final repository = await ref.read(libraryRepositoryProvider.future);
      await repository.undoRename(entry.id);
      _changed = true;
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Rename undone.')));
      }
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final entries = _entries;
    return AlertDialog(
      title: const Text('Rename history'),
      content: SizedBox(
        width: 760,
        child: SizedBox(
          height: 380,
          child: entries == null
              ? const Center(child: CircularProgressIndicator())
              : entries.isEmpty
              ? const Center(child: Text('No renames recorded yet.'))
              : ListView.separated(
                  itemCount: entries.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    final date = DateTime.fromMillisecondsSinceEpoch(
                      entry.createdAt.toInt() * 1000,
                    );
                    return ListTile(
                      dense: true,
                      title: Text(
                        entry.newPath,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${entry.status} · ${date.toLocal()}\n${entry.oldPath}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: entry.status == 'active'
                          ? TextButton(
                              onPressed: _busy ? null : () => _undo(entry),
                              child: const Text('Undo'),
                            )
                          : const Text('undone'),
                    );
                  },
                ),
        ),
      ),
      actions: [
        if (_error != null)
          Flexible(
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_changed),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
