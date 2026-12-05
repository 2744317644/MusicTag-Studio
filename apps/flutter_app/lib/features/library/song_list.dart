import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/library_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../src/rust/api.dart' as rust;
import '../shared/empty_state.dart';
import '../shared/page_header.dart';

class SongTile extends ConsumerWidget {
  const SongTile({super.key, required this.song, this.showAlbum = true});

  final rust.SongRow song;
  final bool showAlbum;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final selected = ref.watch(selectedSongProvider)?.id == song.id;
    final subtitle = [
      if ((song.artist ?? '').isNotEmpty) song.artist!,
      if (showAlbum && (song.album ?? '').isNotEmpty) song.album!,
      song.formatId.toUpperCase(),
    ].join(' · ');

    return Material(
      color: selected
          ? theme.colorScheme.primaryContainer.withValues(alpha: 0.45)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => ref.read(selectedSongProvider.notifier).select(song),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              _Cover(path: song.artworkPath),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      songDisplayTitle(song),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (song.durationMs != null) ...[
                Text(
                  _duration(song.durationMs!),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              IconButton(
                tooltip: context.tr(
                  song.isFavorite ? 'Remove favorite' : 'Add favorite',
                ),
                visualDensity: VisualDensity.compact,
                onPressed: () async {
                  final repository = await ref.read(
                    libraryRepositoryProvider.future,
                  );
                  repository.setFavorite(song.id, !song.isFavorite);
                  ref.read(libraryRevisionProvider.notifier).bump();
                },
                icon: Icon(
                  song.isFavorite
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  size: 18,
                  color: song.isFavorite
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String songDisplayTitle(rust.SongRow song) {
  final title = song.title?.trim();
  return (title == null || title.isEmpty) ? song.fileName : title;
}

String _duration(int milliseconds) {
  final duration = Duration(milliseconds: milliseconds);
  final minutes = duration.inMinutes;
  final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}

class _Cover extends StatelessWidget {
  const _Cover({this.path});

  final String? path;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final file = path == null ? null : File(path!);
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: 44,
        height: 44,
        child: file != null && file.existsSync()
            ? Image.file(file, fit: BoxFit.cover)
            : Container(
                color: theme.colorScheme.primaryContainer.withValues(
                  alpha: 0.5,
                ),
                child: Icon(
                  Icons.music_note_rounded,
                  size: 20,
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              ),
      ),
    );
  }
}

class SongListPage extends ConsumerStatefulWidget {
  const SongListPage({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    this.searchable = true,
    this.initialSort = 'title',
    this.favoriteOnly = false,
    this.emptyTitle = 'No tracks yet',
    this.emptyMessage =
        'Import music or add a folder to build your local library.',
    this.actions = const [],
  });

  final String eyebrow;
  final String title;
  final String subtitle;
  final bool searchable;
  final String initialSort;
  final bool favoriteOnly;
  final String emptyTitle;
  final String emptyMessage;
  final List<Widget> actions;

  @override
  ConsumerState<SongListPage> createState() => _SongListPageState();
}

class _SongListPageState extends ConsumerState<SongListPage> {
  late String _sort = widget.initialSort;
  String _search = '';
  final int _limit = 200;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = SongsQuery(
      search: _search.trim().isEmpty ? null : _search.trim(),
      sort: _sort,
      favoriteOnly: widget.favoriteOnly,
      limit: _limit,
    );
    final page = ref.watch(songsProvider(query));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          eyebrow: widget.eyebrow,
          title: widget.title,
          subtitle: widget.subtitle,
          actions: widget.actions,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 0, 28, 10),
          child: Row(
            children: [
              if (widget.searchable)
                Expanded(
                  child: TextField(
                    onChanged: (value) => setState(() => _search = value),
                    decoration: InputDecoration(
                      hintText: context.tr('Search titles, artists, albums…'),
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      isDense: true,
                      filled: true,
                      fillColor: theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.35),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                )
              else
                const Spacer(),
              const SizedBox(width: 12),
              PopupMenuButton<String>(
                tooltip: context.tr('Sort'),
                initialValue: _sort,
                onSelected: (value) => setState(() => _sort = value),
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'title',
                    child: Text(context.tr('Title')),
                  ),
                  PopupMenuItem(
                    value: 'artist',
                    child: Text(context.tr('Artist')),
                  ),
                  PopupMenuItem(
                    value: 'album',
                    child: Text(context.tr('Album')),
                  ),
                  PopupMenuItem(
                    value: 'added',
                    child: Text(context.tr('Recently added')),
                  ),
                  PopupMenuItem(
                    value: 'updated',
                    child: Text(context.tr('Recently edited')),
                  ),
                  PopupMenuItem(value: 'year', child: Text(context.tr('Year'))),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    color: theme.colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.35,
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.sort_rounded, size: 18),
                      const SizedBox(width: 6),
                      Text(context.tr(_sortLabel(_sort))),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: page.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: EmptyState(
                  icon: Icons.error_outline_rounded,
                  title: context.tr('Library unavailable'),
                  message: '$error',
                ),
              ),
            ),
            data: (data) {
              if (data.items.isEmpty) {
                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(28, 10, 28, 40),
                  child: Container(
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: EmptyState(
                      icon: Icons.library_music_outlined,
                      title: context.tr(widget.emptyTitle),
                      message: context.tr(widget.emptyMessage),
                    ),
                  ),
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(30, 0, 30, 6),
                    child: Text(
                      context.trArgs('{count} tracks', {'count': data.total}),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                      itemCount: data.items.length,
                      itemBuilder: (context, index) =>
                          SongTile(song: data.items[index]),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  String _sortLabel(String value) => switch (value) {
    'artist' => 'Artist',
    'album' => 'Album',
    'added' => 'Added',
    'updated' => 'Edited',
    'year' => 'Year',
    _ => 'Title',
  };
}
