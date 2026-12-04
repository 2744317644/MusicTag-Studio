import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../src/rust/api.dart' as rust;

/// Abstraction over the Rust engine so widgets and tests do not talk to FFI
/// directly. Phase 2+ will grow this surface (read/write tags, artwork, batch).
abstract interface class CoreEngine {
  rust.CoreInfo get info;

  List<rust.FormatInfo> get formats;

  List<String> get acceptedExtensions;

  Future<rust.AudioProbe> probe(String path);

  /// Current size/mtime/sha256, used to detect external edits before writing.
  Future<rust.FileSnapshotInfo> inspectFile(String path);

  /// Apply a verified tag/artwork edit. Only fields in [request] are touched.
  Future<rust.TagEditResult> saveTagEdit(rust.TagEditRequest request);

  /// Raw bytes of one embedded picture, for previews.
  Future<Uint8List> readArtwork(String path, int index);

  rust.StorageSelfTest runStorageSelfTest();
}

/// Production implementation backed by the generated flutter_rust_bridge API.
class RustCoreEngine implements CoreEngine {
  const RustCoreEngine();

  @override
  rust.CoreInfo get info => rust.coreInfo();

  @override
  List<rust.FormatInfo> get formats => rust.formatCatalog();

  @override
  List<String> get acceptedExtensions => rust.acceptedExtensions();

  @override
  Future<rust.AudioProbe> probe(String path) => rust.probeAudioFile(path: path);

  @override
  Future<rust.FileSnapshotInfo> inspectFile(String path) =>
      rust.inspectFile(path: path);

  @override
  Future<rust.TagEditResult> saveTagEdit(rust.TagEditRequest request) =>
      rust.saveTagEdit(request: request);

  @override
  Future<Uint8List> readArtwork(String path, int index) =>
      rust.readArtwork(path: path, index: index);

  @override
  rust.StorageSelfTest runStorageSelfTest() => rust.runStorageSelfTest();
}

final coreEngineProvider = Provider<CoreEngine>(
  (ref) => const RustCoreEngine(),
);

final coreInfoProvider = Provider<rust.CoreInfo?>((ref) {
  try {
    return ref.watch(coreEngineProvider).info;
  } catch (_) {
    return null;
  }
});

final engineFormatsProvider = Provider<List<rust.FormatInfo>>((ref) {
  try {
    return ref.watch(coreEngineProvider).formats;
  } catch (_) {
    return const [];
  }
});

/// Captured once during startup; null means the engine loaded successfully.
final engineInitErrorProvider = Provider<Object?>((ref) => null);
