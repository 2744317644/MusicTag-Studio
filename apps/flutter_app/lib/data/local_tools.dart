import 'dart:convert';
import 'dart:io' as io;

import '../core/engine/core_engine.dart';
import '../src/rust/api.dart' as rust;
import 'chinese_variants.dart';
import 'library_repository.dart';

class LocalToolItem {
  const LocalToolItem({
    required this.path,
    required this.success,
    required this.message,
  });

  final String path;
  final bool success;
  final String message;
}

class LocalToolReport {
  const LocalToolReport({required this.title, required this.items});

  final String title;
  final List<LocalToolItem> items;

  int get succeeded => items.where((item) => item.success).length;
  int get failed => items.length - succeeded;
}

/// Local, file-based batch operations that mirror the reference editor's
/// batch menu without depending on a network service.
class LocalBatchTools {
  const LocalBatchTools({
    required this.engine,
    required this.repository,
    required this.backupDir,
  });

  final CoreEngine engine;
  final LibraryRepository repository;
  final String backupDir;

  Future<LocalToolReport> exportLyrics(
    List<rust.SongRow> songs,
    String targetDir,
  ) async {
    final items = <LocalToolItem>[];
    for (final song in songs) {
      try {
        final probe = await engine.probe(song.path);
        final lyrics = probe.lyrics?.trim();
        if (lyrics == null || lyrics.isEmpty) {
          items.add(
            LocalToolItem(
              path: song.path,
              success: true,
              message: 'No lyrics, skipped',
            ),
          );
          continue;
        }
        final stem = _fileStem(song.fileName);
        final content = buildLrc(
          lyrics: lyrics,
          title: probe.title,
          artist: probe.artist,
          album: probe.album,
        );
        final file = await _uniqueFile(targetDir, stem, '.lrc');
        await file.writeAsString(content, encoding: utf8);
        items.add(
          LocalToolItem(
            path: file.path,
            success: true,
            message: 'Exported ${file.path}',
          ),
        );
      } catch (error) {
        items.add(
          LocalToolItem(path: song.path, success: false, message: '$error'),
        );
      }
    }
    return LocalToolReport(title: 'Export lyrics', items: items);
  }

  Future<LocalToolReport> importLyrics(
    List<rust.SongRow> songs,
    String sourceDir,
  ) async {
    final items = <LocalToolItem>[];
    for (final song in songs) {
      try {
        final stem = _fileStem(song.fileName);
        final lrc = io.File('$sourceDir${io.Platform.pathSeparator}$stem.lrc');
        if (!await lrc.exists()) {
          items.add(
            LocalToolItem(
              path: song.path,
              success: true,
              message: 'No matching .lrc file, skipped',
            ),
          );
          continue;
        }
        final content = await lrc.readAsString(encoding: utf8);
        final result = await _save(song, <rust.TagFieldValue>[
          rust.TagFieldValue(field: 'lyrics', values: <String>[content]),
        ]);
        items.add(
          LocalToolItem(
            path: song.path,
            success: result.verified,
            message: result.verified
                ? 'Lyrics written and verified'
                : 'Verification failed',
          ),
        );
      } catch (error) {
        items.add(
          LocalToolItem(path: song.path, success: false, message: '$error'),
        );
      }
    }
    return LocalToolReport(title: 'Import LRC lyrics', items: items);
  }

  Future<LocalToolReport> extractCovers(
    List<rust.SongRow> songs,
    String targetDir,
  ) async {
    final items = <LocalToolItem>[];
    for (final song in songs) {
      try {
        final probe = await engine.probe(song.path);
        if (probe.artwork.isEmpty) {
          items.add(
            LocalToolItem(
              path: song.path,
              success: true,
              message: 'No embedded cover, skipped',
            ),
          );
          continue;
        }
        final artwork = probe.artwork.first;
        final bytes = await engine.readArtwork(song.path, artwork.index);
        final extension = artwork.mimeType == 'image/png' ? '.png' : '.jpg';
        final album = _safeName(
          [probe.artist, probe.album].whereType<String>().join(' - '),
        );
        final file = await _uniqueFile(
          targetDir,
          album.isEmpty
              ? '${_fileStem(song.fileName)} - cover'
              : '$album - cover',
          extension,
        );
        await file.writeAsBytes(bytes, flush: true);
        items.add(
          LocalToolItem(
            path: file.path,
            success: true,
            message: 'Extracted ${file.path}',
          ),
        );
      } catch (error) {
        items.add(
          LocalToolItem(path: song.path, success: false, message: '$error'),
        );
      }
    }
    return LocalToolReport(title: 'Extract covers', items: items);
  }

  Future<LocalToolReport> filenameToTags(
    List<rust.SongRow> songs,
    String template,
  ) async {
    final items = <LocalToolItem>[];
    for (final song in songs) {
      try {
        final fields = parseFilename(template, _fileStem(song.fileName));
        if (fields.isEmpty) {
          items.add(
            LocalToolItem(
              path: song.path,
              success: false,
              message: 'File name does not match the template',
            ),
          );
          continue;
        }
        final updates = <rust.TagFieldValue>[];
        for (final entry in fields.entries) {
          if (entry.key == 'track') {
            final number = int.tryParse(
              entry.value.replaceAll(RegExp(r'[^0-9]'), ''),
            );
            if (number != null) {
              updates.add(
                rust.TagFieldValue(
                  field: 'track_number',
                  values: <String>['$number'],
                ),
              );
            }
          } else if (entry.key == 'year') {
            final year = int.tryParse(
              RegExp(r'\d{4}').firstMatch(entry.value)?.group(0) ?? '',
            );
            if (year != null) {
              updates.add(
                rust.TagFieldValue(field: 'year', values: <String>['$year']),
              );
            }
          } else if (entry.value.trim().isNotEmpty) {
            updates.add(
              rust.TagFieldValue(
                field: entry.key,
                values: <String>[entry.value.trim()],
              ),
            );
          }
        }
        if (updates.isEmpty) {
          items.add(
            LocalToolItem(
              path: song.path,
              success: true,
              message: 'No fields to write',
            ),
          );
          continue;
        }
        final result = await _save(song, updates);
        items.add(
          LocalToolItem(
            path: song.path,
            success: result.verified,
            message: result.verified
                ? 'Wrote ${updates.map((u) => u.field).join(', ')}'
                : 'Verification failed',
          ),
        );
      } catch (error) {
        items.add(
          LocalToolItem(path: song.path, success: false, message: '$error'),
        );
      }
    }
    return LocalToolReport(title: 'Filename to tags', items: items);
  }

  Future<LocalToolReport> convertVariants(
    List<rust.SongRow> songs, {
    required bool toSimplified,
  }) async {
    final items = <LocalToolItem>[];
    for (final song in songs) {
      try {
        final probe = await engine.probe(song.path);
        final updates = <rust.TagFieldValue>[];
        void add(String field, String? value) {
          if (value == null || value.isEmpty) return;
          final converted = convertChineseVariants(
            value,
            toSimplified: toSimplified,
          );
          if (converted != value) {
            updates.add(
              rust.TagFieldValue(field: field, values: <String>[converted]),
            );
          }
        }

        add('title', probe.title);
        add('artist', probe.artist);
        add('album', probe.album);
        add('album_artist', probe.albumArtist);
        add('genre', probe.genre);
        add('composer', probe.composer);
        add('comment', probe.comment);
        if (updates.isEmpty) {
          items.add(
            LocalToolItem(
              path: song.path,
              success: true,
              message: 'No fields needed conversion',
            ),
          );
          continue;
        }
        final result = await _save(song, updates);
        items.add(
          LocalToolItem(
            path: song.path,
            success: result.verified,
            message: result.verified
                ? 'Converted ${updates.map((u) => u.field).join(', ')}'
                : 'Verification failed',
          ),
        );
      } catch (error) {
        items.add(
          LocalToolItem(path: song.path, success: false, message: '$error'),
        );
      }
    }
    return LocalToolReport(
      title: toSimplified ? 'Convert to Simplified' : 'Convert to Traditional',
      items: items,
    );
  }

  Future<rust.TagEditResult> _save(
    rust.SongRow song,
    List<rust.TagFieldValue> updates,
  ) {
    return engine.saveTagEdit(
      rust.TagEditRequest(
        path: song.path,
        updates: updates,
        artwork: const <rust.ArtworkEdit>[],
        createBackup: true,
        backupDir: backupDir,
      ),
    );
  }

  static String _fileStem(String fileName) {
    final dot = fileName.lastIndexOf('.');
    return dot > 0 ? fileName.substring(0, dot) : fileName;
  }

  static String _safeName(String value) {
    return value
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .replaceAll(RegExp(r'[. ]+$'), '');
  }

  static Future<io.File> _uniqueFile(
    String directory,
    String stem,
    String extension,
  ) async {
    final base = _safeName(stem);
    var candidate = io.File(
      '$directory${io.Platform.pathSeparator}$base$extension',
    );
    var index = 2;
    while (await candidate.exists()) {
      candidate = io.File(
        '$directory${io.Platform.pathSeparator}$base ($index)$extension',
      );
      index++;
    }
    await candidate.parent.create(recursive: true);
    return candidate;
  }
}

const Map<String, String> _templateTokens = <String, String>{
  '%artist%': 'artist',
  '%albumartist%': 'album_artist',
  '%album_artist%': 'album_artist',
  '%album%': 'album',
  '%title%': 'title',
  '%track%': 'track',
  '%track2%': 'track',
  '%year%': 'year',
  '%genre%': 'genre',
};

/// Parses a file stem with a pattern such as `%artist% - %title%`.
Map<String, String> parseFilename(String template, String stem) {
  final pattern = StringBuffer('^');
  var cursor = 0;
  final usedFields = <String>[];
  final tokenPattern = RegExp(
    _templateTokens.keys.map(RegExp.escape).join('|'),
  );
  for (final match in tokenPattern.allMatches(template)) {
    pattern.write(RegExp.escape(template.substring(cursor, match.start)));
    final field = _templateTokens[match.group(0)]!;
    pattern.write('(?<$field>.+?)');
    usedFields.add(field);
    cursor = match.end;
  }
  pattern.write(RegExp.escape(template.substring(cursor)));
  pattern.write(r'$');
  final match = RegExp(pattern.toString()).firstMatch(stem);
  if (match == null) return const <String, String>{};
  final result = <String, String>{};
  for (final field in usedFields.toSet()) {
    final value = match.namedGroup(field)?.trim();
    if (value != null && value.isNotEmpty) result[field] = value;
  }
  return result;
}

/// Builds an LRC document from a tag's plain or already-timestamped lyrics.
String buildLrc({
  required String lyrics,
  String? title,
  String? artist,
  String? album,
}) {
  final buffer = StringBuffer();
  if (title != null && title.isNotEmpty) buffer.writeln('[ti:$title]');
  if (artist != null && artist.isNotEmpty) buffer.writeln('[ar:$artist]');
  if (album != null && album.isNotEmpty) buffer.writeln('[al:$album]');
  final hasTimestamps = RegExp(r'\[\d{1,3}:\d{2}([.:]\d{1,3})?\]')
      .hasMatch(lyrics);
  if (hasTimestamps) {
    buffer.write(lyrics);
    return buffer.toString();
  }
  for (final raw in lyrics.split(RegExp(r'\r?\n'))) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    buffer.writeln('[00:00.00]$line');
  }
  return buffer.toString();
}

/// Strips LRC metadata/timestamps, producing plain lyrics for a tag field.
String plainLyricsFromLrc(String lrc) {
  final lines = <String>[];
  for (final raw in lrc.split(RegExp(r'\r?\n'))) {
    final trimmed = raw.trim();
    if (RegExp(r'^\[[a-zA-Z]+:.*\]$').hasMatch(trimmed)) continue;
    final line = trimmed
        .replaceFirst(RegExp(r'^\s*(\[[^\]]+\])+'), '')
        .replaceAll(RegExp(r'\[[^\]]*\]'), '')
        .trim();
    if (line.isNotEmpty) lines.add(line);
  }
  return lines.join('\n');
}
