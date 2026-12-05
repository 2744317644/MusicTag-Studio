import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/engine/core_engine.dart';
import '../../core/platform/file_access.dart';
import '../../core/platform/mobile_file_bridge.dart';
import '../../data/library_repository.dart';
import '../../src/rust/api.dart' as rust;
import 'probe_details_dialog.dart';

/// Picks audio files, indexes them in the local library, then opens the first
/// file so the user can inspect the exact metadata that came from disk.
///
/// Android SAF and iOS security-scoped handles are copied into app-managed
/// storage first. This keeps the original file untouched and gives the Rust
/// engine a real path for verified writes. The UI says explicitly when a
/// managed copy was imported.
Future<void> pickAndInspectAudio(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final engine = ref.read(coreEngineProvider);
    final access = ref.read(fileAccessProvider);
    final files = await access.pickAudioFiles(engine.acceptedExtensions);
    if (files.isEmpty || !context.mounted) return;

    final localPaths = files
        .map((file) => file.path)
        .whereType<String>()
        .toList(growable: true);
    var managedCopies = 0;
    final unresolved = files.where((file) => file.path == null).toList();
    if (unresolved.isNotEmpty) {
      final bridge = ref.read(mobileFileBridgeProvider);
      final location = await ref.read(libraryLocationProvider.future);
      if (!bridge.isSupported) {
        final uris = unresolved.map((file) => file.uri).join('\n');
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'The picker returned document URIs without filesystem paths:\n'
              '$uris\n\nManaged mobile imports are available on Android and '
              'iOS. Desktop builds use real filesystem paths.',
            ),
            showCloseIcon: true,
          ),
        );
        return;
      }
      if (!context.mounted) return;
      await Directory(location.importsDir).create(recursive: true);
      if (!context.mounted) return;
      final copied = await _runWithSpinner(
        context,
        'Importing ${unresolved.length} managed '
        '${unresolved.length == 1 ? 'copy' : 'copies'}…',
        () => bridge.copyFiles(
          uris: unresolved.map((file) => file.uri).toList(),
          targetDir: location.importsDir,
        ),
      );
      if (copied == null || !context.mounted) return;
      localPaths.addAll(copied);
      managedCopies = copied.length;
    }

    if (localPaths.isEmpty) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            managedCopies == 0
                ? 'No readable audio files were returned by the picker.'
                : 'The platform could not materialize the selected files.',
          ),
          showCloseIcon: true,
        ),
      );
      return;
    }

    final repository = await ref.read(libraryRepositoryProvider.future);
    if (!context.mounted) return;
    final report = await _runWithProgress(
      context,
      'Indexing ${localPaths.length} file'
      '${localPaths.length == 1 ? '' : 's'}…',
      () => repository.importFiles(localPaths),
    );
    if (report == null || !context.mounted) return;
    ref.read(libraryRevisionProvider.notifier).bump();

    await showDialog<void>(
      context: context,
      builder: (_) => LibraryScanDialog(report: report),
    );
    if (!context.mounted) return;
    if (managedCopies > 0) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Imported $managedCopies managed '
            '${managedCopies == 1 ? 'copy' : 'copies'}. The original files '
            'were not modified.',
          ),
          showCloseIcon: true,
        ),
      );
    }

    try {
      final probe = await engine.probe(localPaths.first);
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) =>
            ProbeDetailsDialog(probe: probe, selectionCount: files.length),
      );
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Indexed, but could not read the selected file: $error',
          ),
          showCloseIcon: true,
        ),
      );
    }
  } catch (error) {
    messenger.showSnackBar(
      SnackBar(
        content: Text('Could not import the selected files: $error'),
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
    if (!directory.isScheme('file')) {
      final bridge = ref.read(mobileFileBridgeProvider);
      if (!bridge.isSupported) {
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Folder access'),
            content: Text(
              '$directory\n\n'
              'This platform returned a document-tree URI. Managed folder '
              'imports are available on Android and iOS. Desktop builds use a '
              'real filesystem path.',
            ),
            actions: [
              FilledButton.tonal(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('OK'),
              ),
            ],
          ),
        );
        return;
      }

      final location = await ref.read(libraryLocationProvider.future);
      if (!context.mounted) return;
      final targetDir =
          '${location.importsDir}${Platform.pathSeparator}folders'
          '${Platform.pathSeparator}${DateTime.now().millisecondsSinceEpoch}';
      await Directory(targetDir).create(recursive: true);
      if (!context.mounted) return;
      final copied = await _runWithSpinner(
        context,
        'Importing a managed copy of the selected folder…',
        () => bridge.copyDirectory(uri: directory, targetDir: targetDir),
      );
      if (copied == null || !context.mounted) return;
      if (copied.isEmpty) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('No readable audio files were found in that folder.'),
            showCloseIcon: true,
          ),
        );
        return;
      }

      final repository = await ref.read(libraryRepositoryProvider.future);
      if (!context.mounted) return;
      final report = await _runWithProgress(
        context,
        'Indexing ${copied.length} managed '
        '${copied.length == 1 ? 'file' : 'files'}…',
        () => repository.importFiles(copied),
      );
      if (report == null || !context.mounted) return;
      ref.read(libraryRevisionProvider.notifier).bump();
      await showDialog<void>(
        context: context,
        builder: (_) => LibraryScanDialog(report: report),
      );
      if (!context.mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Imported ${copied.length} managed '
            '${copied.length == 1 ? 'copy' : 'copies'} from that folder. The '
            'original files were not modified.',
          ),
          showCloseIcon: true,
        ),
      );
      return;
    }

    final rootPath = directory.toFilePath();
    final repository = await ref.read(libraryRepositoryProvider.future);
    if (!context.mounted) return;
    final report = await _runWithProgress(
      context,
      'Scanning ${directory.path}…',
      () => repository.scanFolder(rootPath),
    );
    if (report == null || !context.mounted) return;
    ref.read(libraryRevisionProvider.notifier).bump();
    await showDialog<void>(
      context: context,
      builder: (_) => LibraryScanDialog(report: report),
    );
  } catch (error) {
    messenger.showSnackBar(
      SnackBar(
        content: Text('Could not scan the folder: $error'),
        showCloseIcon: true,
      ),
    );
  }
}

Future<T?> _runWithSpinner<T>(
  BuildContext context,
  String message,
  Future<T> Function() task,
) async {
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ProgressDialog(message: message),
  );
  await Future<void>.delayed(const Duration(milliseconds: 120));
  try {
    return await task();
  } finally {
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).maybePop();
    }
  }
}

Future<rust.LibraryScanReport?> _runWithProgress(
  BuildContext context,
  String message,
  Future<rust.LibraryScanReport> Function() task,
) async {
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ProgressDialog(message: message),
  );
  await Future<void>.delayed(const Duration(milliseconds: 120));
  try {
    return await task();
  } finally {
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).maybePop();
    }
  }
}

class _ProgressDialog extends StatelessWidget {
  const _ProgressDialog({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      content: Row(
        children: [
          const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
          const SizedBox(width: 16),
          Expanded(child: Text(message)),
        ],
      ),
    );
  }
}

/// Real scan/import results, not a simulated progress bar.
class LibraryScanDialog extends StatelessWidget {
  const LibraryScanDialog({super.key, required this.report});

  final rust.LibraryScanReport report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final failed = report.failed > 0 || report.errors.isNotEmpty;
    return AlertDialog(
      title: Row(
        children: [
          Icon(
            failed ? Icons.warning_amber_rounded : Icons.check_circle_rounded,
            color: failed ? theme.colorScheme.error : theme.colorScheme.primary,
          ),
          const SizedBox(width: 10),
          Text(failed ? 'Scan finished with issues' : 'Library updated'),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(
              report.rootPath,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                _Stat(label: 'Scanned', value: report.scanned),
                _Stat(label: 'Added', value: report.added),
                _Stat(label: 'Updated', value: report.updated),
                _Stat(label: 'Skipped', value: report.skipped),
                if (report.removed > 0)
                  _Stat(label: 'Removed', value: report.removed),
                if (report.failed > 0)
                  _Stat(label: 'Failed', value: report.failed),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Finished in ${report.durationMs} ms.',
              style: theme.textTheme.bodySmall,
            ),
            if (report.errors.isNotEmpty) ...[
              const SizedBox(height: 14),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 170),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final error in report.errors.take(12))
                        Text('• $error', style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        FilledButton.tonal(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        '$label $value',
        style: theme.textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
