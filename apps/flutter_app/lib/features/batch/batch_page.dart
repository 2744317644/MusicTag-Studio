import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/library_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../src/rust/api.dart' as rust;
import '../library/cover_actions.dart';
import '../library/normalize_dialog.dart';
import '../library/rename_dialog.dart';
import '../library/song_list.dart';
import '../shared/page_header.dart';

class _BatchField {
  const _BatchField(
    this.key,
    this.label, {
    this.numeric = false,
    this.multiValue = false,
  });

  final String key;
  final String label;
  final bool numeric;
  final bool multiValue;
}

const _batchFields = <_BatchField>[
  _BatchField('title', 'Title'),
  _BatchField('artist', 'Artist', multiValue: true),
  _BatchField('album', 'Album'),
  _BatchField('album_artist', 'Album artist'),
  _BatchField('genre', 'Genre', multiValue: true),
  _BatchField('year', 'Year', numeric: true),
  _BatchField('track_number', 'Track number', numeric: true),
  _BatchField('track_total', 'Track total', numeric: true),
  _BatchField('disc_number', 'Disc number', numeric: true),
  _BatchField('disc_total', 'Disc total', numeric: true),
  _BatchField('composer', 'Composer', multiValue: true),
  _BatchField('comment', 'Comment'),
  _BatchField('bpm', 'BPM', numeric: true),
  _BatchField('isrc', 'ISRC'),
];

const _batchQuery = SongsQuery(sort: 'artist', limit: 500);

class BatchPage extends ConsumerStatefulWidget {
  const BatchPage({super.key});

  @override
  ConsumerState<BatchPage> createState() => _BatchPageState();
}

class _BatchPageState extends ConsumerState<BatchPage> {
  final Set<int> _selected = {};
  final Set<String> _enabled = {};
  final Map<String, TextEditingController> _controllers = {};
  bool _working = false;
  String _progress = '';

  @override
  void initState() {
    super.initState();
    for (final field in _batchFields) {
      _controllers[field.key] = TextEditingController();
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  List<rust.TagFieldValue> _updates() {
    final updates = <rust.TagFieldValue>[];
    for (final field in _batchFields) {
      if (!_enabled.contains(field.key)) continue;
      final text = (_controllers[field.key]?.text ?? '').trim();
      final values = field.multiValue
          ? text
                .split(';')
                .map((value) => value.trim())
                .where((value) => value.isNotEmpty)
                .toList()
          : (text.isEmpty ? <String>[] : <String>[text]);
      updates.add(rust.TagFieldValue(field: field.key, values: values));
    }
    return updates;
  }

  String? _validate(List<rust.TagFieldValue> updates) {
    if (_selected.isEmpty) return context.tr('Select at least one track.');
    if (updates.isEmpty) {
      return context.tr('Choose at least one field to change.');
    }
    for (final field in _batchFields) {
      if (!_enabled.contains(field.key) || !field.numeric) continue;
      final text = (_controllers[field.key]?.text ?? '').trim();
      if (text.isNotEmpty && int.tryParse(text) == null) {
        return context.trArgs('{field} must be a number.', {
          'field': context.tr(field.label),
        });
      }
    }
    return null;
  }

  Future<void> _run({required bool dryRun}) async {
    final updates = _updates();
    final error = _validate(updates);
    if (error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    if (!dryRun) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            context.trArgs('Apply to {count} tracks?', {
              'count': _selected.length,
            }),
          ),
          content: Text(
            context.tr(
              'Only these fields will be written. Every file gets an '
              'independent verified transaction and a backup.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.tr('Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.tr('Apply')),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    setState(() {
      _working = true;
      _progress = dryRun
          ? context.tr('Previewing changes…')
          : context.tr('Writing tags safely…');
    });
    try {
      final repository = await ref.read(libraryRepositoryProvider.future);
      final location = await ref.read(libraryLocationProvider.future);
      final available =
          ref.read(songsProvider(_batchQuery)).value?.items ??
          const <rust.SongRow>[];
      final report = await repository.batchEdit(
        rust.BatchEditRequest(
          paths: _selected
              .map(
                (id) =>
                    available.where((song) => song.id == id).firstOrNull?.path,
              )
              .whereType<String>()
              .toList(),
          updates: updates,
          artwork: const [],
          createBackup: !dryRun,
          backupDir: dryRun ? null : location.backupDir,
          dryRun: dryRun,
        ),
      );

      if (!dryRun) {
        for (final item in report.items.where((item) => item.success)) {
          try {
            repository.recordEdit(
              filePath: item.path,
              transactionId: item.transactionId!,
              afterSha256: item.sha256!,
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
          } catch (_) {
            // A successful write must not be turned into a failure by history.
          }
        }
        final succeeded = report.items
            .where((item) => item.success)
            .map((item) => item.path)
            .toList();
        if (succeeded.isNotEmpty) {
          await repository.importFiles(succeeded);
          ref.read(libraryRevisionProvider.notifier).bump();
        }
      }

      if (!mounted) return;
      setState(() {
        _working = false;
        _progress = '';
      });
      await showDialog<void>(
        context: context,
        builder: (context) => _BatchReportDialog(report: report),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(
        SnackBar(
          content: Text(
            context.trArgs('Batch operation failed: {error}', {
              'error': '$error',
            }),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _working = false;
          _progress = '';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final songs = ref.watch(songsProvider(_batchQuery));
    final available = songs.value?.items ?? const <rust.SongRow>[];
    _selected.removeWhere(
      (id) => available.isNotEmpty && !available.any((song) => song.id == id),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          eyebrow: context.tr('Tools'),
          title: context.tr('Batch Edit'),
          subtitle: context.tr(
            'Change many files at once without touching fields you did not select.',
          ),
          actions: [
            OutlinedButton.icon(
              onPressed: _working ? null : () => _run(dryRun: true),
              icon: const Icon(Icons.visibility_outlined),
              label: Text(context.tr('Preview')),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: _working ? null : () => _run(dryRun: false),
              icon: const Icon(Icons.playlist_add_check),
              label: Text(context.tr('Apply')),
            ),
          ],
        ),
        if (_working)
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(borderRadius: BorderRadius.circular(8)),
                const SizedBox(height: 6),
                Text(_progress, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _StepCard(
                  step: '01',
                  title: context.tr('Select tracks'),
                  subtitle: context.trArgs(
                    '{selected} of {total} tracks selected · up to 500 shown',
                    {'selected': _selected.length, 'total': available.length},
                  ),
                  trailing: Wrap(
                    spacing: 8,
                    children: [
                      TextButton(
                        onPressed: available.isEmpty
                            ? null
                            : () => setState(
                                () => _selected.addAll(
                                  available.map((song) => song.id),
                                ),
                              ),
                        child: Text(context.tr('Select all')),
                      ),
                      TextButton(
                        onPressed: _selected.isEmpty
                            ? null
                            : () => setState(_selected.clear),
                        child: Text(context.tr('Clear')),
                      ),
                    ],
                  ),
                  child: SizedBox(
                    height: 280,
                    child: songs.when(
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                      error: (error, _) => Center(
                        child: Text(
                          context.trArgs('Could not load tracks: {error}', {
                            'error': error,
                          }),
                        ),
                      ),
                      data: (page) {
                        if (page.items.isEmpty) {
                          return Center(
                            child: Text(
                              context.tr('Import music before batch editing.'),
                            ),
                          );
                        }
                        return ListView.builder(
                          itemCount: page.items.length,
                          itemBuilder: (context, index) {
                            final song = page.items[index];
                            return CheckboxListTile(
                              dense: true,
                              value: _selected.contains(song.id),
                              onChanged: (value) {
                                setState(() {
                                  if (value ?? false) {
                                    _selected.add(song.id);
                                  } else {
                                    _selected.remove(song.id);
                                  }
                                });
                              },
                              title: Text(
                                songDisplayTitle(song),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                [
                                  song.artist,
                                  song.album,
                                  song.formatId.toUpperCase(),
                                ].whereType<String>().join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                _BatchToolsBar(
                  enabled: _selected.isNotEmpty,
                  onRename: () => showRenameDialog(
                    context,
                    songs: available
                        .where((song) => _selected.contains(song.id))
                        .toList(),
                  ),
                  onNormalize: () => showNormalizeDialog(
                    context,
                    songs: available
                        .where((song) => _selected.contains(song.id))
                        .toList(),
                  ),
                  onCover: () => applyFrontCover(
                    context,
                    ref,
                    available
                        .where((song) => _selected.contains(song.id))
                        .toList(),
                  ),
                ),
                const SizedBox(height: 16),
                _StepCard(
                  step: '02',
                  title: context.tr('Choose fields'),
                  subtitle: context.tr(
                    'Only checked fields are sent. Leave a checked field empty to clear it.',
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 760 ? 2 : 1;
                      final width =
                          (constraints.maxWidth - (columns - 1) * 12) / columns;
                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          for (final field in _batchFields)
                            SizedBox(
                              width: width,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Checkbox(
                                    value: _enabled.contains(field.key),
                                    onChanged: (value) {
                                      setState(() {
                                        if (value ?? false) {
                                          _enabled.add(field.key);
                                        } else {
                                          _enabled.remove(field.key);
                                        }
                                      });
                                    },
                                  ),
                                  Expanded(
                                    child: TextField(
                                      controller: _controllers[field.key],
                                      enabled: _enabled.contains(field.key),
                                      keyboardType: field.numeric
                                          ? TextInputType.number
                                          : TextInputType.text,
                                      decoration: InputDecoration(
                                        labelText: context.tr(field.label),
                                        hintText: field.multiValue
                                            ? context.tr('Use ; between values')
                                            : null,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),
                _StepCard(
                  step: '03',
                  title: context.tr('Preview, then write'),
                  subtitle: context.tr(
                    'Preview performs a dry run through the Rust previewer and '
                    'changes nothing. Apply writes each file in its own verified '
                    'transaction with a backup, then refreshes the index.',
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.verified_user_outlined,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          context.tr(
                            'Conflicts and per-file failures are reported without '
                            'stopping the remaining tracks. Unselected fields and '
                            'unknown frames are preserved.',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _BatchToolsBar extends StatelessWidget {
  const _BatchToolsBar({
    required this.enabled,
    required this.onRename,
    required this.onNormalize,
    required this.onCover,
  });

  final bool enabled;
  final VoidCallback onRename;
  final VoidCallback onNormalize;
  final VoidCallback onCover;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(
              Icons.build_circle_outlined,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('File name & cleanup tools'),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    context.tr(
                      'Preview before anything moves or changes. Front-cover '
                      'updates keep other artwork types.',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: [
                OutlinedButton.icon(
                  onPressed: enabled ? onRename : null,
                  icon: const Icon(Icons.drive_file_rename_outline, size: 18),
                  label: Text(context.tr('Rename')),
                ),
                OutlinedButton.icon(
                  onPressed: enabled ? onNormalize : null,
                  icon: const Icon(Icons.auto_fix_high, size: 18),
                  label: Text(context.tr('Normalize')),
                ),
                OutlinedButton.icon(
                  onPressed: enabled ? onCover : null,
                  icon: const Icon(Icons.image_outlined, size: 18),
                  label: Text(context.tr('Front cover')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StepCard extends StatelessWidget {
  const _StepCard({
    required this.step,
    required this.title,
    required this.subtitle,
    required this.child,
    this.trailing,
  });

  final String step;
  final String title;
  final String subtitle;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: theme.colorScheme.primaryContainer,
                  child: Text(
                    step,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                ?trailing,
              ],
            ),
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
  }
}

class _BatchReportDialog extends StatelessWidget {
  const _BatchReportDialog({required this.report});

  final rust.BatchEditReport report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(
        context.tr(report.dryRun ? 'Preview complete' : 'Batch edit complete'),
      ),
      content: SizedBox(
        width: 640,
        height: 440,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.trArgs(
                '{succeeded} succeeded · {failed} failed · {requested} requested',
                {
                  'succeeded': report.succeeded,
                  'failed': report.failed,
                  'requested': report.requested,
                },
              ),
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView.separated(
                itemCount: report.items.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final item = report.items[index];
                  return ListTile(
                    dense: true,
                    leading: Icon(
                      item.success ? Icons.check_circle : Icons.error,
                      color: item.success
                          ? theme.colorScheme.primary
                          : theme.colorScheme.error,
                    ),
                    title: Text(
                      item.path.split(RegExp(r'[\\/]')).last,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      item.success
                          ? (item.diffs.isEmpty
                                ? context.tr('No field changes')
                                : item.diffs
                                      .map(
                                        (diff) =>
                                            '${diff.field}: '
                                            '${diff.before.isEmpty ? "—" : diff.before} -> '
                                            '${diff.after.isEmpty ? context.tr("clear") : diff.after}',
                                      )
                                      .join(' · '))
                          : (item.error ?? context.tr('Failed')),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('Close')),
        ),
      ],
    );
  }
}
