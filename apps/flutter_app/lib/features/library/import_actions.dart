import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/engine/core_engine.dart';
import '../../core/platform/file_access.dart';
import 'probe_details_dialog.dart';

/// Opens the platform picker, probes the first selected file through Rust and
/// displays the real metadata. Full library indexing is a later phase.
Future<void> pickAndInspectAudio(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final engine = ref.read(coreEngineProvider);
    final access = ref.read(fileAccessProvider);
    final files = await access.pickAudioFiles(engine.acceptedExtensions);
    if (files.isEmpty || !context.mounted) return;

    final selected = files.first;
    final localPath = selected.path;
    if (localPath == null) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'This platform returned a document URI without a filesystem path '
            '(${selected.uri}). SAF / security-scoped reading is wired up with '
            'library roots in Phase 3.',
          ),
          showCloseIcon: true,
        ),
      );
      return;
    }

    final probe = await engine.probe(localPath);
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => ProbeDetailsDialog(
        probe: probe,
        selectionCount: files.length,
      ),
    );
  } catch (error) {
    messenger.showSnackBar(
      SnackBar(
        content: Text('Could not read the selected file: $error'),
        showCloseIcon: true,
      ),
    );
  }
}

Future<void> pickMusicFolder(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final access = ref.read(fileAccessProvider);
    final directory = await access.pickDirectory();
    if (directory == null || !context.mounted) return;
    final displayPath = directory.isScheme('file')
        ? directory.toFilePath()
        : directory.toString();
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Folder selected'),
        content: Text(
          '$displayPath\n\n'
          'Folder scanning will be enabled together with the library index '
          '(Phase 3). For now, import individual files to inspect their tags.',
        ),
        actions: [
          FilledButton.tonal(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  } catch (error) {
    messenger.showSnackBar(
      SnackBar(content: Text('Could not open the folder picker: $error')),
    );
  }
}
