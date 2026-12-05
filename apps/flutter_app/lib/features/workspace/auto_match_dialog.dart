import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/engine/core_engine.dart';
import '../../data/library_repository.dart';
import '../../data/online/online_metadata.dart';
import '../../data/online/online_providers.dart';
import '../../data/online/online_settings.dart';
import '../../l10n/app_localizations.dart';
import '../../src/rust/api.dart' as rust;

Future<void> showAutoMatchDialog(
  BuildContext context, {
  required List<rust.SongRow> songs,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => AutoMatchDialog(songs: songs),
  );
}

class AutoMatchDialog extends ConsumerStatefulWidget {
  const AutoMatchDialog({super.key, required this.songs});

  final List<rust.SongRow> songs;

  @override
  ConsumerState<AutoMatchDialog> createState() => _AutoMatchDialogState();
}

class _AutoMatchRow {
  _AutoMatchRow(this.song);

  final rust.SongRow song;
  List<OnlineTrackCandidate> candidates = const <OnlineTrackCandidate>[];
  OnlineTrackCandidate? selected;
  String? error;
  bool checking = true;

  String get title => song.title?.trim().isNotEmpty == true
      ? song.title!
      : _stem(song.fileName);
}

String _stem(String fileName) {
  final dot = fileName.lastIndexOf('.');
  return dot > 0 ? fileName.substring(0, dot) : fileName;
}

class _AutoMatchDialogState extends ConsumerState<AutoMatchDialog> {
  final _rows = <_AutoMatchRow>[];
  bool _searching = true;
  bool _applying = false;
  bool _disabled = false;
  int _progress = 0;

  @override
  void initState() {
    super.initState();
    _rows.addAll(widget.songs.map(_AutoMatchRow.new));
    WidgetsBinding.instance.addPostFrameCallback((_) => _searchAll());
  }

  Future<void> _searchAll() async {
    final settings = ref.read(onlineSettingsProvider);
    if (!settings.musicBrainzEnabled) {
      setState(() {
        _disabled = true;
        _searching = false;
      });
      return;
    }
    try {
      final service = await ref.read(onlineMetadataServiceProvider.future);
      for (final row in _rows) {
        if (!mounted) return;
        try {
          final result = await service.searchTracks(
            title: row.title,
            artist: row.song.artist,
            album: row.song.album,
          );
          row.candidates = result.tracks;
          row.selected = result.tracks.isEmpty ? null : result.tracks.first;
        } catch (error) {
          row.error = '$error';
        } finally {
          row.checking = false;
          if (mounted) {
            setState(() => _progress++);
          }
        }
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _disabled = true;
          _searching = false;
        });
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  int get _selectedCount => _rows.where((row) => row.selected != null).length;
  int get _checkedCount => _rows
      .where((row) => row.selected != null && row.checking == false)
      .length;

  Future<void> _pickCandidate(_AutoMatchRow row) async {
    final selected = await showDialog<OnlineTrackCandidate>(
      context: context,
      builder: (context) => _CandidatePicker(row: row),
    );
    if (selected != null) setState(() => row.selected = selected);
  }

  Future<void> _apply() async {
    final targets = _rows.where((row) => row.selected != null).toList();
    if (targets.isEmpty) return;
    setState(() => _applying = true);
    final location = await ref.read(libraryLocationProvider.future);
    final engine = ref.read(coreEngineProvider);
    var written = 0;
    final failures = <String>[];
    for (final row in targets) {
      final candidate = row.selected!;
      try {
        final updates = <rust.TagFieldValue>[
          rust.TagFieldValue(field: 'title', values: <String>[candidate.title]),
          if (candidate.artist.isNotEmpty)
            rust.TagFieldValue(
              field: 'artist',
              values: <String>[candidate.artist],
            ),
          if (candidate.album != null && candidate.album!.isNotEmpty)
            rust.TagFieldValue(
              field: 'album',
              values: <String>[candidate.album!],
            ),
          if (candidate.year != null)
            rust.TagFieldValue(
              field: 'year',
              values: <String>['${candidate.year}'],
            ),
        ];
        final result = await engine.saveTagEdit(
          rust.TagEditRequest(
            path: row.song.path,
            updates: updates,
            artwork: const <rust.ArtworkEdit>[],
            createBackup: true,
            backupDir: location.backupDir,
          ),
        );
        if (result.verified) {
          written++;
        } else {
          failures.add(row.song.fileName);
        }
      } catch (error) {
        failures.add('${row.song.fileName}: $error');
      }
    }
    if (!mounted) return;
    setState(() => _applying = false);
    ref.read(libraryRevisionProvider.notifier).bump();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.trArgs(
            '{written} track(s) updated, {failed} failed.',
            <String, Object>{'written': written, 'failed': failures.length},
          ),
        ),
      ),
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Row(
        children: <Widget>[
          const Icon(Icons.auto_fix_high_rounded),
          const SizedBox(width: 10),
          Expanded(child: Text(l10n.tr('Auto-match tags'))),
          Text(
            l10n.trArgs('{count} selected', <String, Object>{
              'count': widget.songs.length,
            }),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
      content: SizedBox(
        width: 900,
        height: 560,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (_disabled)
              _Notice(
                icon: Icons.cloud_off_outlined,
                message: l10n.tr(
                  'MusicBrainz is disabled. Enable it in Settings → Online metadata before auto-matching.',
                ),
              )
            else if (_searching)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    l10n.trArgs(
                      'Searching MusicBrainz... {done}/{total}',
                      <String, Object>{
                        'done': _progress,
                        'total': _rows.length,
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: _rows.isEmpty ? null : _progress / _rows.length,
                  ),
                ],
              )
            else
              Text(
                l10n.trArgs(
                  'Review the matches. {matched} of {total} tracks have a candidate.',
                  <String, Object>{
                    'matched': _selectedCount,
                    'total': _rows.length,
                  },
                ),
              ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView.separated(
                itemCount: _rows.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final row = _rows[index];
                  return ListTile(
                    dense: true,
                    selected: row.selected != null,
                    leading: Checkbox(
                      value: row.selected != null,
                      onChanged: _searching
                          ? null
                          : (value) => setState(() {
                              row.selected = value == true
                                  ? (row.candidates.isEmpty
                                        ? null
                                        : row.candidates.first)
                                  : null;
                            }),
                    ),
                    title: Text(
                      row.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      row.error ??
                          (row.selected == null
                              ? l10n.tr('No candidate')
                              : '${row.selected!.artist} · ${row.selected!.album ?? ''}'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (row.selected != null)
                          Chip(
                            visualDensity: VisualDensity.compact,
                            label: Text('${row.selected!.score}'),
                          ),
                        IconButton(
                          tooltip: l10n.tr('Choose match'),
                          onPressed: row.candidates.isEmpty || _searching
                              ? null
                              : () => _pickCandidate(row),
                          icon: const Icon(Icons.list_alt_rounded),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _applying ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.tr('Cancel')),
        ),
        FilledButton.icon(
          onPressed: _applying || _searching || _checkedCount == 0
              ? null
              : _apply,
          icon: _applying
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save_rounded),
          label: Text(
            l10n.trArgs('Apply {count}', <String, Object>{
              'count': _checkedCount,
            }),
          ),
        ),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Theme.of(context).colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: <Widget>[
            Icon(icon),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
  }
}

class _CandidatePicker extends StatelessWidget {
  const _CandidatePicker({required this.row});

  final _AutoMatchRow row;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(row.title),
      content: SizedBox(
        width: 680,
        height: 420,
        child: ListView.builder(
          itemCount: row.candidates.length,
          itemBuilder: (context, index) {
            final candidate = row.candidates[index];
            return ListTile(
              selected: candidate == row.selected,
              title: Text(candidate.title),
              subtitle: Text(
                '${candidate.artist} · ${candidate.album ?? ''} · ${candidate.score}',
              ),
              onTap: () => Navigator.of(context).pop(candidate),
            );
          },
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.tr('Cancel')),
        ),
      ],
    );
  }
}
