import 'package:flutter/material.dart';

import '../shared/empty_state.dart';
import '../shared/page_header.dart';

class CollectionPlaceholderPage extends StatelessWidget {
  const CollectionPlaceholderPage._({
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.emptyTitle,
    required this.emptyMessage,
  });

  const CollectionPlaceholderPage.albums()
      : this._(
          eyebrow: 'Collection',
          title: 'Albums',
          subtitle:
              'Releases grouped from your indexed tracks, with cover art first.',
          icon: Icons.album_outlined,
          emptyTitle: 'No albums yet',
          emptyMessage:
              'Albums are aggregated from indexed tracks by album artist and '
              'album title. This view activates with the library index in '
              'Phase 3.',
        );

  const CollectionPlaceholderPage.artists()
      : this._(
          eyebrow: 'Collection',
          title: 'Artists',
          subtitle: 'Every performing and album artist in your collection.',
          icon: Icons.person_outline_rounded,
          emptyTitle: 'No artists yet',
          emptyMessage:
              'Artist aggregation, sorting and filtering arrive together with '
              'the library index in Phase 3.',
        );

  const CollectionPlaceholderPage.genres()
      : this._(
          eyebrow: 'Collection',
          title: 'Genres',
          subtitle: 'Browse your collection by style.',
          icon: Icons.category_outlined,
          emptyTitle: 'No genres yet',
          emptyMessage:
              'Genres are read from real tags. The indexed genre view is part '
              'of Phase 3.',
        );

  const CollectionPlaceholderPage.folders()
      : this._(
          eyebrow: 'Collection',
          title: 'Folders',
          subtitle: 'Navigate your music the way it is stored on disk.',
          icon: Icons.folder_outlined,
          emptyTitle: 'No folders indexed',
          emptyMessage:
              'Folder roots will be registered with the library index in '
              'Phase 3, including persistent Android SAF and iOS security-scoped '
              'bookmarks.',
        );

  const CollectionPlaceholderPage.recentlyAdded()
      : this._(
          eyebrow: 'Collection',
          title: 'Recently Added',
          subtitle: 'The newest files discovered by your library scans.',
          icon: Icons.new_releases_outlined,
          emptyTitle: 'Nothing added yet',
          emptyMessage:
              'Import files to inspect them today. Scan history and recently '
              'added ordering are part of Phase 3.',
        );

  const CollectionPlaceholderPage.recentlyEdited()
      : this._(
          eyebrow: 'Collection',
          title: 'Recently Edited',
          subtitle: 'A local trail of every tag write, newest first.',
          icon: Icons.edit_note_outlined,
          emptyTitle: 'No edit history yet',
          emptyMessage:
              'Every verified write will be recorded in the local edit history '
              'from Phase 4 onward.',
        );

  const CollectionPlaceholderPage.favorites()
      : this._(
          eyebrow: 'Collection',
          title: 'Favorites',
          subtitle: 'The tracks and albums you keep coming back to.',
          icon: Icons.favorite_outline_rounded,
          emptyTitle: 'No favorites yet',
          emptyMessage:
              'Favorites are stored in the local SQLite database from Phase 3 '
              'onward.',
        );

  final String eyebrow;
  final String title;
  final String subtitle;
  final IconData icon;
  final String emptyTitle;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(eyebrow: eyebrow, title: title, subtitle: subtitle),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 40),
            child: Column(
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.25,
                    ),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: EmptyState(
                    icon: icon,
                    title: emptyTitle,
                    message: emptyMessage,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.schedule_rounded,
                      size: 15,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Planned for Phase 3 · local SQLite index',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
