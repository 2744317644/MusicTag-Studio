import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../src/rust/api.dart' as rust;

/// On-device location of the library database and its artwork cache.
class LibraryLocation {
  const LibraryLocation({
    required this.dbPath,
    required this.artworkDir,
    required this.backupDir,
    this.importsDir = '',
  });

  final String dbPath;
  final String artworkDir;
  final String backupDir;

  /// Sandbox folder used for managed copies of SAF / security-scoped files.
  final String importsDir;
}

/// Abstraction so widget tests can run without the Rust runtime.
abstract interface class LibraryRepository {
  Future<rust.LibraryScanReport> scanFolder(
    String rootPath, {
    bool force = false,
  });

  Future<rust.LibraryScanReport> importFiles(List<String> paths);

  rust.LibraryStats stats();

  rust.SongPage songs({
    String? search,
    String sort = 'title',
    bool favoriteOnly = false,
    String? folderPrefix,
    int limit = 200,
    int offset = 0,
  });

  List<rust.AlbumRow> albums();

  List<rust.ArtistRow> artists();

  List<rust.GenreRow> genres();

  List<rust.FolderRow> folders();

  List<rust.SongRow> albumTracks(int albumId);

  bool setFavorite(int fileId, bool favorite);

  bool removeFolder(int folderId);

  rust.SongRow? song(int fileId);

  Future<rust.BatchEditReport> batchEdit(rust.BatchEditRequest request);

  int recordEdit({
    required String filePath,
    required String transactionId,
    required String afterSha256,
    required String fieldsJson,
    String? backupPath,
  });

  List<rust.EditHistoryEntry> editHistory({String? filePath, int limit = 50});

  rust.HistoryUndoOutcome undoEdit(int historyId);

  Future<rust.RenamePlan> planRenames({
    required List<int> fileIds,
    required String template,
    String? targetRoot,
  });

  Future<rust.RenameReport> applyRenames({
    required List<int> fileIds,
    required String template,
    String? targetRoot,
  });

  List<rust.RenameHistoryEntry> renameHistory({int limit = 50});

  Future<rust.RenameHistoryEntry> undoRename(int historyId);

  Future<rust.NormalizeReport> normalize(rust.NormalizeRequest request);

  String? cacheGet(String key);

  void cachePut(String key, String payload, {Duration ttl = Duration.zero});

  int cacheClear(String prefix);
}

class RustLibraryRepository implements LibraryRepository {
  RustLibraryRepository(this.location);

  final LibraryLocation location;

  @override
  Future<rust.LibraryScanReport> scanFolder(
    String rootPath, {
    bool force = false,
  }) {
    return rust.libraryScan(
      dbPath: location.dbPath,
      rootPath: rootPath,
      artworkDir: location.artworkDir,
      force: force,
    );
  }

  @override
  Future<rust.LibraryScanReport> importFiles(List<String> paths) {
    return rust.libraryImportFiles(
      dbPath: location.dbPath,
      paths: paths,
      artworkDir: location.artworkDir,
    );
  }

  @override
  rust.LibraryStats stats() => rust.libraryStats(dbPath: location.dbPath);

  @override
  rust.SongPage songs({
    String? search,
    String sort = 'title',
    bool favoriteOnly = false,
    String? folderPrefix,
    int limit = 200,
    int offset = 0,
  }) {
    return rust.librarySongs(
      dbPath: location.dbPath,
      search: search,
      sort: sort,
      favoriteOnly: favoriteOnly,
      folderPrefix: folderPrefix,
      limit: limit,
      offset: offset,
    );
  }

  @override
  List<rust.AlbumRow> albums() => rust.libraryAlbums(dbPath: location.dbPath);

  @override
  List<rust.ArtistRow> artists() =>
      rust.libraryArtists(dbPath: location.dbPath);

  @override
  List<rust.GenreRow> genres() => rust.libraryGenres(dbPath: location.dbPath);

  @override
  List<rust.FolderRow> folders() =>
      rust.libraryFolders(dbPath: location.dbPath);

  @override
  List<rust.SongRow> albumTracks(int albumId) =>
      rust.libraryAlbumTracks(dbPath: location.dbPath, albumId: albumId);

  @override
  bool setFavorite(int fileId, bool favorite) => rust.librarySetFavorite(
    dbPath: location.dbPath,
    fileId: fileId,
    favorite: favorite,
  );

  @override
  bool removeFolder(int folderId) =>
      rust.libraryRemoveFolder(dbPath: location.dbPath, folderId: folderId);

  @override
  rust.SongRow? song(int fileId) =>
      rust.librarySong(dbPath: location.dbPath, fileId: fileId);

  @override
  Future<rust.BatchEditReport> batchEdit(rust.BatchEditRequest request) =>
      rust.batchEdit(request: request);

  @override
  int recordEdit({
    required String filePath,
    required String transactionId,
    required String afterSha256,
    required String fieldsJson,
    String? backupPath,
  }) {
    return rust
        .libraryRecordEdit(
          dbPath: location.dbPath,
          filePath: filePath,
          transactionId: transactionId,
          afterSha256: afterSha256,
          fieldsJson: fieldsJson,
          backupPath: backupPath,
        )
        .toInt();
  }

  @override
  List<rust.EditHistoryEntry> editHistory({String? filePath, int limit = 50}) {
    return rust.libraryEditHistory(
      dbPath: location.dbPath,
      filePath: filePath,
      limit: limit,
    );
  }

  @override
  rust.HistoryUndoOutcome undoEdit(int historyId) =>
      rust.libraryUndoEdit(dbPath: location.dbPath, historyId: historyId);

  @override
  Future<rust.RenamePlan> planRenames({
    required List<int> fileIds,
    required String template,
    String? targetRoot,
  }) {
    return rust.libraryPlanRenames(
      dbPath: location.dbPath,
      fileIds: fileIds,
      template: template,
      targetRoot: targetRoot,
    );
  }

  @override
  Future<rust.RenameReport> applyRenames({
    required List<int> fileIds,
    required String template,
    String? targetRoot,
  }) {
    return rust.libraryApplyRenames(
      dbPath: location.dbPath,
      fileIds: fileIds,
      template: template,
      targetRoot: targetRoot,
    );
  }

  @override
  List<rust.RenameHistoryEntry> renameHistory({int limit = 50}) {
    return rust.libraryRenameHistory(dbPath: location.dbPath, limit: limit);
  }

  @override
  Future<rust.RenameHistoryEntry> undoRename(int historyId) =>
      rust.libraryUndoRename(dbPath: location.dbPath, historyId: historyId);

  @override
  Future<rust.NormalizeReport> normalize(rust.NormalizeRequest request) =>
      rust.normalizeTags(request: request);

  @override
  String? cacheGet(String key) =>
      rust.onlineCacheGet(dbPath: location.dbPath, cacheKey: key);

  @override
  void cachePut(String key, String payload, {Duration ttl = Duration.zero}) {
    rust.onlineCachePut(
      dbPath: location.dbPath,
      cacheKey: key,
      payload: payload,
      ttlSeconds: BigInt.from(ttl.inSeconds),
    );
  }

  @override
  int cacheClear(String prefix) =>
      rust.onlineCacheClear(dbPath: location.dbPath, prefix: prefix).toInt();
}

final libraryLocationProvider = FutureProvider<LibraryLocation>((ref) async {
  final support = await getApplicationSupportDirectory();
  final root = '${support.path}${Platform.pathSeparator}library';
  return LibraryLocation(
    dbPath: '$root${Platform.pathSeparator}music_library.sqlite3',
    artworkDir: '$root${Platform.pathSeparator}artwork',
    backupDir:
        '$root${Platform.pathSeparator}history${Platform.pathSeparator}backups',
    importsDir: '$root${Platform.pathSeparator}imports',
  );
});

final libraryRepositoryProvider = FutureProvider<LibraryRepository>((
  ref,
) async {
  final location = await ref.watch(libraryLocationProvider.future);
  return RustLibraryRepository(location);
});

/// Bumped after every scan, import or favorite change to refresh all queries.
class LibraryRevision extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

final libraryRevisionProvider = NotifierProvider<LibraryRevision, int>(
  LibraryRevision.new,
);

class SelectedSong extends Notifier<rust.SongRow?> {
  @override
  rust.SongRow? build() => null;

  void select(rust.SongRow? song) => state = song;
}

final selectedSongProvider = NotifierProvider<SelectedSong, rust.SongRow?>(
  SelectedSong.new,
);

class SongsQuery {
  const SongsQuery({
    this.search,
    this.sort = 'title',
    this.favoriteOnly = false,
    this.folderPrefix,
    this.limit = 200,
    this.offset = 0,
  });

  final String? search;
  final String sort;
  final bool favoriteOnly;
  final String? folderPrefix;
  final int limit;
  final int offset;

  @override
  bool operator ==(Object other) =>
      other is SongsQuery &&
      other.search == search &&
      other.sort == sort &&
      other.favoriteOnly == favoriteOnly &&
      other.folderPrefix == folderPrefix &&
      other.limit == limit &&
      other.offset == offset;

  @override
  int get hashCode =>
      Object.hash(search, sort, favoriteOnly, folderPrefix, limit, offset);
}

final songsProvider = FutureProvider.family<rust.SongPage, SongsQuery>((
  ref,
  query,
) async {
  ref.watch(libraryRevisionProvider);
  final repository = await ref.watch(libraryRepositoryProvider.future);
  return repository.songs(
    search: query.search,
    sort: query.sort,
    favoriteOnly: query.favoriteOnly,
    folderPrefix: query.folderPrefix,
    limit: query.limit,
    offset: query.offset,
  );
});

final statsProvider = FutureProvider<rust.LibraryStats>((ref) async {
  ref.watch(libraryRevisionProvider);
  final repository = await ref.watch(libraryRepositoryProvider.future);
  return repository.stats();
});

final albumsProvider = FutureProvider<List<rust.AlbumRow>>((ref) async {
  ref.watch(libraryRevisionProvider);
  final repository = await ref.watch(libraryRepositoryProvider.future);
  return repository.albums();
});

final artistsProvider = FutureProvider<List<rust.ArtistRow>>((ref) async {
  ref.watch(libraryRevisionProvider);
  final repository = await ref.watch(libraryRepositoryProvider.future);
  return repository.artists();
});

final genresProvider = FutureProvider<List<rust.GenreRow>>((ref) async {
  ref.watch(libraryRevisionProvider);
  final repository = await ref.watch(libraryRepositoryProvider.future);
  return repository.genres();
});

final foldersProvider = FutureProvider<List<rust.FolderRow>>((ref) async {
  ref.watch(libraryRevisionProvider);
  final repository = await ref.watch(libraryRepositoryProvider.future);
  return repository.folders();
});

final albumTracksProvider = FutureProvider.family<List<rust.SongRow>, int>((
  ref,
  albumId,
) async {
  ref.watch(libraryRevisionProvider);
  final repository = await ref.watch(libraryRepositoryProvider.future);
  return repository.albumTracks(albumId);
});
