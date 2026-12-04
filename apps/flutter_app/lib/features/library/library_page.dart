import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/engine/core_engine.dart';
import '../shared/empty_state.dart';
import '../shared/page_header.dart';
import 'import_actions.dart';

class LibraryPage extends ConsumerWidget {
  const LibraryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final accepted = ref.watch(coreEngineProvider).acceptedExtensions;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          eyebrow: 'Collection',
          title: 'All Songs',
          subtitle:
              '0 tracks indexed. Scanning and incremental updates are built in '
              'Phase 3.',
          actions: [
            FilledButton.icon(
              onPressed: () => pickAndInspectAudio(context, ref),
              icon: const Icon(Icons.upload_file_rounded, size: 18),
              label: const Text('Import music'),
            ),
            OutlinedButton.icon(
              onPressed: () => pickMusicFolder(context, ref),
              icon: const Icon(Icons.create_new_folder_outlined, size: 18),
              label: const Text('Add folder'),
            ),
          ],
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.35,
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.search_rounded,
                        size: 20,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          enabled: false,
                          decoration: InputDecoration(
                            hintText: 'Search titles, artists, albums…',
                            hintStyle: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            border: InputBorder.none,
                            isDense: true,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primaryContainer.withValues(
                            alpha: 0.55,
                          ),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Phase 3',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onPrimaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Container(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.25,
                    ),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: EmptyState(
                    icon: Icons.library_music_outlined,
                    title: 'No indexed songs yet',
                    message:
                        'You can already open single files with the engine and '
                        'read their real tags. The persistent library index, '
                        'sorting and search are the next milestone.\n\n'
                        'Supported formats: ${accepted.map((e) => e.toUpperCase()).join(' · ')}',
                    actions: [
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
