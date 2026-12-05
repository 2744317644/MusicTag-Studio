import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/engine/core_engine.dart';
import '../../data/library_repository.dart';
import '../../data/local_tools.dart';
import '../../l10n/app_localizations.dart';
import '../../src/rust/api.dart' as rust;

Future<void> showLocalToolsDialog(
  BuildContext context, {
  required List<rust.SongRow> songs,
  int initialTab = 0,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) =>
        LocalToolsDialog(songs: songs, initialTab: initialTab),
  );
}

class LocalToolsDialog extends ConsumerStatefulWidget {
  const LocalToolsDialog({super.key, required this.songs, this.initialTab = 0});

  final List<rust.SongRow> songs;
  final int initialTab;

  @override
  ConsumerState<LocalToolsDialog> createState() => _LocalToolsDialogState();
}

class _LocalToolsDialogState extends ConsumerState<LocalToolsDialog> {
  late int _tab = widget.initialTab;
  final _template = TextEditingController(text: '%artist% - %title%');
  bool _toSimplified = true;
  bool _running = false;

  @override
  void dispose() {
    _template.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Row(
        children: <Widget>[
          const Icon(Icons.auto_awesome_motion_rounded),
          const SizedBox(width: 10),
          Expanded(child: Text(l10n.tr('Batch tools'))),
          Text(
            l10n.trArgs('{count} selected', <String, Object>{
              'count': widget.songs.length,
            }),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
      content: SizedBox(
        width: 760,
        height: 560,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SegmentedButton<int>(
              segments: <ButtonSegment<int>>[
                ButtonSegment<int>(
                  value: 0,
                  icon: const Icon(Icons.lyrics_outlined),
                  label: Text(l10n.tr('Lyrics')),
                ),
                ButtonSegment<int>(
                  value: 1,
                  icon: const Icon(Icons.image_outlined),
                  label: Text(l10n.tr('Cover')),
                ),
                ButtonSegment<int>(
                  value: 2,
                  icon: const Icon(Icons.drive_file_rename_outline),
                  label: Text(l10n.tr('Filename')),
                ),
                ButtonSegment<int>(
                  value: 3,
                  icon: const Icon(Icons.translate_rounded),
                  label: Text(l10n.tr('Chinese')),
                ),
              ],
              selected: <int>{_tab},
              onSelectionChanged: _running
                  ? null
                  : (selection) => setState(() => _tab = selection.first),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: SingleChildScrollView(
                child: IndexedStack(
                  index: _tab,
                  children: <Widget>[
                    _lyricsTab(context),
                    _coverTab(context),
                    _filenameTab(context),
                    _chineseTab(context),
                  ],
                ),
              ),
            ),
            if (_running)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: LinearProgressIndicator(),
              ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _running ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.tr('Close')),
        ),
      ],
    );
  }

  Widget _lyricsTab(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          l10n.tr(
            'Export embedded lyrics as .lrc files, or import .lrc files with the same base name as each song.',
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: <Widget>[
            FilledButton.icon(
              onPressed: _running ? null : _exportLyrics,
              icon: const Icon(Icons.file_download_outlined),
              label: Text(l10n.tr('Export lyrics')),
            ),
            OutlinedButton.icon(
              onPressed: _running ? null : _importLyrics,
              icon: const Icon(Icons.file_upload_outlined),
              label: Text(l10n.tr('Import LRC folder')),
            ),
          ],
        ),
      ],
    );
  }

  Widget _coverTab(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          l10n.tr(
            'Extract the first embedded picture of each song. Files are named after artist and album, and never overwrite an existing file.',
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _running ? null : _extractCovers,
          icon: const Icon(Icons.save_alt_rounded),
          label: Text(l10n.tr('Extract covers')),
        ),
      ],
    );
  }

  Widget _filenameTab(BuildContext context) {
    final l10n = context.l10n;
    final sample = widget.songs.isEmpty
        ? 'Artist - Title'
        : widget.songs.first.fileName;
    final preview = parseFilename(_template.text, _stem(sample));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          l10n.tr(
            'Write tags from the file name. Supported tokens: %artist%, %title%, %album%, %albumartist%, %track%, %year%, %genre%.',
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _template,
          decoration: InputDecoration(
            labelText: l10n.tr('Filename template'),
            border: const OutlineInputBorder(),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        Text(
          preview.isEmpty
              ? l10n.trArgs(
                  '{name} does not match this template.',
                  <String, Object>{'name': sample},
                )
              : l10n.trArgs('Preview: {fields}', <String, Object>{
                  'fields': preview.entries
                      .map((entry) => '${entry.key}=${entry.value}')
                      .join('  '),
                }),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _running || preview.isEmpty ? null : _filenameToTags,
          icon: const Icon(Icons.drive_file_rename_outline),
          label: Text(l10n.tr('Write filename to tags')),
        ),
      ],
    );
  }

  Widget _chineseTab(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          l10n.tr(
            'Convert common Chinese characters in title, artist, album, album artist, genre, composer and comment. This is character-level conversion, not regional word localisation.',
          ),
        ),
        const SizedBox(height: 16),
        SegmentedButton<bool>(
          segments: <ButtonSegment<bool>>[
            ButtonSegment<bool>(
              value: true,
              label: Text(l10n.tr('Simplified')),
            ),
            ButtonSegment<bool>(
              value: false,
              label: Text(l10n.tr('Traditional')),
            ),
          ],
          selected: <bool>{_toSimplified},
          onSelectionChanged: _running
              ? null
              : (value) => setState(() => _toSimplified = value.first),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _running ? null : _convertChinese,
          icon: const Icon(Icons.translate_rounded),
          label: Text(
            _toSimplified
                ? l10n.tr('Convert to Simplified')
                : l10n.tr('Convert to Traditional'),
          ),
        ),
      ],
    );
  }

  Future<String?> _pickDirectory() async {
    final messenger = ScaffoldMessenger.of(context);
    final unsupportedMessage = context.tr(
      'This platform returned a document URI without a filesystem path. Use a desktop folder for local batch files.',
    );
    final uri = await FilePicker.pickDirectory();
    if (uri == null) return null;
    if (uri.scheme == 'file') return uri.toFilePath();
    messenger.showSnackBar(SnackBar(content: Text(unsupportedMessage)));
    return null;
  }

  Future<void> _exportLyrics() async {
    final directory = await _pickDirectory();
    if (directory == null) return;
    await _run((tools) => tools.exportLyrics(widget.songs, directory));
  }

  Future<void> _importLyrics() async {
    final directory = await _pickDirectory();
    if (directory == null) return;
    await _run((tools) => tools.importLyrics(widget.songs, directory));
  }

  Future<void> _extractCovers() async {
    final directory = await _pickDirectory();
    if (directory == null) return;
    await _run((tools) => tools.extractCovers(widget.songs, directory));
  }

  Future<void> _filenameToTags() async {
    await _run((tools) => tools.filenameToTags(widget.songs, _template.text));
  }

  Future<void> _convertChinese() async {
    await _run(
      (tools) =>
          tools.convertVariants(widget.songs, toSimplified: _toSimplified),
    );
  }

  Future<void> _run(
    Future<LocalToolReport> Function(LocalBatchTools tools) action,
  ) async {
    final batchToolsTitle = context.tr('Batch tools');
    final location = await ref.read(libraryLocationProvider.future);
    final repository = await ref.read(libraryRepositoryProvider.future);
    if (!mounted) return;
    final tools = LocalBatchTools(
      engine: ref.read(coreEngineProvider),
      repository: repository,
      backupDir: location.backupDir,
    );
    setState(() => _running = true);
    LocalToolReport report;
    try {
      report = await action(tools);
    } catch (error) {
      report = LocalToolReport(
        title: batchToolsTitle,
        items: <LocalToolItem>[
          LocalToolItem(path: '', success: false, message: '$error'),
        ],
      );
    } finally {
      if (mounted) setState(() => _running = false);
    }
    ref.read(libraryRevisionProvider.notifier).bump();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => _LocalToolReportDialog(report: report),
    );
  }

  static String _stem(String fileName) {
    final dot = fileName.lastIndexOf('.');
    return dot > 0 ? fileName.substring(0, dot) : fileName;
  }
}

class _LocalToolReportDialog extends StatelessWidget {
  const _LocalToolReportDialog({required this.report});

  final LocalToolReport report;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(report.title),
      content: SizedBox(
        width: 620,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              l10n.trArgs(
                '{succeeded} succeeded · {failed} failed',
                <String, Object>{
                  'succeeded': report.succeeded,
                  'failed': report.failed,
                },
              ),
              style: Theme.of(context).textTheme.titleSmall,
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
                      item.success
                          ? Icons.check_circle_outline
                          : Icons.error_outline,
                      color: item.success
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.error,
                    ),
                    title: Text(
                      item.path.isEmpty ? item.message : item.path,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(item.message),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.tr('Done')),
        ),
      ],
    );
  }
}
