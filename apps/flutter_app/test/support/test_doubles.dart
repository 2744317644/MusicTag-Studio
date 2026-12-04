import 'dart:typed_data';

import 'package:music_tag_studio/core/engine/core_engine.dart';
import 'package:music_tag_studio/core/platform/file_access.dart';
import 'package:music_tag_studio/src/rust/api.dart' as rust;

const fakeCoreInfo = rust.CoreInfo(
  version: '1.2.3',
  engine: 'flutter_rust_bridge',
  platform: 'windows',
  architecture: 'x86_64',
  buildProfile: 'debug',
  supportedFormats: ['mp3', 'flac', 'm4a', 'ogg', 'opus', 'wav', 'ape', 'aac'],
);

const fakeFormats = [
  rust.FormatInfo(id: 'mp3', label: 'MP3', extensions: ['mp3']),
  rust.FormatInfo(id: 'flac', label: 'FLAC', extensions: ['flac']),
];

class FakeCoreEngine implements CoreEngine {
  @override
  rust.CoreInfo get info => fakeCoreInfo;

  @override
  List<rust.FormatInfo> get formats => fakeFormats;

  @override
  List<String> get acceptedExtensions => const ['mp3', 'flac'];

  @override
  Future<rust.AudioProbe> probe(String path) async {
    throw UnimplementedError('probe is not used by this test');
  }

  @override
  Future<rust.TagEditResult> saveTagEdit(rust.TagEditRequest request) async {
    throw UnimplementedError('saveTagEdit is not used by this test');
  }

  @override
  Future<Uint8List> readArtwork(String path, int index) async {
    throw UnimplementedError('readArtwork is not used by this test');
  }

  @override
  rust.StorageSelfTest runStorageSelfTest() {
    return rust.StorageSelfTest(
      passed: true,
      durationMs: BigInt.from(42),
      steps: const [
        rust.SelfTestStep(
          name: 'temp write',
          passed: true,
          detail: 'candidate written and hashed',
        ),
        rust.SelfTestStep(
          name: 'conflict guard',
          passed: true,
          detail: 'stale write rejected',
        ),
      ],
    );
  }
}

class FakePlatformFileAccess implements PlatformFileAccess {
  @override
  Future<List<PickedAudioFile>> pickAudioFiles(List<String> extensions) async {
    return const [];
  }

  @override
  Future<Uri?> pickDirectory() async => null;
}

rust.AudioProbe buildProbe({
  String fileName = 'sample.flac',
  List<String> warnings = const [],
}) {
  return rust.AudioProbe(
    path: 'C:\\Music\\$fileName',
    fileName: fileName,
    formatId: 'flac',
    formatLabel: 'FLAC',
    fileSize: BigInt.from(1048576),
    durationMs: BigInt.from(215000),
    overallBitrateKbps: 900,
    audioBitrateKbps: 880,
    sampleRateHz: 44100,
    bitDepth: 16,
    channels: 2,
    tagTypes: const ['Vorbis Comments'],
    primaryTagType: 'Vorbis Comments',
    title: 'Sample Track',
    artist: 'Sample Artist',
    album: 'Sample Album',
    albumArtist: 'Sample Album Artist',
    genre: 'Ambient',
    year: 2024,
    trackNumber: 3,
    trackTotal: 10,
    discNumber: 1,
    discTotal: 1,
    composer: 'Sample Composer',
    comment: 'A generated fixture',
    bpm: 96,
    isrc: 'USABC2400001',
    compilation: false,
    encoder: 'MusicTag Test',
    artwork: [
      rust.ArtworkInfo(
        index: 0,
        pictureType: 'Front cover',
        mimeType: 'image/png',
        description: 'cover',
        byteLength: BigInt.from(2048),
      ),
    ],
    extraTags: const [
      rust.TagPair(key: 'Custom', rawKey: 'CUSTOM', value: 'kept'),
    ],
    warnings: warnings,
  );
}
