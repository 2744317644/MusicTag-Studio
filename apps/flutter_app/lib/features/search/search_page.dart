import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/library_repository.dart';
import '../library/import_actions.dart';
import '../library/song_list.dart';
import '../shared/empty_state.dart';
import '../shared/page_header.dart';

class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trimmed = _query.trim();
    final results = trimmed.isEmpty
        ? null
        : ref.watch(songsProvider(SongsQuery(search: trimmed, limit: 100)));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PageHeader(
          eyebrow: 'Discover',
          title: 'Search',
          subtitle:
              'Find tracks in your local library first. Online metadata is an '
              'optional enhancement, never a requirement.',
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 0, 28, 14),
          child: TextField(
            autofocus: true,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: 'Search titles, artists, albums, file names…',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixText: 'Local index',
              filled: true,
              fillColor: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.35,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        Expanded(
          child: results == null
              ? _EmptySearch(onInspect: () => pickAndInspectAudio(context, ref))
              : results.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, _) => Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: EmptyState(
                        icon: Icons.error_outline_rounded,
                        title: 'Search failed',
                        message: '$error',
                      ),
                    ),
                  ),
                  data: (page) {
                    if (page.items.isEmpty) {
                      return Center(
                        child: EmptyState(
                          icon: Icons.search_off_rounded,
                          title: 'No matches for "$trimmed"',
                          message:
                              'Search covers titles, artists, albums and file '
                              'names in the local index.',
                        ),
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(30, 0, 30, 6),
                          child: Text(
                            '${page.total} result${page.total == 1 ? '' : 's'}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        Expanded(
                          child: ListView.builder(
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                            itemCount: page.items.length,
                            itemBuilder: (context, index) =>
                                SongTile(song: page.items[index]),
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
}

class _EmptySearch extends StatelessWidget {
  const _EmptySearch({required this.onInspect});

  final VoidCallback onInspect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(28, 4, 28, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.25,
              ),
              borderRadius: BorderRadius.circular(22),
            ),
            child: const EmptyState(
              icon: Icons.search_rounded,
              title: 'Search your library',
              message:
                  'Start typing to search titles, artists, albums and file '
                  'names. Everything is read from your local SQLite index.',
            ),
          ),
          const SizedBox(height: 16),
          const _SearchLane(
            icon: Icons.cloud_outlined,
            title: 'MusicBrainz + Cover Art Archive',
            body:
                'Search artist, release, recording and release group; compare '
                'online candidates with your local tags.',
            phase: 'Phase 5',
            available: false,
          ),
          const SizedBox(height: 12),
          const _SearchLane(
            icon: Icons.wifi_off_rounded,
            title: 'Offline by default',
            body:
                'Network failure will never block tag editing. All online '
                'providers can be disabled independently.',
            phase: 'Design rule',
            available: true,
          ),
          const SizedBox(height: 22),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonalIcon(
              onPressed: onInspect,
              icon: const Icon(Icons.file_open_outlined, size: 18),
              label: const Text('Inspect a file'),
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchLane extends StatelessWidget {
  const _SearchLane({
    required this.icon,
    required this.title,
    required this.body,
    required this.phase,
    required this.available,
  });

  final IconData icon;
  final String title;
  final String body;
  final String phase;
  final bool available;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.28,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              icon,
              size: 21,
              color: theme.colorScheme.onPrimaryContainer,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(title, style: theme.textTheme.titleSmall),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: available
                            ? const Color(0x332FBF71)
                            : theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        phase,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: available
                              ? const Color(0xFF1E7A47)
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  body,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
