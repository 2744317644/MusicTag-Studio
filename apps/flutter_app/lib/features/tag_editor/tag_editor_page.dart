import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/engine/core_engine.dart';
import '../../core/utils/formatters.dart';
import '../../data/library_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../data/online/online_metadata.dart';
import '../../src/rust/api.dart' as rust;
import 'metadata_search_dialog.dart';

class _FieldSpec {
  const _FieldSpec(
    this.key,
    this.label, {
    this.hint,
    this.multiline = false,
    this.numeric = false,
    this.multiValue = false,
  });

  final String key;
  final String label;
  final String? hint;
  final bool multiline;
  final bool numeric;
  final bool multiValue;
}

const _basicFields = <_FieldSpec>[
  _FieldSpec('title', 'Title'),
  _FieldSpec('artist', 'Artist', hint: 'Separate multiple artists with ;'),
  _FieldSpec('album', 'Album'),
  _FieldSpec('album_artist', 'Album artist'),
  _FieldSpec(
    'genre',
    'Genre',
    hint: 'Separate multiple genres with ;',
    multiValue: true,
  ),
  _FieldSpec('year', 'Year', numeric: true),
];

const _numberFields = <_FieldSpec>[
  _FieldSpec('track_number', 'Track number', numeric: true),
  _FieldSpec('track_total', 'Track total', numeric: true),
  _FieldSpec('disc_number', 'Disc number', numeric: true),
  _FieldSpec('disc_total', 'Disc total', numeric: true),
];

const _creditFields = <_FieldSpec>[
  _FieldSpec(
    'composer',
    'Composer',
    hint: 'Separate multiple composers with ;',
    multiValue: true,
  ),
  _FieldSpec('conductor', 'Conductor'),
  _FieldSpec('publisher', 'Publisher'),
  _FieldSpec('copyright', 'Copyright'),
  _FieldSpec('grouping', 'Grouping'),
  _FieldSpec('isrc', 'ISRC'),
  _FieldSpec('bpm', 'BPM', numeric: true),
  _FieldSpec('encoder', 'Encoded by'),
];

const _noteFields = <_FieldSpec>[
  _FieldSpec('comment', 'Comment', multiline: true),
  _FieldSpec('lyrics', 'Lyrics', multiline: true),
];

const _allFields = <_FieldSpec>[
  ..._basicFields,
  ..._numberFields,
  ..._creditFields,
  ..._noteFields,
];

class TagEditorPage extends ConsumerStatefulWidget {
  const TagEditorPage({super.key, required this.fileId, this.embedded = false});

  final int fileId;

  /// Renders the editor without its own scaffold, for the workspace side panel.
  final bool embedded;

  @override
  ConsumerState<TagEditorPage> createState() => _TagEditorPageState();
}

class _TagEditorPageState extends ConsumerState<TagEditorPage> {
  rust.AudioProbe? _probe;
  String? _sha256;
  String? _error;
  bool _loading = true;
  bool _saving = false;
  bool _dirty = false;

  final Map<String, TextEditingController> _controllers = {};
  Map<String, String> _savedValues = {};
  bool _compilation = false;
  bool _savedCompilation = false;
  int _rating = 0;
  int _savedRating = 0;

  final List<Map<String, String>> _undoStack = [];
  final List<Map<String, String>> _redoStack = [];
  bool _restoring = false;

  List<rust.ArtworkInfo> _artworks = const [];
  Uint8List? _coverBytes;
  Uint8List? _pendingCoverBytes;
  bool _removeCover = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repository = await ref.read(libraryRepositoryProvider.future);
      final song = repository.song(widget.fileId);
      if (song == null) {
        throw StateError('This file is no longer in the library.');
      }
      final engine = ref.read(coreEngineProvider);
      final probe = await engine.probe(song.path);
      final snapshot = await engine.inspectFile(song.path);
      if (!mounted) return;
      setState(() {
        _probe = probe;
        _sha256 = snapshot.sha256;
        _artworks = probe.artwork;
        _pendingCoverBytes = null;
        _removeCover = false;
        _loading = false;
      });
      _initializeFields(probe);
      await _loadCover(probe);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  void _initializeFields(rust.AudioProbe probe) {
    _restoring = true;
    for (final spec in _allFields) {
      final controller = _controllers.putIfAbsent(
        spec.key,
        () => TextEditingController(),
      );
      controller.removeListener(_onFieldChanged);
      final text = _probeValue(probe, spec.key) ?? '';
      controller.text = text;
      controller.addListener(_onFieldChanged);
    }
    _savedValues = {
      for (final spec in _allFields)
        spec.key: _probeValue(probe, spec.key) ?? '',
    };
    _compilation = probe.compilation ?? false;
    _savedCompilation = _compilation;
    _rating = probe.rating ?? 0;
    _savedRating = _rating;
    _undoStack.clear();
    _redoStack.clear();
    _dirty = false;
    _restoring = false;
  }

  String? _probeValue(rust.AudioProbe probe, String key) {
    return switch (key) {
      'title' => probe.title,
      'artist' => probe.artist,
      'album' => probe.album,
      'album_artist' => probe.albumArtist,
      'genre' => probe.genre,
      'year' => probe.year?.toString(),
      'track_number' => probe.trackNumber?.toString(),
      'track_total' => probe.trackTotal?.toString(),
      'disc_number' => probe.discNumber?.toString(),
      'disc_total' => probe.discTotal?.toString(),
      'composer' => probe.composer,
      'conductor' => probe.conductor,
      'publisher' => probe.publisher,
      'copyright' => probe.copyright,
      'grouping' => probe.grouping,
      'isrc' => probe.isrc,
      'bpm' => probe.bpm?.toString(),
      'encoder' => probe.encoder,
      'comment' => probe.comment,
      'lyrics' => probe.lyrics,
      _ => null,
    };
  }

  Future<void> _loadCover(rust.AudioProbe probe) async {
    if (probe.artwork.isEmpty) {
      if (mounted) setState(() => _coverBytes = null);
      return;
    }
    try {
      final bytes = await ref
          .read(coreEngineProvider)
          .readArtwork(probe.path, 0);
      if (mounted) setState(() => _coverBytes = bytes);
    } catch (_) {
      if (mounted) setState(() => _coverBytes = null);
    }
  }

  Map<String, String> _currentValues() {
    return {
      for (final spec in _allFields)
        spec.key: _controllers[spec.key]?.text ?? '',
    };
  }

  Future<void> _findMetadata() async {
    final selection = await showDialog<MetadataSelection>(
      context: context,
      builder: (context) => MetadataSearchDialog(
        initialTitle: _controllers['title']?.text ?? '',
        initialArtist: _controllers['artist']?.text ?? '',
        initialAlbum: _controllers['album']?.text ?? '',
      ),
    );
    if (!mounted || selection == null) return;
    _restoring = true;
    _undoStack.add(_currentValues());
    if (_undoStack.length > 100) _undoStack.removeAt(0);
    _redoStack.clear();
    for (final entry in selection.fields.entries) {
      final controller = _controllers[entry.key];
      if (controller == null) continue;
      controller.text = entry.value;
    }
    _restoring = false;
    setState(() {
      if (selection.coverBytes != null) {
        _pendingCoverBytes = selection.coverBytes;
        _removeCover = false;
      }
      _dirty = _hasChanges;
    });
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Staged from MusicBrainz. Review the fields, then press Save.',
        ),
      ),
    );
  }

  bool get _hasChanges {
    if (_pendingCoverBytes != null || _removeCover) return true;
    if (_compilation != _savedCompilation) return true;
    if (_rating != _savedRating) return true;
    final current = _currentValues();
    return current.keys.any(
      (key) => (current[key] ?? '').trim() != (_savedValues[key] ?? '').trim(),
    );
  }

  void _onFieldChanged() {
    if (_restoring) return;
    final snapshot = Map<String, String>.from(_savedValues);
    if (_undoStack.isEmpty ||
        _undoStack.last.toString() != snapshot.toString()) {
      _undoStack.add(snapshot);
      if (_undoStack.length > 100) _undoStack.removeAt(0);
      _redoStack.clear();
    }
    setState(() => _dirty = _hasChanges);
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    final current = _currentValues();
    final previous = _undoStack.removeLast();
    _redoStack.add(current);
    _applyValues(previous);
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    final current = _currentValues();
    final next = _redoStack.removeLast();
    _undoStack.add(current);
    _applyValues(next);
  }

  void _applyValues(Map<String, String> values) {
    _restoring = true;
    for (final entry in values.entries) {
      _controllers[entry.key]?.text = entry.value;
    }
    _restoring = false;
    setState(() => _dirty = _hasChanges);
  }

  List<rust.TagFieldValue> _buildUpdates() {
    final updates = <rust.TagFieldValue>[];
    for (final spec in _allFields) {
      final current = (_controllers[spec.key]?.text ?? '').trim();
      final saved = (_savedValues[spec.key] ?? '').trim();
      if (current == saved) continue;
      final values = spec.multiValue
          ? current
                .split(';')
                .map((value) => value.trim())
                .where((value) => value.isNotEmpty)
                .toList()
          : (current.isEmpty ? <String>[] : <String>[current]);
      updates.add(rust.TagFieldValue(field: spec.key, values: values));
    }
    if (_compilation != _savedCompilation) {
      updates.add(
        rust.TagFieldValue(
          field: 'compilation',
          values: [_compilation ? '1' : '0'],
        ),
      );
    }
    if (_rating != _savedRating) {
      updates.add(rust.TagFieldValue(field: 'rating', values: ['$_rating']));
    }
    return updates;
  }

  List<rust.ArtworkEdit> _buildArtworkEdits() {
    if (_pendingCoverBytes != null) {
      final mime =
          _pendingCoverBytes!.length > 1 &&
              _pendingCoverBytes![0] == 0xFF &&
              _pendingCoverBytes![1] == 0xD8
          ? 'image/jpeg'
          : 'image/png';
      return [
        rust.ArtworkEdit(
          op: _artworks.isEmpty ? 'add' : 'replace',
          index: 0,
          pictureType: 'CoverFront',
          mimeType: mime,
          description: 'Front cover',
          data: _pendingCoverBytes!,
        ),
      ];
    }
    if (_removeCover && _artworks.isNotEmpty) {
      return [
        rust.ArtworkEdit(
          op: 'remove',
          index: 0,
          pictureType: 'CoverFront',
          mimeType: '',
          description: '',
          data: Uint8List(0),
        ),
      ];
    }
    return const [];
  }

  Future<bool> _confirmChanges(
    List<rust.TagFieldValue> updates,
    List<rust.ArtworkEdit> artwork,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('Save these changes?')),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr(
                    'Only the fields below are written. All other tags and unknown frames are preserved.',
                  ),
                ),
                const SizedBox(height: 16),
                for (final update in updates)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      '${context.tr(_labelFor(update.field))}: '
                      '${_savedValues[update.field]?.isEmpty ?? true ? "-" : _savedValues[update.field]}'
                      '  -> ${update.values.isEmpty ? context.tr("clear") : update.values.join("; ")}',
                    ),
                  ),
                if (artwork.isNotEmpty)
                  Text(
                    artwork.first.op == 'remove'
                        ? context.tr('Cover art: remove')
                        : context.trArgs('Cover art: {op}', {
                            'op': artwork.first.op,
                          }),
                  ),
                const SizedBox(height: 12),
                Text(
                  context.tr(
                    'A verified backup is created before the file is replaced.',
                  ),
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('Save changes')),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  String _labelFor(String field) {
    return _allFields
            .where((spec) => spec.key == field)
            .map((spec) => spec.label)
            .firstOrNull ??
        field;
  }

  Future<void> _save() async {
    final probe = _probe;
    if (probe == null || _saving) return;
    final updates = _buildUpdates();
    final artwork = _buildArtworkEdits();
    if (updates.isEmpty && artwork.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('No changes to save.'))),
      );
      return;
    }
    for (final update in updates.where(
      (update) =>
          _allFields.any((spec) => spec.key == update.field && spec.numeric),
    )) {
      final value = update.values.firstOrNull;
      if (value != null && int.tryParse(value) == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.trArgs('{field} must be a number.', {
                'field': context.tr(_labelFor(update.field)),
              }),
            ),
          ),
        );
        return;
      }
    }
    if (!await _confirmChanges(updates, artwork)) return;

    setState(() => _saving = true);
    try {
      final location = await ref.read(libraryLocationProvider.future);
      final repository = await ref.read(libraryRepositoryProvider.future);
      final result = await ref
          .read(coreEngineProvider)
          .saveTagEdit(
            rust.TagEditRequest(
              path: probe.path,
              expectedSha256: _sha256,
              updates: updates,
              artwork: artwork,
              createBackup: true,
              backupDir: location.backupDir,
            ),
          );
      try {
        repository.recordEdit(
          filePath: probe.path,
          transactionId: result.transactionId,
          afterSha256: result.sha256,
          fieldsJson: jsonEncode([
            for (final diff in result.diffs)
              {'field': diff.field, 'before': diff.before, 'after': diff.after},
          ]),
          backupPath: result.backupPath,
        );
      } catch (_) {
        // The write succeeded; history is best-effort in this phase.
      }
      await repository.importFiles([probe.path]);
      ref.read(libraryRevisionProvider.notifier).bump();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Saved and verified · ${result.diffs.length} field'
            '${result.diffs.length == 1 ? "" : "s"} changed',
          ),
        ),
      );
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.trArgs('Save failed: {error}', {'error': '$error'}),
          ),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickCover() async {
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty) return;
    final file = files.first;
    final bytes = await file.readAsBytes();
    if (bytes.length > 12 * 1024 * 1024) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.tr('Cover images must be smaller than 12 MB.')),
        ),
      );
      return;
    }
    setState(() {
      _pendingCoverBytes = bytes;
      _removeCover = false;
      _dirty = true;
    });
  }

  Future<void> _removeArtwork() async {
    setState(() {
      _pendingCoverBytes = null;
      _removeCover = _artworks.isNotEmpty;
      _dirty = true;
    });
  }

  Future<void> _showHistory() async {
    final probe = _probe;
    if (probe == null) return;
    final repository = await ref.read(libraryRepositoryProvider.future);
    final entries = repository.editHistory(filePath: probe.path, limit: 50);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('Edit history')),
        content: SizedBox(
          width: 620,
          height: 420,
          child: entries.isEmpty
              ? Center(
                  child: Text(context.tr('No saved edits for this file yet.')),
                )
              : ListView.separated(
                  itemCount: entries.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    return _HistoryTile(
                      entry: entry,
                      onUndo: entry.status == 'applied'
                          ? () async {
                              final navigator = Navigator.of(context);
                              navigator.pop();
                              await _undoHistory(entry);
                            }
                          : null,
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('Close')),
          ),
        ],
      ),
    );
  }

  Future<void> _undoHistory(rust.EditHistoryEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('Revert this edit?')),
        content: Text(
          context.tr(
            'The pre-edit backup will be restored after verifying the file has not changed since the edit.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('Revert')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final repository = await ref.read(libraryRepositoryProvider.future);
      final outcome = repository.undoEdit(entry.id.toInt());
      await repository.importFiles([outcome.path]);
      ref.read(libraryRevisionProvider.notifier).bump();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.tr('Edit reverted from the verified backup.')),
        ),
      );
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.trArgs('Revert failed: {error}', {'error': '$error'}),
          ),
        ),
      );
    }
  }

  Future<void> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('Discard unsaved changes?')),
        content: Text(
          context.tr(
            'This editor has changes that have not been written to the file.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('Keep editing')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('Discard')),
          ),
        ],
      ),
    );
    if (leave == true && mounted) {
      setState(() => _dirty = false);
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final probe = _probe;

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null || probe == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 42),
              const SizedBox(height: 12),
              Text(
                _error == null
                    ? context.tr('File not found')
                    : context.trArgs('Error: {error}', {'error': _error!}),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              if (!widget.embedded)
                FilledButton(
                  onPressed: () => context.pop(),
                  child: Text(context.tr('Back to library')),
                ),
            ],
          ),
        ),
      );
    }

    final content = Column(
      children: [
        _buildToolbar(theme, probe),
        Expanded(
          child: SingleChildScrollView(
            padding: widget.embedded
                ? const EdgeInsets.fromLTRB(14, 4, 14, 24)
                : const EdgeInsets.fromLTRB(28, 8, 28, 40),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1040),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!widget.embedded) ...[
                      _buildFileHeader(theme, probe),
                      const SizedBox(height: 20),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final wide = constraints.maxWidth >= 820;
                          final fields = _buildFields(theme);
                          final artwork = _buildArtworkCard(theme);
                          if (!wide) {
                            return Column(
                              children: [
                                artwork,
                                const SizedBox(height: 16),
                                fields,
                              ],
                            );
                          }
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(width: 300, child: artwork),
                              const SizedBox(width: 20),
                              Expanded(child: fields),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 20),
                      _buildReadOnlyExtras(theme, probe),
                    ] else ...[
                      _buildCompactCover(theme),
                      const SizedBox(height: 14),
                      _buildFields(theme),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );

    if (widget.embedded) {
      return ColoredBox(color: Colors.transparent, child: content);
    }

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, result) async {
        if (!didPop) await _confirmLeave();
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(child: content),
      ),
    );
  }

  Widget _buildToolbar(ThemeData theme, rust.AudioProbe probe) {
    return Padding(
      padding: widget.embedded
          ? const EdgeInsets.fromLTRB(10, 8, 10, 4)
          : const EdgeInsets.fromLTRB(20, 14, 24, 10),
      child: Row(
        children: [
          if (!widget.embedded) ...[
            IconButton(
              tooltip: context.tr('Back'),
              onPressed: () async {
                if (_dirty) {
                  await _confirmLeave();
                } else if (mounted) {
                  context.pop();
                }
              },
              icon: const Icon(Icons.arrow_back),
            ),
            const SizedBox(width: 4),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('Edit tags'),
                  style:
                      (widget.embedded
                              ? theme.textTheme.titleMedium
                              : theme.textTheme.titleLarge)
                          ?.copyWith(fontWeight: FontWeight.w700),
                ),
                Text(
                  '${probe.formatLabel} · ${probe.fileName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (_dirty)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Chip(
                label: Text(context.tr('Unsaved')),
                visualDensity: VisualDensity.compact,
                backgroundColor: theme.colorScheme.tertiaryContainer,
              ),
            ),
          IconButton(
            tooltip: context.tr('Find online metadata'),
            visualDensity: VisualDensity.compact,
            onPressed: _saving ? null : _findMetadata,
            icon: const Icon(Icons.travel_explore_rounded, size: 20),
          ),
          if (!widget.embedded) ...[
            IconButton(
              tooltip: 'Undo',
              onPressed: _undoStack.isEmpty ? null : _undo,
              icon: const Icon(Icons.undo),
            ),
            IconButton(
              tooltip: 'Redo',
              onPressed: _redoStack.isEmpty ? null : _redo,
              icon: const Icon(Icons.redo),
            ),
          ],
          IconButton(
            tooltip: 'Edit history',
            visualDensity: VisualDensity.compact,
            onPressed: _showHistory,
            icon: const Icon(Icons.history, size: 20),
          ),
          const SizedBox(width: 4),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_outlined, size: 18),
            label: Text(_saving ? context.tr('Saving...') : context.tr('Save')),
          ),
        ],
      ),
    );
  }

  Widget _buildFileHeader(ThemeData theme, rust.AudioProbe probe) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                probe.title ?? probe.fileName,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${probe.formatLabel} · ${formatDuration(probe.durationMs)} · '
                '${formatBytes(probe.fileSize)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Text(
          context.tr('Writes are verified byte-for-byte'),
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
      ],
    );
  }

  Widget _buildFields(ThemeData theme) {
    return Column(
      children: [
        _EditorCard(
          title: context.tr('Basic information'),
          subtitle: context.tr('Only changed fields are written.'),
          child: _fieldGrid(_basicFields),
        ),
        const SizedBox(height: 16),
        _EditorCard(
          title: context.tr('Numbering'),
          subtitle: context.tr(
            'Track and disc positions. Empty clears the value.',
          ),
          child: _fieldGrid(_numberFields),
        ),
        const SizedBox(height: 16),
        _EditorCard(
          title: context.tr('Credits & flags'),
          subtitle: context.tr('Composer, rights and technical metadata.'),
          child: Column(
            children: [
              _fieldGrid(_creditFields),
              const SizedBox(height: 8),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(context.tr('Compilation')),
                subtitle: Text(
                  context.tr('Marks this track as part of a compilation.'),
                ),
                value: _compilation,
                onChanged: (value) {
                  setState(() {
                    _compilation = value;
                    _dirty = _hasChanges;
                  });
                },
              ),
              Row(
                children: [
                  Expanded(child: Text(context.tr('Rating'))),
                  for (var star = 1; star <= 5; star++)
                    IconButton(
                      tooltip: '$star star${star == 1 ? "" : "s"}',
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        setState(() {
                          _rating = _rating == star ? 0 : star;
                          _dirty = _hasChanges;
                        });
                      },
                      icon: Icon(
                        star <= _rating ? Icons.star : Icons.star_border,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _EditorCard(
          title: context.tr('Notes'),
          subtitle: context.tr('Comments and synchronized lyrics.'),
          child: _fieldGrid(_noteFields),
        ),
      ],
    );
  }

  Widget _fieldGrid(List<_FieldSpec> specs) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 620 ? 2 : 1;
        final width = (constraints.maxWidth - (columns - 1) * 14) / columns;
        return Wrap(
          spacing: 14,
          runSpacing: 14,
          children: [
            for (final spec in specs)
              SizedBox(
                width: width,
                child: TextField(
                  controller: _controllers[spec.key],
                  minLines: spec.multiline ? 2 : 1,
                  maxLines: spec.multiline ? 5 : 1,
                  keyboardType: spec.numeric
                      ? TextInputType.number
                      : TextInputType.text,
                  decoration: InputDecoration(
                    labelText: context.tr(spec.label),
                    hintText: spec.hint == null ? null : context.tr(spec.hint!),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildArtworkCard(ThemeData theme) {
    final bytes = _pendingCoverBytes ?? (_removeCover ? null : _coverBytes);
    return _EditorCard(
      title: context.tr('Cover art'),
      subtitle: context.tr('Front cover · JPG or PNG'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AspectRatio(
              aspectRatio: 1,
              child: Container(
                color: theme.colorScheme.surfaceContainerHighest,
                child: bytes == null
                    ? Icon(
                        Icons.album_outlined,
                        size: 64,
                        color: theme.colorScheme.outline,
                      )
                    : Image.memory(bytes, fit: BoxFit.cover),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_artworks.isNotEmpty)
            Text(
              context.trArgs('{count} embedded pictures · first is shown', {
                'count': _artworks.length,
              }),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _pickCover,
                icon: const Icon(Icons.image_outlined),
                label: Text(
                  _artworks.isEmpty
                      ? context.tr('Add cover')
                      : context.tr('Replace cover'),
                ),
              ),
              if (_artworks.isNotEmpty || _pendingCoverBytes != null)
                TextButton.icon(
                  onPressed: _removeArtwork,
                  icon: const Icon(Icons.delete_outline),
                  label: Text(context.tr('Remove')),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCompactCover(ThemeData theme) {
    final bytes = _pendingCoverBytes ?? (_removeCover ? null : _coverBytes);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: 88,
            height: 88,
            color: theme.colorScheme.surfaceContainerHighest,
            child: bytes == null
                ? Icon(
                    Icons.album_outlined,
                    size: 36,
                    color: theme.colorScheme.outline,
                  )
                : Image.memory(bytes, fit: BoxFit.cover),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr('Cover art'),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                context.tr('Front cover · JPG or PNG'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  TextButton.icon(
                    onPressed: _pickCover,
                    icon: const Icon(Icons.image_outlined, size: 16),
                    label: Text(
                      _artworks.isEmpty
                          ? context.tr('Add cover')
                          : context.tr('Replace cover'),
                    ),
                  ),
                  if (_artworks.isNotEmpty || _pendingCoverBytes != null)
                    TextButton(
                      onPressed: _removeArtwork,
                      child: Text(context.tr('Remove')),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildReadOnlyExtras(ThemeData theme, rust.AudioProbe probe) {
    final extras = probe.extraTags;
    if (extras.isEmpty) return const SizedBox.shrink();
    return _EditorCard(
      title: context.tr('Other tags in this file'),
      subtitle: context.trArgs(
        '{count} additional entries are preserved untouched. Custom-key writing is not enabled yet.',
        {'count': extras.length},
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 220),
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: extras.length,
          itemBuilder: (context, index) {
            final tag = extras[index];
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 190,
                    child: Text(
                      tag.rawKey,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      tag.value,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _EditorCard extends StatelessWidget {
  const _EditorCard({required this.title, required this.child, this.subtitle});

  final String title;
  final String? subtitle;
  final Widget child;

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
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(
                subtitle!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.entry, this.onUndo});

  final rust.EditHistoryEntry entry;
  final Future<void> Function()? onUndo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final diffs = _decodeDiffs(entry.fieldsJson);
    final date = DateTime.fromMillisecondsSinceEpoch(
      entry.createdAt.toInt() * 1000,
    );
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      title: Text(
        '${date.year}-${date.month.toString().padLeft(2, "0")}-'
        '${date.day.toString().padLeft(2, "0")} '
        '${date.hour.toString().padLeft(2, "0")}:'
        '${date.minute.toString().padLeft(2, "0")}',
        style: theme.textTheme.titleSmall,
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            diffs.isEmpty ? 'Metadata edit' : diffs.join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            entry.status == 'undone' ? 'Reverted' : 'Applied',
            style: theme.textTheme.labelSmall?.copyWith(
              color: entry.status == 'undone'
                  ? theme.colorScheme.outline
                  : theme.colorScheme.primary,
            ),
          ),
        ],
      ),
      trailing: onUndo == null
          ? null
          : TextButton(onPressed: onUndo, child: Text(context.tr('Revert'))),
    );
  }

  List<String> _decodeDiffs(String json) {
    try {
      final decoded = jsonDecode(json);
      if (decoded is! List) return const [];
      return decoded.whereType<Map>().map((item) {
        final field = item['field']?.toString() ?? 'field';
        final before = item['before']?.toString() ?? '';
        final after = item['after']?.toString() ?? '';
        return '$field: ${before.isEmpty ? "-" : before}  ->  '
            '${after.isEmpty ? "clear" : after}';
      }).toList();
    } catch (_) {
      return const [];
    }
  }
}
