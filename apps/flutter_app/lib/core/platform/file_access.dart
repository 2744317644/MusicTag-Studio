import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A user-selected file. The [uri] is the platform handle; [path] is only
/// available when the picked resource is a plain file (desktop). Android SAF
/// document URIs need a dedicated document bridge before the Rust engine can
/// read them, which is part of the library-root work.
class PickedAudioFile {
  const PickedAudioFile({
    required this.uri,
    required this.name,
    this.path,
    this.sizeBytes,
  });

  final Uri uri;
  final String name;
  final String? path;
  final int? sizeBytes;
}

abstract interface class PlatformFileAccess {
  Future<List<PickedAudioFile>> pickAudioFiles(List<String> extensions);

  /// Returns a file URI on desktop and a `content://` tree URI on Android.
  Future<Uri?> pickDirectory();
}

class FilePickerPlatformFileAccess implements PlatformFileAccess {
  const FilePickerPlatformFileAccess();

  @override
  Future<List<PickedAudioFile>> pickAudioFiles(List<String> extensions) async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: extensions,
      dialogTitle: 'Choose audio files',
    );
    return files
        .map(
          (file) => PickedAudioFile(
            uri: file.uri,
            name: file.name,
            path: file.path,
            sizeBytes: file.lengthSync(),
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<Uri?> pickDirectory() async {
    try {
      return await FilePicker.pickDirectory(
        dialogTitle: 'Choose a music folder',
      );
    } catch (_) {
      // Directory picking is not available on every platform; the caller
      // reports the limitation instead of crashing.
      return null;
    }
  }
}

final fileAccessProvider = Provider<PlatformFileAccess>(
  (ref) => const FilePickerPlatformFileAccess(),
);
