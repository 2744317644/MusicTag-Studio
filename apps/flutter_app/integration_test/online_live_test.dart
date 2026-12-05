import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:music_tag_studio/data/online/online_metadata.dart';

const _runOnline = bool.fromEnvironment('RUN_ONLINE');

class _MemoryCache implements OnlineCache {
  final Map<String, String> _values = {};

  @override
  String? get(String key) => _values[key];

  @override
  void put(String key, String payload, {required Duration ttl}) {
    _values[key] = payload;
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'live MusicBrainz search returns real candidates',
    skip: !_runOnline,
    (tester) async {
      final service = MusicBrainzMetadataService(
        DioOnlineHttpClient(),
        _MemoryCache(),
      );

      final result = await service.searchTracks(
        title: 'Yesterday',
        artist: 'The Beatles',
      );
      expect(result.tracks, isNotEmpty);
      expect(
        result.tracks.any(
          (track) => track.title.toLowerCase().contains('yesterday'),
        ),
        isTrue,
      );
      expect(
        result.tracks.any(
          (track) => track.releaseId != null && track.releaseId!.isNotEmpty,
        ),
        isTrue,
      );
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
