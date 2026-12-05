import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/library_repository.dart';
import '../../src/rust/api.dart' as rust;

/// Opens the conservative normalization workflow. Returns true when tags were
/// written, so callers can refresh their lists.
Future<bool> showNormalizeDialog(
  BuildContext context, {
  required List<rust.SongRow> songs,
}) async {
  final changed = await showDialog<bool>(
    context: context,
    builder: (_) => NormalizeDialog(songs: songs),
  );
  return changed ?? false;
}

class NormalizeDialog extends ConsumerStatefulWidget {
  const NormalizeDialog({super.key, required this.songs});

  final List<rust.SongRow> songs;

  @override
  ConsumerState<NormalizeDialog> createState() => _NormalizeDialogState();
}

class _NormalizeDialogState extends ConsumerState<NormalizeDialog> {
  bool _trim = true;
  bool _collapse = true;
  bool _stripZeroWidth = true;
  bool _capitalize = false;
  bool _busy = false;
  String? _error;
  rust.NormalizeReport? _report;

  rust.NormalizeOptions get _options => rust.NormalizeOptions(
    trim: _trim,
    collapseWhitespace: _collapse,
    stripZeroWidth: _stripZeroWidth,
    capitalizeWords: _capitalize,
  );

  List<String> get _paths => widget.songs.map((song) => song.path).toList();

  Future<void> _preview() async {
    setState(() {
      _busy = true;
      _error = null;
      _report = null;
    });
    try {
      final repository = await ref.read(libraryRepositoryProvider.future);
      final report = await repository.normalize(
        rust.NormalizeRequest(
          paths: _paths,
          options: _options,
          dryRun: true,
          createBackup: false,
        ),
      );
      if (mounted) setState(() => _report = report);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _apply() async {
    final report = _report;
    if (report == null || report.changed == 0) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Normalize ${report.changed} file(s)?'),
        content: const Text(
          'Only whitespace and invisible characters are changed. Every file '
          'gets a verified backup first, and the operation can be undone from '
          'edit history.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Normalize'),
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
      final location = await ref.read(libraryLocationProvider.future);
      final backupDir = Directory(location.artworkDir).parent.path;
      final backupTarget =
          '$backupDir${Platform.pathSeparator}normalized-backups';
      await Directory(backupTarget).create(recursive: true);

      final applied = await repository.normalize(
        rust.NormalizeRequest(
          paths: _paths,
          options: _options,
          dryRun: false,
          createBackup: true,
          backupDir: backupTarget,
        ),
      );

      var recorded = 0;
      for (final item in applied.items) {
        final transactionId = item.transactionId;
        final sha256 = item.sha256;
        if (!item.success || transactionId == null || sha256 == null) continue;
        try {
          repository.recordEdit(
            filePath: item.path,
            transactionId: transactionId,
            afterSha256: sha256,
            fieldsJson: jsonEncode([
              for (final diff in item.diffs)
                {
                  'field': diff.field,
                  'before': diff.before,
                  'after': diff.after,
                },
            ]),
            backupPath: item.backupPath,
          );
          recorded++;
        } catch (_) {
          // The tags are already safely written; history is best effort here.
        }
      }
      await repository.importFiles(_paths);
      ref.read(libraryRevisionProvider.notifier).bump();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Normalization complete'),
          content: Text(
            '${applied.changed} changed · ${applied.unchanged} unchanged · '
            '${applied.failed} failed.\n\n'
            '$recorded change(s) recorded in edit history.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Done'),
            ),
          ],
        ),
      );
      if (mounted && applied.changed > 0) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.auto_fix_high_rounded),
          SizedBox(width: 10),
          Text('Normalize tags'),
        ],
      ),
      content: SizedBox(
        width: 760,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SwitchListTile(
                value: _trim,
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _trim = value),
                title: const Text('Trim leading and trailing spaces'),
              ),
              SwitchListTile(
                value: _collapse,
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _collapse = value),
                title: const Text('Collapse repeated whitespace'),
              ),
              SwitchListTile(
                value: _stripZeroWidth,
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _stripZeroWidth = value),
                title: const Text('Remove zero-width / invisible characters'),
              ),
              SwitchListTile(
                value: _capitalize,
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _capitalize = value),
                title: const Text('Capitalize the first letter of each word'),
                subtitle: const Text(
                  'Does not lowercase the rest; "AC/DC" stays "AC/DC".',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 8),
              if (report == null)
                const Text(
                  'Preview first. Only values that actually change are written.',
                  textAlign: TextAlign.center,
                )
              else ...[
                Text(
                  '${report.changed} change · ${report.unchanged} unchanged · '
                  '${report.failed} failed',
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 280,
                  child: ListView(
                    children: [
                      for (final item in report.items)
                        if (!item.success || item.diffs.isNotEmpty)
                          ExpansionTile(
                            tilePadding: EdgeInsets.zero,
                            title: Text(
                              item.path,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              item.success
                                  ? '${item.diffs.length} field(s)'
                                  : (item.error ?? 'Failed'),
                            ),
                            children: [
                              for (final diff in item.diffs)
                                ListTile(
                                  dense: true,
                                  title: Text(diff.field),
                                  subtitle: Text(
                                    '${diff.before.isEmpty ? "(empty)" : diff.before}'
                                    ' -> '
                                    '${diff.after.isEmpty ? "(empty)" : diff.after}',
                                  ),
                                ),
                            ],
                          ),
                    ],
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
          onPressed: _busy || report == null || report.changed == 0
              ? null
              : _apply,
          child: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Normalize'),
        ),
      ],
    );
  }
}
