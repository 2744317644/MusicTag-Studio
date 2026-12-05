import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:music_tag_studio/data/online/online_metadata.dart';

class _FakeHttp implements OnlineHttpClient {
  final List<Uri> jsonRequests = [];
  final List<Uri> byteRequests = [];
  Map<String, Object?> json = const {};
  Uint8List bytes = Uint8List(0);
  Object? error;

  @override
  Future<Map<String, Object?>> getJson(Uri uri) async {
    jsonRequests.add(uri);
    final failure = error;
    if (failure != null) throw failure;
    return json;
  }

  @override
  Future<Uint8List> getBytes(Uri uri) async {
    byteRequests.add(uri);
    final failure = error;
    if (failure != null) throw failure;
    return bytes;
  }
}

class _MapCache implements OnlineCache {
  final Map<String, String> values = {};

  @override
  String? get(String key) => values[key];

  @override
  void put(String key, String payload, {required Duration ttl}) {
    values[key] = payload;
  }
}

Map<String, Object?> _searchPayload() => {
  'recordings': [
    {
      'id': 'rec-2',
      'title': 'Second Song',
      'score': '78',
      'length': '215000',
      'artist-credit': [
        {'name': 'Beta', 'joinphrase': ' & '},
        {'name': 'Gamma'},
      ],
      'releases': [
        {'id': 'rel-2', 'title': 'Album Two', 'date': '2021-05-01'},
      ],
    },
    {
      'id': 'rec-1',
      'title': 'First Song',
      'score': '96',
      'length': '180500',
      'artist-credit': [
        {'name': 'Alpha'},
      ],
      'releases': [
        {'id': 'rel-1', 'title': 'Album One', 'date': '1999'},
      ],
    },
  ],
};

void main() {
  group('MusicBrainzMetadataService', () {
    test('parses, sorts and caches recording search results', () async {
      final http = _FakeHttp()..json = _searchPayload();
      final cache = _MapCache();
      final service = MusicBrainzMetadataService(
        http,
        cache,
        throttle: RequestThrottle(delay: (_) async {}),
      );

      final first = await service.searchTracks(
        title: 'First Song',
        artist: 'Alpha',
        album: 'Album One',
      );

      expect(first.fromCache, isFalse);
      expect(first.tracks.length, 2);
      expect(first.tracks.first.recordingId, 'rec-1');
      expect(first.tracks.first.score, 96);
      expect(first.tracks.first.album, 'Album One');
      expect(first.tracks.first.releaseId, 'rel-1');
      expect(first.tracks.first.year, 1999);
      expect(first.tracks.first.durationMs, 180500);
      expect(first.tracks.last.artist, 'Beta & Gamma');

      final uri = http.jsonRequests.single;
      expect(uri.host, 'musicbrainz.org');
      expect(uri.path, '/ws/2/recording');
      expect(uri.queryParameters['fmt'], 'json');
      expect(uri.queryParameters['limit'], '15');
      expect(
        uri.queryParameters['query'],
        'recording:"First Song" AND artist:"Alpha" AND release:"Album One"',
      );
      expect(cache.values.keys.single, startsWith('mb:search:'));

      final second = await service.searchTracks(
        title: 'First Song',
        artist: 'Alpha',
        album: 'Album One',
      );
      expect(second.fromCache, isTrue);
      expect(second.tracks.length, 2);
      expect(http.jsonRequests.length, 1);
    });

    test('parses Cover Art Archive images with front cover first', () async {
      final http = _FakeHttp()
        ..json = {
          'images': [
            {
              'image': 'https://example.test/back.jpg',
              'front': false,
              'thumbnails': {'large': 'https://example.test/back-large.jpg'},
            },
            {
              'image': 'https://example.test/front.png',
              'front': true,
              'mime_type': 'image/png',
              'thumbnails': {'small': 'https://example.test/front-small.png'},
            },
          ],
        };
      final cache = _MapCache();
      final service = MusicBrainzMetadataService(
        http,
        cache,
        throttle: RequestThrottle(delay: (_) async {}),
      );

      final covers = await service.coversForRelease('rel-1');
      expect(covers.length, 2);
      expect(covers.first.front, isTrue);
      expect(covers.first.imageUrl, 'https://example.test/front.png');
      expect(covers.first.thumbnailUrl, 'https://example.test/front-small.png');
      expect(http.jsonRequests.single.toString(), contains('/release/rel-1'));

      await service.coversForRelease('rel-1');
      expect(http.jsonRequests.length, 1);
    });

    test('downloads only small https PNG or JPEG payloads', () async {
      final http = _FakeHttp()
        ..bytes = Uint8List.fromList([
          0x89,
          0x50,
          0x4E,
          0x47,
          0x0D,
          0x0A,
          0x1A,
          0x0A,
          0x00,
        ]);
      final service = MusicBrainzMetadataService(
        http,
        _MapCache(),
        throttle: RequestThrottle(delay: (_) async {}),
      );

      final bytes = await service.downloadCover(
        'https://example.test/front.png',
      );
      expect(bytes, http.bytes);

      expect(
        () => service.downloadCover('http://example.test/front.png'),
        throwsA(isA<OnlineMetadataException>()),
      );
      http.bytes = Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8, 9]);
      expect(
        () => service.downloadCover('https://example.test/not-an-image'),
        throwsA(isA<OnlineMetadataException>()),
      );
    });

    test('rejects a search with neither title nor artist', () async {
      final service = MusicBrainzMetadataService(
        _FakeHttp(),
        _MapCache(),
        throttle: RequestThrottle(delay: (_) async {}),
      );
      expect(
        () => service.searchTracks(title: '   ', artist: ''),
        throwsA(isA<OnlineMetadataException>()),
      );
    });
  });

  test('RequestThrottle spaces requests by the configured interval', () async {
    final delays = <Duration>[];
    var now = DateTime(2026, 1, 1, 12);
    final throttle = RequestThrottle(
      clock: () => now,
      delay: (duration) async {
        delays.add(duration);
        now = now.add(duration);
      },
    );

    await throttle.run(() async {});
    now = now.add(const Duration(milliseconds: 200));
    await throttle.run(() async {});

    expect(delays, [const Duration(milliseconds: 800)]);
  });
}
