import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../library_repository.dart';

/// A recording returned by MusicBrainz.
class OnlineTrackCandidate {
  const OnlineTrackCandidate({
    required this.recordingId,
    required this.title,
    required this.artist,
    required this.score,
    this.album,
    this.releaseId,
    this.year,
    this.durationMs,
  });

  final String recordingId;
  final String title;
  final String artist;
  final int score;
  final String? album;
  final String? releaseId;
  final int? year;
  final int? durationMs;

  String get subtitle {
    final parts = <String>[
      if (artist.isNotEmpty) artist,
      if (album != null && album!.isNotEmpty) album!,
      if (year != null) '$year',
    ];
    return parts.join('  ·  ');
  }
}

class OnlineCover {
  const OnlineCover({
    required this.imageUrl,
    required this.front,
    this.thumbnailUrl,
    this.mimeType,
  });

  final String imageUrl;
  final String? thumbnailUrl;
  final bool front;
  final String? mimeType;
}

class OnlineSearchResult {
  const OnlineSearchResult({required this.tracks, required this.fromCache});

  final List<OnlineTrackCandidate> tracks;
  final bool fromCache;
}

class MetadataSelection {
  const MetadataSelection({
    required this.fields,
    required this.sourceUrl,
    this.coverBytes,
  });

  final Map<String, String> fields;
  final String sourceUrl;
  final Uint8List? coverBytes;
}

class OnlineMetadataException implements Exception {
  const OnlineMetadataException(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract interface class OnlineHttpClient {
  Future<Map<String, Object?>> getJson(Uri uri);

  Future<Uint8List> getBytes(Uri uri);
}

class DioOnlineHttpClient implements OnlineHttpClient {
  DioOnlineHttpClient({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 12),
              receiveTimeout: const Duration(seconds: 25),
              headers: const {
                'User-Agent': 'MusicTagStudio/0.1.2 ( https://github.com/2744317644/MusicTag-Studio )',
                'Accept': 'application/json',
              },
            ),
          );

  final Dio _dio;

  @override
  Future<Map<String, Object?>> getJson(Uri uri) async {
    try {
      final response = await _dio.get<Object?>(
        uri.toString(),
        options: Options(responseType: ResponseType.json),
      );
      final data = response.data;
      if (data is Map<String, Object?>) return data;
      if (data is Map) return Map<String, Object?>.from(data);
      throw const OnlineMetadataException(
        'The provider returned an unexpected response.',
      );
    } on DioException catch (error) {
      if (error.response?.statusCode == 503) {
        throw const OnlineMetadataException(
          'The provider is rate limiting requests. Try again in a minute.',
        );
      }
      throw OnlineMetadataException(
        'Could not reach the online provider. Check your connection or keep working offline.',
      );
    }
  }

  @override
  Future<Uint8List> getBytes(Uri uri) async {
    try {
      final response = await _dio.get<List<int>>(
        uri.toString(),
        options: Options(responseType: ResponseType.bytes),
      );
      final data = response.data;
      if (data == null) {
        throw const OnlineMetadataException('The cover image was empty.');
      }
      return Uint8List.fromList(data);
    } on DioException {
      throw const OnlineMetadataException(
        'Could not download the cover image. Your library is unchanged.',
      );
    }
  }
}

abstract interface class OnlineCache {
  String? get(String key);

  void put(String key, String payload, {required Duration ttl});
}

class RepositoryOnlineCache implements OnlineCache {
  RepositoryOnlineCache(this._repository);

  final LibraryRepository _repository;

  @override
  String? get(String key) => _repository.cacheGet(key);

  @override
  void put(String key, String payload, {required Duration ttl}) {
    _repository.cachePut(key, payload, ttl: ttl);
  }
}

/// Serialises requests so MusicBrainz's one-request-per-second rule is kept.
class RequestThrottle {
  RequestThrottle({
    this.minInterval = const Duration(seconds: 1),
    DateTime Function()? clock,
    Future<void> Function(Duration)? delay,
  }) : _clock = clock ?? DateTime.now,
       _delay = delay ?? Future<void>.delayed;

  final Duration minInterval;
  final DateTime Function() _clock;
  final Future<void> Function(Duration) _delay;
  DateTime? _lastRequest;

  Future<T> run<T>(Future<T> Function() action) async {
    final last = _lastRequest;
    if (last != null) {
      final elapsed = _clock().difference(last);
      if (elapsed < minInterval) {
        await _delay(minInterval - elapsed);
      }
    }
    _lastRequest = _clock();
    return action();
  }
}

abstract interface class OnlineMetadataService {
  Future<OnlineSearchResult> searchTracks({
    required String title,
    String? artist,
    String? album,
  });

  Future<List<OnlineCover>> coversForRelease(String releaseId);

  Future<Uint8List> downloadCover(String imageUrl);
}

class MusicBrainzMetadataService implements OnlineMetadataService {
  MusicBrainzMetadataService(
    this._http,
    this._cache, {
    RequestThrottle? throttle,
  }) : _throttle = throttle ?? RequestThrottle();

  static const _searchTtl = Duration(days: 7);
  static const _coverTtl = Duration(days: 30);
  static const maxCoverBytes = 12 * 1024 * 1024;

  final OnlineHttpClient _http;
  final OnlineCache _cache;
  final RequestThrottle _throttle;

  @override
  Future<OnlineSearchResult> searchTracks({
    required String title,
    String? artist,
    String? album,
  }) async {
    final cleanedTitle = title.trim();
    final cleanedArtist = artist?.trim() ?? '';
    final cleanedAlbum = album?.trim() ?? '';
    if (cleanedTitle.isEmpty && cleanedArtist.isEmpty) {
      throw const OnlineMetadataException(
        'Add a title or artist before searching MusicBrainz.',
      );
    }
    final terms = <String>[
      if (cleanedTitle.isNotEmpty) 'recording:"${_escape(cleanedTitle)}"',
      if (cleanedArtist.isNotEmpty) 'artist:"${_escape(cleanedArtist)}"',
      if (cleanedAlbum.isNotEmpty) 'release:"${_escape(cleanedAlbum)}"',
    ];
    final cacheKey =
        'mb:search:${terms.join(' ').toLowerCase()}:${cleanedTitle.isEmpty ? cleanedArtist.toLowerCase() : cleanedTitle.toLowerCase()}';
    final cached = _readCache(cacheKey);
    if (cached != null) {
      return OnlineSearchResult(tracks: _parseSearch(cached), fromCache: true);
    }

    final uri = Uri.https('musicbrainz.org', '/ws/2/recording', {
      'query': terms.join(' AND '),
      'fmt': 'json',
      'limit': '15',
    });
    final json = await _throttle.run(() => _http.getJson(uri));
    _writeCache(cacheKey, json, _searchTtl);
    return OnlineSearchResult(tracks: _parseSearch(json), fromCache: false);
  }

  @override
  Future<List<OnlineCover>> coversForRelease(String releaseId) async {
    final id = releaseId.trim();
    if (id.isEmpty) return const [];
    final cacheKey = 'caa:release:$id';
    final cached = _readCache(cacheKey);
    if (cached != null) return _parseCovers(cached);

    final uri = Uri.parse('https://coverartarchive.org/release/$id');
    final json = await _throttle.run(() => _http.getJson(uri));
    _writeCache(cacheKey, json, _coverTtl);
    return _parseCovers(json);
  }

  @override
  Future<Uint8List> downloadCover(String imageUrl) async {
    final uri = Uri.tryParse(imageUrl);
    if (uri == null || uri.scheme != 'https') {
      throw const OnlineMetadataException(
        'The cover URL was not a secure URL.',
      );
    }
    final bytes = await _throttle.run(() => _http.getBytes(uri));
    if (bytes.length > maxCoverBytes) {
      throw const OnlineMetadataException(
        'The cover image is larger than the 12 MB limit.',
      );
    }
    final isPng =
        bytes.length > 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47;
    final isJpeg = bytes.length > 3 && bytes[0] == 0xFF && bytes[1] == 0xD8;
    if (!isPng && !isJpeg) {
      throw const OnlineMetadataException(
        'The provider returned an image MusicTag Studio cannot use.',
      );
    }
    return bytes;
  }

  Map<String, Object?>? _readCache(String key) {
    try {
      final payload = _cache.get(key);
      if (payload == null) return null;
      final decoded = jsonDecode(payload);
      return decoded is Map ? Map<String, Object?>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  void _writeCache(String key, Map<String, Object?> json, Duration ttl) {
    try {
      _cache.put(key, jsonEncode(json), ttl: ttl);
    } catch (_) {
      // A cache failure must never make an otherwise successful lookup fail.
    }
  }

  List<OnlineTrackCandidate> _parseSearch(Map<String, Object?> json) {
    final raw = json['recordings'];
    if (raw is! List) return const [];
    final tracks = <OnlineTrackCandidate>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final recordingId = '${item['id'] ?? ''}';
      final title = '${item['title'] ?? ''}'.trim();
      if (recordingId.isEmpty || title.isEmpty) continue;
      final releases = item['releases'];
      Map? release;
      if (releases is List) {
        for (final candidate in releases) {
          if (candidate is Map) {
            release = candidate;
            break;
          }
        }
      }
      final year = _yearFrom(release?['date']);
      tracks.add(
        OnlineTrackCandidate(
          recordingId: recordingId,
          title: title,
          artist: _artistCredit(item['artist-credit']),
          score: int.tryParse('${item['score'] ?? 0}') ?? 0,
          album: release?['title']?.toString(),
          releaseId: release?['id']?.toString(),
          year: year,
          durationMs: int.tryParse('${item['length'] ?? ''}'),
        ),
      );
    }
    tracks.sort((a, b) => b.score.compareTo(a.score));
    return tracks;
  }

  List<OnlineCover> _parseCovers(Map<String, Object?> json) {
    final raw = json['images'];
    if (raw is! List) return const [];
    final covers = <OnlineCover>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final url = item['image']?.toString();
      if (url == null || url.isEmpty) continue;
      final thumbnails = item['thumbnails'];
      String? thumbnail;
      if (thumbnails is Map) {
        thumbnail =
            thumbnails['large']?.toString() ?? thumbnails['small']?.toString();
      }
      covers.add(
        OnlineCover(
          imageUrl: url,
          thumbnailUrl: thumbnail,
          front: item['front'] == true,
          mimeType: item['mime_type']?.toString(),
        ),
      );
    }
    covers.sort((a, b) {
      if (a.front == b.front) return 0;
      return a.front ? -1 : 1;
    });
    return covers;
  }

  String _artistCredit(Object? raw) {
    if (raw is! List) return '';
    final buffer = StringBuffer();
    for (final entry in raw) {
      if (entry is! Map) continue;
      buffer.write(entry['name'] ?? entry['artist']?['name'] ?? '');
      buffer.write(entry['joinphrase'] ?? '');
    }
    return buffer.toString().trim();
  }

  int? _yearFrom(Object? date) {
    final text = date?.toString() ?? '';
    if (text.length < 4) return null;
    final year = int.tryParse(text.substring(0, 4));
    if (year == null || year < 1000 || year > 3000) return null;
    return year;
  }

  String _escape(String value) =>
      value.replaceAll(r'\', r'\\').replaceAll('"', r'\"');
}
