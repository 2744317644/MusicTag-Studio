import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/formatters.dart';
import '../../data/library_repository.dart';
import '../../l10n/app_localizations.dart';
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
          return context.tr(
            'Your local index is empty. Import files or scan a folder.',
          );
        }
        return context.trArgs('{count} tracks · {size} indexed locally', {
          'count': value.trackCount,
          'size': formatBytes(value.totalBytes),
        });
      },
      loading: () => context.tr('Reading your local index…'),
      error: (_, _) => context.tr('Your local index could not be opened.'),
    );

    return SongListPage(
      eyebrow: context.tr('Collection'),
      title: context.tr('All Songs'),
      subtitle: subtitle,
      actions: [
        FilledButton.icon(
          onPressed: () => pickAndInspectAudio(context, ref),
          icon: const Icon(Icons.upload_file_rounded, size: 18),
          label: Text(context.tr('Import music')),
        ),
        OutlinedButton.icon(
          onPressed: () => pickMusicFolder(context, ref),
          icon: const Icon(Icons.create_new_folder_outlined, size: 18),
          label: Text(context.tr('Add folder')),
        ),
      ],
      emptyTitle: context.tr('No indexed songs yet'),
      emptyMessage: context.tr(
        'Import music files or add a folder to build the local SQLite '
        'library. Nothing is uploaded, and the index can always be rebuilt '
        'from your files.',
      ),
    );
  }
}
