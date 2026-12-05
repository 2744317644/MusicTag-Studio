import 'dart:typed_data';

import 'package:music_tag_studio/core/engine/core_engine.dart';
import 'package:music_tag_studio/core/platform/file_access.dart';
import 'package:music_tag_studio/data/library_repository.dart';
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
    final name = path.split(RegExp(r'[\\/]')).last;
    return buildProbe(fileName: name);
  }

  @override
  Future<rust.FileSnapshotInfo> inspectFile(String path) async {
    return rust.FileSnapshotInfo(
      path: path,
      size: BigInt.from(1048576),
      modifiedUnixMs: BigInt.from(1735689600000),
      sha256: 'a'.padRight(64, 'a'),
    );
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
  FakePlatformFileAccess({this.pickedFiles = const [], this.pickedDirectory});

  final List<PickedAudioFile> pickedFiles;
  final Uri? pickedDirectory;

  @override
  Future<List<PickedAudioFile>> pickAudioFiles(List<String> extensions) async {
    return pickedFiles;
  }

  @override
  Future<Uri?> pickDirectory() async => pickedDirectory;
}

final fakeSong = rust.SongRow(
  id: 7,
  path: 'C:\\Music\\Sample Artist\\Sample Album\\01 Sample Track.flac',
  fileName: '01 Sample Track.flac',
  formatId: 'flac',
  title: 'Sample Track',
  artist: 'Sample Artist',
  album: 'Sample Album',
  albumArtist: 'Sample Album Artist',
  genre: 'Ambient',
  year: 2024,
  trackNumber: 1,
  durationMs: 215000,
  bitrateKbps: 880,
  sampleRateHz: 44100,
  isFavorite: false,
  addedAt: BigInt.from(1735689600),
  updatedAt: BigInt.from(1735689600),
);

class FakeLibraryRepository implements LibraryRepository {
  FakeLibraryRepository({List<rust.SongRow>? songs})
    : _songs = List<rust.SongRow>.of(songs ?? [fakeSong]);

  final List<rust.SongRow> _songs;
  final Map<String, String> _cache = {};

  @override
  String? cacheGet(String key) => _cache[key];

  @override
  void cachePut(String key, String payload, {Duration ttl = Duration.zero}) {
    _cache[key] = payload;
  }

  @override
  int cacheClear(String prefix) {
    final keys = _cache.keys.where((key) => key.startsWith(prefix)).toList();
    for (final key in keys) {
      _cache.remove(key);
    }
    return keys.length;
  }

  @override
  Future<rust.LibraryScanReport> scanFolder(
    String rootPath, {
    bool force = false,
  }) async {
    return rust.LibraryScanReport(
      rootPath: rootPath,
      scanned: _songs.length,
      added: _songs.length,
      updated: 0,
      removed: 0,
      skipped: 0,
      failed: 0,
      durationMs: BigInt.from(12),
      errors: const [],
    );
  }

  @override
  Future<rust.LibraryScanReport> importFiles(List<String> paths) async {
    return rust.LibraryScanReport(
      rootPath: paths.isEmpty ? '' : paths.first,
      scanned: paths.length,
      added: paths.length,
      updated: 0,
      removed: 0,
      skipped: 0,
      failed: 0,
      durationMs: BigInt.from(12),
      errors: const [],
    );
  }

  @override
  rust.LibraryStats stats() {
    return rust.LibraryStats(
      trackCount: _songs.length,
      albumCount: _songs.isEmpty ? 0 : 1,
      artistCount: _songs.isEmpty ? 0 : 1,
      genreCount: _songs.isEmpty ? 0 : 1,
      totalBytes: BigInt.from(1048576 * _songs.length),
      favoriteCount: _songs.where((song) => song.isFavorite).length,
      lastScanAt: BigInt.from(1735689600),
    );
  }

  @override
  rust.SongPage songs({
    String? search,
    String sort = 'title',
    bool favoriteOnly = false,
    String? folderPrefix,
    int limit = 200,
    int offset = 0,
  }) {
    var rows = _songs.where((song) {
      if (favoriteOnly && !song.isFavorite) return false;
      if (folderPrefix != null &&
          folderPrefix.isNotEmpty &&
          !song.path.startsWith(folderPrefix)) {
        return false;
      }
      if (search == null || search.isEmpty) return true;
      final needle = search.toLowerCase();
      return [song.title, song.artist, song.album, song.fileName]
          .whereType<String>()
          .any((value) => value.toLowerCase().contains(needle));
    }).toList();
    if (sort == 'artist') {
      rows.sort((a, b) => (a.artist ?? '').compareTo(b.artist ?? ''));
    }
    return rust.SongPage(
      total: rows.length,
      items: rows.skip(offset).take(limit).toList(),
    );
  }

  @override
  List<rust.AlbumRow> albums() {
    if (_songs.isEmpty) return const [];
    return [
      rust.AlbumRow(
        id: 1,
        title: 'Sample Album',
        albumArtist: 'Sample Album Artist',
        trackCount: _songs.length,
        year: 2024,
      ),
    ];
  }

  @override
  List<rust.ArtistRow> artists() {
    if (_songs.isEmpty) return const [];
    return [
      rust.ArtistRow(
        id: 1,
        name: 'Sample Artist',
        trackCount: _songs.length,
        albumCount: 1,
      ),
    ];
  }

  @override
  List<rust.GenreRow> genres() {
    if (_songs.isEmpty) return const [];
    return [rust.GenreRow(id: 1, name: 'Ambient', trackCount: _songs.length)];
  }

  @override
  List<rust.FolderRow> folders() {
    if (_songs.isEmpty) return const [];
    return [
      rust.FolderRow(
        id: 1,
        path: 'C:\\Music\\Sample Artist\\Sample Album',
        fileCount: _songs.length,
      ),
    ];
  }

  @override
  List<rust.SongRow> albumTracks(int albumId) => _songs;

  @override
  bool setFavorite(int fileId, bool favorite) => favorite;

  @override
  bool removeFolder(int folderId) => true;

  @override
  rust.SongRow? song(int fileId) {
    return _songs.where((song) => song.id == fileId).firstOrNull;
  }

  @override
  Future<rust.BatchEditReport> batchEdit(rust.BatchEditRequest request) async {
    final items = [
      for (final path in request.paths)
        rust.BatchEditItem(
          path: path,
          success: true,
          diffs: [
            for (final update in request.updates)
              rust.TagDiff(
                field: update.field,
                before: '',
                after: update.values.join(', '),
              ),
          ],
          transactionId: request.dryRun ? null : 'fake-tx',
          sha256: request.dryRun ? null : 'f'.padRight(64, 'f'),
        ),
    ];
    return rust.BatchEditReport(
      dryRun: request.dryRun,
      requested: request.paths.length,
      succeeded: items.length,
      failed: 0,
      items: items,
    );
  }

  @override
  int recordEdit({
    required String filePath,
    required String transactionId,
    required String afterSha256,
    required String fieldsJson,
    String? backupPath,
  }) => 1;

  @override
  List<rust.EditHistoryEntry> editHistory({String? filePath, int limit = 50}) {
    return const [];
  }

  @override
  rust.HistoryUndoOutcome undoEdit(int historyId) {
    return rust.HistoryUndoOutcome(
      path: '/fake/song.mp3',
      sha256: 'f'.padRight(64, 'f'),
      bytesWritten: BigInt.zero,
    );
  }

  @override
  Future<rust.RenamePlan> planRenames({
    required List<int> fileIds,
    required String template,
    String? targetRoot,
  }) async {
    final items = [
      for (final id in fileIds)
        rust.RenamePlanItem(
          fileId: id,
          sourcePath: '/fake/$id.mp3',
          targetPath: '/fake/$template/$id.mp3',
          status: 'ready',
        ),
    ];
    return rust.RenamePlan(
      template: template,
      targetRoot: targetRoot ?? '/fake',
      items: items,
      ready: items.length,
      unchanged: 0,
      conflicts: 0,
      errors: 0,
    );
  }

  @override
  Future<rust.RenameReport> applyRenames({
    required List<int> fileIds,
    required String template,
    String? targetRoot,
  }) async {
    return rust.RenameReport(
      dryRun: false,
      requested: fileIds.length,
      renamed: fileIds.length,
      unchanged: 0,
      failed: 0,
      items: [
        for (final id in fileIds)
          rust.RenameResultItem(
            fileId: id,
            sourcePath: '/fake/$id.mp3',
            targetPath: '/fake/$template/$id.mp3',
            success: true,
            historyId: id,
          ),
      ],
    );
  }

  @override
  List<rust.RenameHistoryEntry> renameHistory({int limit = 50}) {
    return const [];
  }

  @override
  Future<rust.RenameHistoryEntry> undoRename(int historyId) async {
    return rust.RenameHistoryEntry(
      id: historyId,
      oldPath: '/fake/old.mp3',
      newPath: '/fake/new.mp3',
      createdAt: BigInt.from(1735689600),
      status: 'undone',
    );
  }

  @override
  Future<rust.NormalizeReport> normalize(rust.NormalizeRequest request) async {
    return rust.NormalizeReport(
      dryRun: request.dryRun,
      requested: request.paths.length,
      changed: 0,
      unchanged: request.paths.length,
      failed: 0,
      items: [
        for (final path in request.paths)
          rust.NormalizeItem(path: path, success: true, diffs: const []),
      ],
    );
  }
}

rust.AudioProbe buildProbe({
  String fileName = 'sample.flac',
  List<String> warnings = const [],
  bool withArtwork = true,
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
      if (withArtwork)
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
