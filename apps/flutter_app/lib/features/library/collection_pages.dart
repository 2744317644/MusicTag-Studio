import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/library_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../src/rust/api.dart' as rust;
import '../shared/empty_state.dart';
import '../shared/page_header.dart';
import 'import_actions.dart';
import 'song_list.dart';

class AlbumsPage extends ConsumerWidget {
  const AlbumsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final albums = ref.watch(albumsProvider);
    return _CollectionScaffold(
      eyebrow: context.tr('Collection'),
      title: context.tr('Albums'),
      subtitle: context.tr(
        'Releases grouped from your indexed tracks, cover art first.',
      ),
      child: albums.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _ErrorState(error: '$error'),
        data: (rows) {
          if (rows.isEmpty) {
            return _Empty(
              icon: Icons.album_outlined,
              title: context.tr('No albums yet'),
              message: context.tr(
                'Import tagged tracks and they will be grouped into albums '
                'by album title and album artist.',
              ),
            );
          }
          return GridView.builder(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 36),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 210,
              mainAxisSpacing: 16,
              crossAxisSpacing: 16,
              childAspectRatio: 0.78,
            ),
            itemCount: rows.length,
            itemBuilder: (context, index) => _AlbumCard(album: rows[index]),
          );
        },
      ),
    );
  }
}

class _AlbumCard extends StatelessWidget {
  const _AlbumCard({required this.album});

  final rust.AlbumRow album;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cover = album.coverPath == null ? null : File(album.coverPath!);
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => context.push('/albums/${album.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: cover != null && cover.existsSync()
                  ? Image.file(cover, fit: BoxFit.cover, width: double.infinity)
                  : Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            theme.colorScheme.primaryContainer,
                            theme.colorScheme.tertiaryContainer,
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      child: Icon(
                        Icons.album_rounded,
                        size: 60,
                        color: theme.colorScheme.onPrimaryContainer.withValues(
                          alpha: 0.45,
                        ),
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            album.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            [
              album.albumArtist,
              '${album.trackCount} track${album.trackCount == 1 ? '' : 's'}',
              if (album.year != null) '${album.year}',
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class AlbumDetailPage extends ConsumerWidget {
  const AlbumDetailPage({super.key, required this.albumId});

  final int albumId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tracks = ref.watch(albumTracksProvider(albumId));
    final albums =
        ref.watch(albumsProvider).asData?.value ?? const <rust.AlbumRow>[];
    final album = albums.where((album) => album.id == albumId).firstOrNull;

    return _CollectionScaffold(
      eyebrow: context.tr('Album'),
      title: album?.title ?? context.tr('Album'),
      subtitle: album == null
          ? context.tr('Tracks indexed for this release.')
          : '${album.albumArtist} · ${album.trackCount} tracks',
      leading: IconButton(
        tooltip: context.tr('Back to albums'),
        onPressed: () => context.go('/albums'),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      child: tracks.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _ErrorState(error: '$error'),
        data: (rows) {
          if (rows.isEmpty) {
            return _Empty(
              icon: Icons.music_off_outlined,
              title: context.tr('No tracks'),
              message: context.tr('This album has no indexed tracks.'),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
            itemCount: rows.length,
            itemBuilder: (context, index) =>
                SongTile(song: rows[index], showAlbum: false),
          );
        },
      ),
    );
  }
}

class ArtistsPage extends ConsumerWidget {
  const ArtistsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final artists = ref.watch(artistsProvider);
    return _CollectionScaffold(
      eyebrow: context.tr('Collection'),
      title: context.tr('Artists'),
      subtitle: context.tr(
        'Every performing and album artist in your collection.',
      ),
      child: artists.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _ErrorState(error: '$error'),
        data: (rows) {
          if (rows.isEmpty) {
            return _Empty(
              icon: Icons.person_outline_rounded,
              title: context.tr('No artists yet'),
              message: context.tr(
                'Artists appear after you import tagged tracks.',
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 36),
            itemCount: rows.length,
            separatorBuilder: (context, index) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final artist = rows[index];
              return _AggregateTile(
                icon: Icons.person_rounded,
                title: artist.name,
                subtitle:
                    '${artist.trackCount} tracks · ${artist.albumCount} albums',
                onTap: () => _showTracks(context, ref, artist.name),
              );
            },
          );
        },
      ),
    );
  }
}

class GenresPage extends ConsumerWidget {
  const GenresPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final genres = ref.watch(genresProvider);
    return _CollectionScaffold(
      eyebrow: context.tr('Collection'),
      title: context.tr('Genres'),
      subtitle: context.tr('Browse your collection by style.'),
      child: genres.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _ErrorState(error: '$error'),
        data: (rows) {
          if (rows.isEmpty) {
            return _Empty(
              icon: Icons.category_outlined,
              title: context.tr('No genres yet'),
              message: context.tr(
                'Genres are read from real tags during library scans.',
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 36),
            itemCount: rows.length,
            separatorBuilder: (context, index) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final genre = rows[index];
              return _AggregateTile(
                icon: Icons.category_rounded,
                title: genre.name,
                subtitle:
                    '${genre.trackCount} track${genre.trackCount == 1 ? '' : 's'}',
                onTap: () => _showTracks(context, ref, genre.name),
              );
            },
          );
        },
      ),
    );
  }
}

class FoldersPage extends ConsumerWidget {
  const FoldersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final folders = ref.watch(foldersProvider);
    return _CollectionScaffold(
      eyebrow: context.tr('Collection'),
      title: context.tr('Folders'),
      subtitle: context.tr('Navigate your music the way it is stored on disk.'),
      actions: [
        OutlinedButton.icon(
          onPressed: () => pickMusicFolder(context, ref),
          icon: const Icon(Icons.create_new_folder_outlined, size: 18),
          label: Text(context.tr('Add folder')),
        ),
      ],
      child: folders.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _ErrorState(error: '$error'),
        data: (rows) {
          if (rows.isEmpty) {
            return _Empty(
              icon: Icons.folder_outlined,
              title: context.tr('No folders indexed'),
              message: context.tr(
                'Add a music folder to scan it. Android SAF and iOS '
                'security-scoped bookmarks are wired in the platform phase.',
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 36),
            itemCount: rows.length,
            separatorBuilder: (context, index) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final folder = rows[index];
              return _AggregateTile(
                icon: Icons.folder_rounded,
                title: folder.path,
                subtitle: '${folder.fileCount} files · local index',
                onTap: () => _showTracksPath(context, ref, folder),
                onRemove: () async {
                  final repository = await ref.read(
                    libraryRepositoryProvider.future,
                  );
                  repository.removeFolder(folder.id);
                  ref.read(libraryRevisionProvider.notifier).bump();
                },
              );
            },
          );
        },
      ),
    );
  }
}

class RecentlyAddedPage extends StatelessWidget {
  const RecentlyAddedPage({super.key});

  @override
  Widget build(BuildContext context) => SongListPage(
    eyebrow: context.tr('Collection'),
    title: context.tr('Recently Added'),
    subtitle: context.tr('The newest files discovered by your library scans.'),
    initialSort: 'added',
    searchable: false,
  );
}

class RecentlyEditedPage extends StatelessWidget {
  const RecentlyEditedPage({super.key});

  @override
  Widget build(BuildContext context) => SongListPage(
    eyebrow: context.tr('Collection'),
    title: context.tr('Recently Edited'),
    subtitle: context.tr('A local trail of every tag write, newest first.'),
    initialSort: 'updated',
    searchable: false,
  );
}

class FavoritesPage extends StatelessWidget {
  const FavoritesPage({super.key});

  @override
  Widget build(BuildContext context) => SongListPage(
    eyebrow: context.tr('Collection'),
    title: context.tr('Favorites'),
    subtitle: context.tr('The tracks you keep coming back to.'),
    favoriteOnly: true,
    searchable: false,
    emptyTitle: context.tr('No favorites yet'),
    emptyMessage: context.tr('Tap the heart on any track to save it here.'),
  );
}

class _CollectionScaffold extends StatelessWidget {
  const _CollectionScaffold({
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    required this.child,
    this.actions = const [],
    this.leading,
  });

  final String eyebrow;
  final String title;
  final String subtitle;
  final Widget child;
  final List<Widget> actions;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          eyebrow: eyebrow,
          title: title,
          subtitle: subtitle,
          actions: [?leading, ...actions],
        ),
        Expanded(child: child),
      ],
    );
  }
}

class _AggregateTile extends StatelessWidget {
  const _AggregateTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.onRemove,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest
                .withValues(alpha: 0.25),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Icon(icon, size: 22),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (onRemove != null)
                IconButton(
                  tooltip: 'Remove folder from index',
                  onPressed: onRemove,
                  icon: const Icon(Icons.delete_outline_rounded, size: 19),
                )
              else
                const Icon(Icons.chevron_right_rounded, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _showTracks(
  BuildContext context,
  WidgetRef ref,
  String search,
) async {
  final repository = await ref.read(libraryRepositoryProvider.future);
  final page = repository.songs(search: search, limit: 100);
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.65,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
        itemCount: page.items.length,
        itemBuilder: (context, index) => SongTile(song: page.items[index]),
      ),
    ),
  );
}

Future<void> _showTracksPath(
  BuildContext context,
  WidgetRef ref,
  rust.FolderRow folder,
) async {
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(context.tr('Folder')),
      content: SelectableText(folder.path),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.tr('Close')),
        ),
      ],
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(28, 0, 28, 36),
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest
              .withValues(alpha: 0.25),
          borderRadius: BorderRadius.circular(24),
        ),
        child: EmptyState(icon: icon, title: title, message: message),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.error});

  final String error;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: EmptyState(
        icon: Icons.error_outline_rounded,
        title: 'Could not load the library',
        message: error,
      ),
    ),
  );
}
