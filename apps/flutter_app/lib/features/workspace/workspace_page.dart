import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/salt_ui.dart';
import '../../app/locale_controller.dart';
import '../../app/theme_mode.dart';
import '../../core/platform/file_access.dart';
import '../../core/platform/mobile_file_bridge.dart';
import '../../core/utils/formatters.dart';
import '../../data/library_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../src/rust/api.dart' as rust;
import '../library/cover_actions.dart';
import '../library/normalize_dialog.dart';
import '../library/rename_dialog.dart';
import '../tag_editor/tag_editor_page.dart';
import 'auto_match_dialog.dart';
import 'local_tools_dialog.dart';

/// Folder-first desktop workspace modelled on Music Tag 1.0.9, with a
/// frosted-glass visual language and the verified Rust write pipeline.
class WorkspacePage extends ConsumerStatefulWidget {
  const WorkspacePage({super.key});

  @override
  ConsumerState<WorkspacePage> createState() => _WorkspacePageState();
}

class _ColumnSpec {
  const _ColumnSpec(this.id, this.label, this.width, {this.numeric = false});

  final String id;
  final String label;
  final double width;
  final bool numeric;
}

const _columns = <_ColumnSpec>[
  _ColumnSpec('title', 'Title', 250),
  _ColumnSpec('artist', 'Artist', 170),
  _ColumnSpec('album', 'Album', 190),
  _ColumnSpec('album_artist', 'Album artist', 160),
  _ColumnSpec('year', 'Year', 64, numeric: true),
  _ColumnSpec('track', 'Track', 64, numeric: true),
  _ColumnSpec('genre', 'Genre', 120),
  _ColumnSpec('duration', 'Duration', 86, numeric: true),
  _ColumnSpec('format', 'Format', 80),
  _ColumnSpec('path', 'Folder', 260),
];

class _WorkspacePageState extends ConsumerState<WorkspacePage> {
  final TextEditingController _filter = TextEditingController();
  final ScrollController _tableScroll = ScrollController();
  final Set<String> _visible = {
    'title',
    'artist',
    'album',
    'album_artist',
    'year',
    'track',
    'genre',
    'duration',
    'format',
  };
  String? _rootPath = const String.fromEnvironment('WORKSPACE_ROOT') == ''
      ? null
      : const String.fromEnvironment('WORKSPACE_ROOT');
  String _search = '';
  String _sort = 'title';
  int? _selectedId;
  final Set<int> _checked = {};
  bool _opening = false;
  bool _autoSelected = false;

  @override
  void initState() {
    super.initState();
    _filter.addListener(_onFilterChanged);
    if (_rootPath != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scanInitialRoot());
    }
  }

  Future<void> _scanInitialRoot() async {
    final root = _rootPath;
    if (root == null || !mounted) return;
    try {
      final report = await ref
          .read(libraryRepositoryProvider.future)
          .then((repository) => repository.scanFolder(root));
      if (!mounted) return;
      setState(() {
        _rootPath = report.rootPath;
        _autoSelected = false;
      });
      ref.read(libraryRevisionProvider.notifier).bump();
    } catch (error) {
      if (!mounted) return;
      _showMessage(
        context.trArgs('Could not open folder: {error}', {'error': error}),
      );
    }
  }

  @override
  void dispose() {
    _filter.removeListener(_onFilterChanged);
    _filter.dispose();
    _tableScroll.dispose();
    super.dispose();
  }

  void _onFilterChanged() {
    final value = _filter.text.trim();
    if (value == _search) return;
    setState(() => _search = value);
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<String?> _resolvePickedFolder(Uri uri) async {
    if (uri.scheme == 'file') {
      try {
        return uri.toFilePath(windows: Platform.isWindows);
      } catch (_) {
        return uri.path;
      }
    }
    final bridge = ref.read(mobileFileBridgeProvider);
    if (!bridge.isSupported) return null;
    final location = await ref.read(libraryLocationProvider.future);
    final target =
        '${location.importsDir}${Platform.pathSeparator}folders'
        '${Platform.pathSeparator}${DateTime.now().millisecondsSinceEpoch}';
    final copied = await bridge.copyDirectory(uri: uri, targetDir: target);
    if (copied.isEmpty) return null;
    return target;
  }

  Future<void> _openFolder() async {
    if (_opening) return;
    final access = ref.read(fileAccessProvider);
    final picked = await access.pickDirectory();
    if (picked == null || !mounted) return;
    setState(() => _opening = true);
    final navigator = Navigator.of(context);
    final route = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _WorkspaceProgress(
        message: 'Scanning folder and reading tags...',
      ),
    );
    navigator.push(route);
    try {
      final folder = await _resolvePickedFolder(picked);
      if (folder == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tr(
                'This platform did not provide a readable folder path.',
              ),
            ),
          ),
        );
        return;
      }
      final repository = await ref.read(libraryRepositoryProvider.future);
      final report = await repository.scanFolder(folder);
      if (!mounted) return;
      setState(() {
        _rootPath = report.rootPath;
        _selectedId = null;
        _checked.clear();
        _autoSelected = false;
      });
      ref.read(libraryRevisionProvider.notifier).bump();
      final message = context.trArgs(
        'Scanned {total} files: {added} added, {updated} updated, {skipped} unchanged.',
        {
          'total': report.scanned,
          'added': report.added,
          'updated': report.updated,
          'skipped': report.skipped,
        },
      );
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.trArgs('Could not open folder: {error}', {'error': error}),
          ),
        ),
      );
    } finally {
      if (route.isActive) navigator.removeRoute(route);
      if (mounted) setState(() => _opening = false);
    }
  }

  List<rust.SongRow> _selectedSongs(List<rust.SongRow> songs) {
    return songs
        .where((song) => _checked.contains(song.id) || song.id == _selectedId)
        .toList();
  }

  List<rust.SongRow> _menuSelection() {
    return _selectedSongs(
      ref.read(songsProvider(_currentQuery())).value?.items ?? const [],
    );
  }

  Future<void> _runBatchAction(String action, List<rust.SongRow> songs) async {
    if (songs.isEmpty) return;
    switch (action) {
      case 'rename':
        await showRenameDialog(context, songs: songs);
      case 'normalize':
        await showNormalizeDialog(context, songs: songs);
      case 'cover':
        await applyFrontCover(context, ref, songs);
      case 'automatch':
        await showAutoMatchDialog(context, songs: songs);
      case 'clear':
        await _clearTags(songs);
      case 'lyrics':
        await showLocalToolsDialog(context, songs: songs, initialTab: 0);
      case 'extract':
        await showLocalToolsDialog(context, songs: songs, initialTab: 1);
      case 'filename':
        await showLocalToolsDialog(context, songs: songs, initialTab: 2);
      case 'chinese':
        await showLocalToolsDialog(context, songs: songs, initialTab: 3);
      case 'batch':
        context.go('/batch');
    }
  }

  Future<void> _clearTags(List<rust.SongRow> songs) async {
    if (songs.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('Clear tags?')),
        content: Text(
          context.trArgs(
            'All writable tags will be removed from {count} file(s). A verified backup is created before each write.',
            <String, Object>{'count': songs.length},
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(context.tr('Clear tags')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final location = await ref.read(libraryLocationProvider.future);
      final repository = await ref.read(libraryRepositoryProvider.future);
      const fields = <String>[
        'title',
        'artist',
        'album',
        'album_artist',
        'genre',
        'composer',
        'conductor',
        'publisher',
        'copyright',
        'encoder',
        'grouping',
        'isrc',
        'comment',
        'lyrics',
        'bpm',
        'year',
        'track_number',
        'track_total',
        'disc_number',
        'disc_total',
        'compilation',
        'rating',
      ];
      final report = await repository.batchEdit(
        rust.BatchEditRequest(
          paths: songs.map((song) => song.path).toList(),
          updates: <rust.TagFieldValue>[
            for (final field in fields)
              rust.TagFieldValue(field: field, values: const <String>[]),
          ],
          artwork: const <rust.ArtworkEdit>[],
          createBackup: true,
          backupDir: location.backupDir,
          dryRun: false,
        ),
      );
      if (!mounted) return;
      ref.read(libraryRevisionProvider.notifier).bump();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.trArgs(
              'Cleared tags: {succeeded} succeeded, {failed} failed.',
              <String, Object>{
                'succeeded': report.succeeded,
                'failed': report.failed,
              },
            ),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.trArgs('Could not clear tags: {error}', <String, Object>{
              'error': '$error',
            }),
          ),
        ),
      );
    }
  }

  void _toggleAll(List<rust.SongRow> songs) {
    setState(() {
      if (_checked.length == songs.length) {
        _checked.clear();
      } else {
        _checked
          ..clear()
          ..addAll(songs.map((song) => song.id));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final revision = ref.watch(libraryRevisionProvider);
    final query = SongsQuery(
      search: _search.isEmpty ? null : _search,
      sort: _sort,
      folderPrefix: _rootPath,
      limit: 500,
    );
    final page = _rootPath == null
        ? const AsyncValue<rust.SongPage>.data(
            rust.SongPage(total: 0, items: []),
          )
        : ref.watch(songsProvider(query));

    final firstSong = page.asData?.value.items.firstOrNull;
    if (firstSong != null && !_autoSelected) {
      _autoSelected = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _selectedId != null) return;
        setState(() => _selectedId = firstSong.id);
        ref.read(selectedSongProvider.notifier).select(firstSong);
      });
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
          child: Column(
            children: [
              SaltPanel(
                radius: 10,
                padding: EdgeInsets.zero,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [_buildMenuBar(theme), _buildToolbar(theme, page)],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 980;
                    final table = SaltPanel(
                      radius: 10,
                      padding: EdgeInsets.zero,
                      child: _buildTable(theme, page),
                    );
                    if (!wide) return table;
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: 396,
                          child: SaltPanel(
                            radius: 10,
                            padding: EdgeInsets.zero,
                            child: _selectedId == null
                                ? _buildEmptyEditor(theme)
                                : TagEditorPage(
                                    key: ValueKey('$_selectedId-$revision'),
                                    fileId: _selectedId!,
                                    embedded: true,
                                  ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: table),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 6),
              _buildStatusBar(theme, page),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMenuBar(ThemeData theme) {
    return Container(
      height: 40,
      decoration: const BoxDecoration(color: Colors.transparent),
      child: Row(
        children: [
          const SizedBox(width: 8),
          _brand(theme),
          const SizedBox(width: 12),
          Expanded(
            child: MenuBar(
              style: MenuStyle(
                backgroundColor: const WidgetStatePropertyAll(
                  Colors.transparent,
                ),
                elevation: const WidgetStatePropertyAll(0),
                padding: const WidgetStatePropertyAll(EdgeInsets.zero),
              ),
              children: [
                SubmenuButton(
                  menuChildren: [
                    MenuItemButton(
                      leadingIcon: const Icon(Icons.folder_open, size: 18),
                      onPressed: _openFolder,
                      child: Text(context.tr('Open folder...')),
                    ),
                    MenuItemButton(
                      leadingIcon: const Icon(Icons.add, size: 18),
                      onPressed: _openFolder,
                      child: Text(context.tr('Import files...')),
                    ),
                    const Divider(height: 1),
                    MenuItemButton(
                      leadingIcon: const Icon(Icons.refresh, size: 18),
                      onPressed: () =>
                          ref.read(libraryRevisionProvider.notifier).bump(),
                      child: Text(context.tr('Refresh')),
                    ),
                    const Divider(height: 1),
                    MenuItemButton(
                      leadingIcon: const Icon(
                        Icons.backspace_outlined,
                        size: 18,
                      ),
                      onPressed: () =>
                          _runBatchAction('clear', _menuSelection()),
                      child: Text(context.tr('Clear tags...')),
                    ),
                  ],
                  child: Text(context.tr('File')),
                ),
                SubmenuButton(
                  menuChildren: [
                    MenuItemButton(
                      onPressed: () => _toggleAll(
                        ref.read(songsProvider(_currentQuery())).value?.items ??
                            const [],
                      ),
                      child: Text(context.tr('Select all')),
                    ),
                    MenuItemButton(
                      onPressed: () => setState(_checked.clear),
                      child: Text(context.tr('Clear selection')),
                    ),
                  ],
                  child: Text(context.tr('Edit')),
                ),
                SubmenuButton(
                  menuChildren: [
                    for (final column in _columns)
                      MenuItemButton(
                        leadingIcon: Icon(
                          _visible.contains(column.id)
                              ? Icons.check_box_outlined
                              : Icons.check_box_outline_blank,
                          size: 18,
                        ),
                        onPressed: () => setState(() {
                          if (!_visible.remove(column.id)) {
                            _visible.add(column.id);
                          }
                        }),
                        child: Text(context.tr(column.label)),
                      ),
                    const Divider(height: 1),
                    MenuItemButton(
                      leadingIcon: Icon(
                        Theme.of(context).brightness == Brightness.dark
                            ? Icons.light_mode_outlined
                            : Icons.dark_mode_outlined,
                        size: 18,
                      ),
                      onPressed: () {
                        final dark =
                            Theme.of(context).brightness == Brightness.dark;
                        ref
                            .read(themeModeProvider.notifier)
                            .select(dark ? ThemeMode.light : ThemeMode.dark);
                      },
                      child: Text(context.tr('Toggle theme')),
                    ),
                  ],
                  child: Text(context.tr('View')),
                ),
                SubmenuButton(
                  menuChildren: [
                    MenuItemButton(
                      leadingIcon: const Icon(
                        Icons.auto_fix_high_rounded,
                        size: 18,
                      ),
                      onPressed: () =>
                          _runBatchAction('automatch', _menuSelection()),
                      child: Text(context.tr('Auto-match tags')),
                    ),
                    MenuItemButton(
                      onPressed: () =>
                          _runBatchAction('cover', _menuSelection()),
                      child: Text(context.tr('Set front cover')),
                    ),
                    MenuItemButton(
                      onPressed: () => _runBatchAction(
                        'rename',
                        _selectedSongs(
                          ref
                                  .read(songsProvider(_currentQuery()))
                                  .value
                                  ?.items ??
                              const [],
                        ),
                      ),
                      child: Text(context.tr('Rename from tags')),
                    ),
                    MenuItemButton(
                      onPressed: () => _runBatchAction(
                        'normalize',
                        _selectedSongs(
                          ref
                                  .read(songsProvider(_currentQuery()))
                                  .value
                                  ?.items ??
                              const [],
                        ),
                      ),
                      child: Text(context.tr('Normalize text')),
                    ),
                    const Divider(height: 1),
                    MenuItemButton(
                      leadingIcon: const Icon(Icons.lyrics_outlined, size: 18),
                      onPressed: () =>
                          _runBatchAction('lyrics', _menuSelection()),
                      child: Text(context.tr('Lyrics & LRC')),
                    ),
                    MenuItemButton(
                      leadingIcon: const Icon(Icons.save_alt_rounded, size: 18),
                      onPressed: () =>
                          _runBatchAction('extract', _menuSelection()),
                      child: Text(context.tr('Extract covers')),
                    ),
                    MenuItemButton(
                      leadingIcon: const Icon(
                        Icons.drive_file_rename_outline,
                        size: 18,
                      ),
                      onPressed: () =>
                          _runBatchAction('filename', _menuSelection()),
                      child: Text(context.tr('Filename to tags')),
                    ),
                    MenuItemButton(
                      leadingIcon: const Icon(
                        Icons.translate_rounded,
                        size: 18,
                      ),
                      onPressed: () =>
                          _runBatchAction('chinese', _menuSelection()),
                      child: Text(context.tr('Traditional / Simplified')),
                    ),
                  ],
                  child: Text(context.tr('Batch')),
                ),
                SubmenuButton(
                  menuChildren: [
                    MenuItemButton(
                      leadingIcon: const Icon(Icons.settings, size: 18),
                      onPressed: () => context.push('/settings'),
                      child: Text(context.tr('Settings')),
                    ),
                    MenuItemButton(
                      leadingIcon: const Icon(Icons.dns_outlined, size: 18),
                      onPressed: () => context.push('/settings'),
                      child: Text(context.tr('Tag sources')),
                    ),
                  ],
                  child: Text(context.tr('Tools')),
                ),
                SubmenuButton(
                  menuChildren: [
                    MenuItemButton(
                      onPressed: () => ref
                          .read(localeProvider.notifier)
                          .select(const Locale('zh')),
                      child: const Text('简体中文'),
                    ),
                    MenuItemButton(
                      onPressed: () => ref
                          .read(localeProvider.notifier)
                          .select(const Locale('en')),
                      child: const Text('English'),
                    ),
                  ],
                  child: Text(context.tr('Language')),
                ),
                SubmenuButton(
                  menuChildren: [
                    MenuItemButton(
                      onPressed: () => showAboutDialog(
                        context: context,
                        applicationName: 'MusicTag Studio',
                        applicationVersion: '0.2.0',
                        applicationLegalese: 'MIT · local-first music tags',
                      ),
                      child: Text(context.tr('About')),
                    ),
                  ],
                  child: Text(context.tr('Help')),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _brand(ThemeData theme) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.graphic_eq_rounded, color: theme.colorScheme.primary),
        const SizedBox(width: 6),
        Text(
          'MusicTag',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }

  Widget _buildToolbar(ThemeData theme, AsyncValue<rust.SongPage> page) {
    final items = page.asData?.value.items ?? const <rust.SongRow>[];
    final selected = _selectedSongs(items);
    final enabled = selected.isNotEmpty;
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: const BoxDecoration(color: Colors.transparent),
      child: Row(
        children: [
          IconButton(
            tooltip: context.tr('Open folder'),
            onPressed: _opening ? null : _openFolder,
            icon: _opening
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.folder_open_rounded),
          ),
          IconButton(
            tooltip: context.tr('Refresh'),
            onPressed: () => ref.read(libraryRevisionProvider.notifier).bump(),
            icon: const Icon(Icons.refresh_rounded),
          ),
          const _ToolbarDivider(),
          IconButton(
            tooltip: context.tr('Save tags'),
            onPressed: null,
            icon: const Icon(Icons.save_outlined),
          ),
          const _ToolbarDivider(),
          TextButton.icon(
            onPressed: enabled
                ? () => _runBatchAction('rename', selected)
                : null,
            icon: const Icon(Icons.drive_file_rename_outline, size: 18),
            label: Text(context.tr('Rename')),
          ),
          TextButton.icon(
            onPressed: enabled
                ? () => _runBatchAction('normalize', selected)
                : null,
            icon: const Icon(Icons.cleaning_services_outlined, size: 18),
            label: Text(context.tr('Normalize')),
          ),
          TextButton.icon(
            onPressed: enabled
                ? () => _runBatchAction('cover', selected)
                : null,
            icon: const Icon(Icons.image_outlined, size: 18),
            label: Text(context.tr('Cover')),
          ),
          const Spacer(),
          if (_rootPath != null)
            Flexible(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.folder_outlined,
                    size: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      _plainPath(_rootPath!),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  SongsQuery _currentQuery() => SongsQuery(
    search: _search.isEmpty ? null : _search,
    sort: _sort,
    folderPrefix: _rootPath,
    limit: 500,
  );

  Widget _buildTable(ThemeData theme, AsyncValue<rust.SongPage> page) {
    final visibleColumns = _columns
        .where((column) => _visible.contains(column.id))
        .toList();
    final totalWidth =
        44 + 44 + visibleColumns.fold<double>(0, (sum, c) => sum + c.width);
    return Column(
      children: [
        if (_rootPath == null)
          Expanded(child: _buildWelcome(theme))
        else ...[
          Expanded(
            child: page.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(
                child: Text(
                  context.trArgs('Could not load songs: {error}', {
                    'error': error,
                  }),
                ),
              ),
              data: (value) {
                if (value.items.isEmpty) {
                  return _buildWelcome(theme);
                }
                return Scrollbar(
                  controller: _tableScroll,
                  thumbVisibility: true,
                  scrollbarOrientation: ScrollbarOrientation.bottom,
                  child: SingleChildScrollView(
                    controller: _tableScroll,
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: totalWidth,
                      child: Column(
                        children: [
                          _buildHeader(theme, visibleColumns, value.items),
                          Expanded(
                            child: ListView.builder(
                              itemCount: value.items.length,
                              itemBuilder: (context, index) => _buildRow(
                                theme,
                                value.items[index],
                                visibleColumns,
                                index,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          _buildFilterBar(theme),
        ],
      ],
    );
  }

  Widget _buildWelcome(ThemeData theme) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.folder_open_rounded,
                  size: 30,
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                context.tr('Open a music folder to begin'),
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                context.tr(
                  'Files are listed directly from the folder. Tags, covers and lyrics stay on this device.',
                ),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _openFolder,
                icon: const Icon(Icons.folder_open),
                label: Text(context.tr('Open folder')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(
    ThemeData theme,
    List<_ColumnSpec> columns,
    List<rust.SongRow> songs,
  ) {
    return Container(
      height: 34,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        border: Border(
          bottom: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 44,
            child: Checkbox(
              value: songs.isNotEmpty && _checked.length == songs.length,
              tristate: true,
              onChanged: (_) => _toggleAll(songs),
            ),
          ),
          const SizedBox(width: 44),
          for (final column in columns)
            SizedBox(
              width: column.width,
              child: InkWell(
                onTap: () => setState(() => _sort = _sortKey(column.id)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          context.tr(column.label),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (_sort == _sortKey(column.id))
                        const Icon(Icons.arrow_drop_down, size: 16),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _sortKey(String column) {
    return switch (column) {
      'album_artist' => 'artist',
      'track' => 'album',
      'path' => 'added',
      _ => column,
    };
  }

  Widget _buildRow(
    ThemeData theme,
    rust.SongRow song,
    List<_ColumnSpec> columns,
    int index,
  ) {
    final selected = song.id == _selectedId;
    final checked = _checked.contains(song.id);
    return Material(
      color: selected
          ? theme.colorScheme.primary.withValues(alpha: 0.10)
          : checked
          ? theme.colorScheme.primary.withValues(alpha: 0.05)
          : Colors.transparent,
      child: InkWell(
        key: ValueKey('workspace-row-${song.id}'),
        onTap: () => setState(() {
          _selectedId = song.id;
          ref.read(selectedSongProvider.notifier).select(song);
        }),
        onDoubleTap: () => context.push('/editor/${song.id}'),
        child: Container(
          height: 34,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: theme.colorScheme.outlineVariant),
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 44,
                child: Center(
                  child: Checkbox(
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    value: checked,
                    onChanged: (value) => setState(() {
                      if (value == true) {
                        _checked.add(song.id);
                      } else {
                        _checked.remove(song.id);
                      }
                    }),
                  ),
                ),
              ),
              SizedBox(
                width: 44,
                child: Text(
                  '${index + 1}',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              for (final column in columns)
                SizedBox(
                  width: column.width,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: _cell(theme, column, song),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cell(ThemeData theme, _ColumnSpec column, rust.SongRow song) {
    final value = switch (column.id) {
      'title' => song.title ?? song.fileName,
      'artist' => song.artist ?? '',
      'album' => song.album ?? '',
      'album_artist' => song.albumArtist ?? '',
      'year' => song.year?.toString() ?? '',
      'track' => song.trackNumber?.toString() ?? '',
      'genre' => song.genre ?? '',
      'duration' => formatDuration(
        song.durationMs == null ? null : BigInt.from(song.durationMs!),
      ),
      'format' => song.formatId.toUpperCase(),
      'path' => _parentPath(song.path),
      _ => '',
    };
    final text = Text(
      value,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: column.numeric ? TextAlign.center : TextAlign.left,
      style: column.id == 'title'
          ? theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)
          : theme.textTheme.bodySmall,
    );
    if (column.id == 'title' && song.artworkPath != null) {
      return Row(
        children: [
          const Icon(Icons.album, size: 14),
          const SizedBox(width: 4),
          Expanded(child: text),
        ],
      );
    }
    return text;
  }

  String _parentPath(String path) {
    final natural = _plainPath(path);
    final index = natural.lastIndexOf(Platform.pathSeparator);
    if (index <= 0) return natural;
    return natural.substring(0, index);
  }

  String _plainPath(String path) {
    if (path.startsWith(r'\\?\UNC\')) {
      return '\\\\${path.substring(8)}';
    }
    if (path.startsWith(r'\\?\')) return path.substring(4);
    return path;
  }

  Widget _buildFilterBar(ThemeData theme) {
    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(color: Colors.transparent),
      child: Row(
        children: [
          Icon(
            Icons.filter_alt_outlined,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 240,
            child: TextField(
              controller: _filter,
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: context.tr('Filter title, artist, album...'),
              ),
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBar(ThemeData theme, AsyncValue<rust.SongPage> page) {
    final songs = page.asData?.value.items ?? const <rust.SongRow>[];
    final selected = _selectedSongs(songs);
    final duration = selected.fold<int>(
      0,
      (sum, song) => sum + (song.durationMs?.toInt() ?? 0),
    );
    return SaltPanel(
      radius: 8,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: SizedBox(
        height: 26,
        child: Row(
          children: [
            Text(
              context.trArgs('{count} selected', {'count': selected.length}),
              style: theme.textTheme.labelSmall,
            ),
            const SizedBox(width: 16),
            Text(
              formatDuration(BigInt.from(duration)),
              style: theme.textTheme.labelSmall,
            ),
            const Spacer(),
            Text(
              context.trArgs('{count} tracks', {
                'count': page.asData?.value.total ?? 0,
              }),
              style: theme.textTheme.labelSmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyEditor(ThemeData theme) {
    return ColoredBox(
      color: Colors.transparent,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.edit_note_rounded,
                size: 44,
                color: theme.colorScheme.outline,
              ),
              const SizedBox(height: 10),
              Text(
                context.tr('Select a track to edit its tags'),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToolbarDivider extends StatelessWidget {
  const _ToolbarDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 20,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      color: Theme.of(context).colorScheme.outlineVariant
          .withValues(alpha: 0.6),
    );
  }
}

class _WorkspaceProgress extends StatelessWidget {
  const _WorkspaceProgress({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            const SizedBox(width: 16),
            Text(message),
          ],
        ),
      ),
    );
  }
}
