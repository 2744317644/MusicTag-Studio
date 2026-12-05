import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_tag_studio/data/online/online_metadata.dart';
import 'package:music_tag_studio/data/online/online_providers.dart';
import 'package:music_tag_studio/data/online/online_settings.dart';
import 'package:music_tag_studio/features/workspace/auto_match_dialog.dart';
import 'package:music_tag_studio/src/rust/api.dart' as rust;

import 'support/test_doubles.dart';

class _EnabledOnlineSettings extends OnlineSettingsController {
  @override
  OnlineSettings build() =>
      const OnlineSettings(musicBrainzEnabled: true, coverArtEnabled: false);
}

class _FakeMetadataService implements OnlineMetadataService {
  @override
  Future<List<OnlineCover>> coversForRelease(String releaseId) async =>
      const <OnlineCover>[];

  @override
  Future<Uint8List> downloadCover(String imageUrl) async => Uint8List(0);

  @override
  Future<OnlineSearchResult> searchTracks({
    required String title,
    String? artist,
    String? album,
  }) async {
    return const OnlineSearchResult(
      fromCache: false,
      tracks: <OnlineTrackCandidate>[
        OnlineTrackCandidate(
          recordingId: 'rec-1',
          title: 'Creep',
          artist: 'Radiohead',
          score: 98,
          album: 'Pablo Honey',
          year: 1993,
        ),
      ],
    );
  }
}

void main() {
  testWidgets('auto-match searches, reviews and offers to apply', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          onlineSettingsProvider.overrideWith(_EnabledOnlineSettings.new),
          onlineMetadataServiceProvider.overrideWith(
            (ref) async => _FakeMetadataService(),
          ),
        ],
        child: MaterialApp(
          home: AutoMatchDialog(songs: <rust.SongRow>[fakeSong]),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sample Track'), findsOneWidget);
    expect(find.text('Radiohead · Pablo Honey'), findsOneWidget);
    expect(find.text('Apply 1'), findsOneWidget);
  });
}
