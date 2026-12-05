import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Copies platform document handles into app-managed storage so the Rust
/// engine can read and write a real filesystem path.
///
/// Android SAF grants access to a `content://` document, not a path. iOS
/// returns security-scoped URLs that may expire when the picker closes. Both
/// platforms therefore import a managed copy; the original file is never
/// modified by the tag engine.
abstract interface class MobileFileBridge {
  bool get isSupported;

  Future<List<String>> copyFiles({
    required List<Uri> uris,
    required String targetDir,
  });

  Future<List<String>> copyDirectory({
    required Uri uri,
    required String targetDir,
  });
}

class MethodChannelMobileFileBridge implements MobileFileBridge {
  const MethodChannelMobileFileBridge({this.isSupportedOverride});

  final bool? isSupportedOverride;

  static const channel = MethodChannel('com.musictagstudio.mobile_file_bridge');

  @override
  bool get isSupported =>
      isSupportedOverride ?? (Platform.isAndroid || Platform.isIOS);

  @override
  Future<List<String>> copyFiles({
    required List<Uri> uris,
    required String targetDir,
  }) async {
    if (!isSupported) return const [];
    final paths = await channel.invokeListMethod<String>(
      'copyToManagedStorage',
      {
        'uris': uris.map((uri) => uri.toString()).toList(),
        'targetDir': targetDir,
      },
    );
    return paths ?? const [];
  }

  @override
  Future<List<String>> copyDirectory({
    required Uri uri,
    required String targetDir,
  }) async {
    if (!isSupported) return const [];
    final paths = await channel.invokeListMethod<String>(
      'copyDirectoryToManagedStorage',
      {'uri': uri.toString(), 'targetDir': targetDir},
    );
    return paths ?? const [];
  }
}

final mobileFileBridgeProvider = Provider<MobileFileBridge>(
  (ref) => const MethodChannelMobileFileBridge(),
);
