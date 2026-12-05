import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/library_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../src/rust/api.dart' as rust;

const _maxCoverBytes = 12 * 1024 * 1024;

/// Picks one image and applies it as the single front cover of [songs].
Future<bool> applyFrontCover(
  BuildContext context,
  WidgetRef ref,
  List<rust.SongRow> songs,
) async {
  if (songs.isEmpty) return false;
  final messenger = ScaffoldMessenger.of(context);
  final l10n = AppLocalizations.of(context);
  try {
    final file = await FilePicker.pickFile(type: FileType.image);
    if (file == null || !context.mounted) return false;

    final bytes = await file.xFile.readAsBytes();
    if (!context.mounted) return false;
    if (bytes.length > _maxCoverBytes) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            context.tr('Cover images must be 12 MB or smaller.'),
          ),
        ),
      );
      return false;
    }
    final mime = _mimeFor(file.name, bytes);
    if (mime == null) {
      messenger.showSnackBar(
        SnackBar(content: Text(context.tr('Choose a PNG or JPEG image.'))),
      );
      return false;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          context.trArgs('Set front cover on {count} file(s)?', {
            'count': songs.length,
          }),
        ),
        content: Text(
          context.tr(
            'Existing front covers are replaced; other artwork types are kept. Each file is written with its own verified transaction and backup.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(context.tr('Apply cover')),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return false;

    final repository = await ref.read(libraryRepositoryProvider.future);
    final location = await ref.read(libraryLocationProvider.future);
    final backupDir = Directory(location.artworkDir).parent.path;
    final paths = songs.map((song) => song.path).toList();

    final report = await repository.batchEdit(
      rust.BatchEditRequest(
        paths: paths,
        updates: const [],
        artwork: [
          rust.ArtworkEdit(
            op: 'set_front',
            index: 0,
            pictureType: 'CoverFront',
            mimeType: mime,
            description: 'Front cover',
            data: bytes,
          ),
        ],
        createBackup: true,
        backupDir: '$backupDir${Platform.pathSeparator}artwork-backups',
        dryRun: false,
      ),
    );
    await repository.importFiles(paths);
    ref.read(libraryRevisionProvider.notifier).bump();
    if (!context.mounted) return report.succeeded > 0;
    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(
          report.failed == 0
              ? context.tr('Front cover applied')
              : context.tr('Cover pass finished'),
        ),
        content: SizedBox(
          width: 560,
          child: Text(
            '${context.trArgs('{count} of {total} file(s) updated.', {
              'count': report.succeeded,
              'total': report.requested,
            })}\n\n'
            '${report.items.where((item) => !item.success).map((item) => '${item.path}: ${item.error ?? 'failed'}').join('\n')}',
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.tr('Done')),
          ),
        ],
      ),
    );
    return report.succeeded > 0;
  } catch (error) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          l10n.trArgs('Could not apply the cover: {error}', {
            'error': '$error',
          }),
        ),
      ),
    );
    return false;
  }
}

String? _mimeFor(String name, Uint8List bytes) {
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return 'image/png';
  }
  if (bytes.length >= 3 &&
      bytes[0] == 0xFF &&
      bytes[1] == 0xD8 &&
      bytes[2] == 0xFF) {
    return 'image/jpeg';
  }
  final lower = name.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
  return null;
}
