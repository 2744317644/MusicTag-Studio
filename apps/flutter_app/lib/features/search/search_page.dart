import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../library/import_actions.dart';
import '../shared/page_header.dart';

class SearchPage extends ConsumerWidget {
  const SearchPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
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
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  enabled: false,
                  decoration: InputDecoration(
                    hintText: 'Search titles, artists, albums, comments…',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixText: 'Local index · Phase 3',
                    filled: true,
                    fillColor: theme.colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.35),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                const _SearchLane(
                  icon: Icons.storage_rounded,
                  title: 'Local library search',
                  body:
                      'Multi-field search, sorting and filters over the indexed '
                      'SQLite library.',
                  phase: 'Phase 3',
                  available: false,
                ),
                const SizedBox(height: 12),
                const _SearchLane(
                  icon: Icons.cloud_outlined,
                  title: 'MusicBrainz + Cover Art Archive',
                  body:
                      'Search artist, release, recording and release group; '
                      'compare online candidates with your local tags.',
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
                const SizedBox(height: 26),
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.25,
                    ),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Need to look at a real file now?',
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'The Rust engine can already parse real audio files and '
                        'show every tag it finds.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 14),
                      FilledButton.tonalIcon(
                        onPressed: () => pickAndInspectAudio(context, ref),
                        icon: const Icon(Icons.file_open_outlined, size: 18),
                        label: const Text('Inspect a file'),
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
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.28),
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
            child: Icon(icon, size: 21, color: theme.colorScheme.onPrimaryContainer),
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
