import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/formatters.dart';
import '../../data/library_repository.dart';
import 'import_actions.dart';
import 'song_list.dart';

class LibraryPage extends ConsumerWidget {
  const LibraryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(statsProvider);
    final subtitle = stats.when(
      data: (value) {
        if (value.trackCount == 0) {
          return 'Your local index is empty. Import files or scan a folder.';
        }
        return '${value.trackCount} tracks · ${formatBytes(value.totalBytes)} '
            'indexed locally';
      },
      loading: () => 'Reading your local index…',
      error: (_, _) => 'Your local index could not be opened.',
    );

    return SongListPage(
      eyebrow: 'Collection',
      title: 'All Songs',
      subtitle: subtitle,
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
      emptyTitle: 'No indexed songs yet',
      emptyMessage:
          'Import music files or add a folder to build the local SQLite '
          'library. Nothing is uploaded, and the index can always be rebuilt '
          'from your files.',
    );
  }
}
