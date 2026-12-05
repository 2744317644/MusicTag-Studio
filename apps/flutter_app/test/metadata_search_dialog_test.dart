import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_tag_studio/data/online/online_metadata.dart';
import 'package:music_tag_studio/data/online/online_providers.dart';
import 'package:music_tag_studio/features/tag_editor/metadata_search_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeService implements OnlineMetadataService {
  _FakeService({this.error});

  final Object? error;
  int searches = 0;

  @override
  Future<OnlineSearchResult> searchTracks({
    required String title,
    String? artist,
    String? album,
  }) async {
    searches += 1;
    final failure = error;
    if (failure != null) throw failure;
    return const OnlineSearchResult(
      fromCache: false,
      tracks: [
        OnlineTrackCandidate(
          recordingId: 'rec-1',
          title: 'First Song',
          artist: 'Alpha',
          score: 96,
          album: 'Album One',
          releaseId: 'rel-1',
          year: 1999,
          durationMs: 180500,
        ),
      ],
    );
  }

  @override
  Future<List<OnlineCover>> coversForRelease(String releaseId) async =>
      const [];

  @override
  Future<Uint8List> downloadCover(String imageUrl) async =>
      Uint8List.fromList([1, 2, 3]);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'online.musicbrainz': true,
      'online.cover_art': true,
    });
  });

  testWidgets('searches, selects a recording and returns staged fields', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 950);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final service = _FakeService();
    MetadataSelection? selection;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          onlineMetadataServiceProvider.overrideWith((ref) async => service),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  selection = await showDialog<MetadataSelection>(
                    context: context,
                    builder: (_) => const MetadataSearchDialog(
                      initialTitle: 'First',
                      initialArtist: 'Alpha',
                      initialAlbum: '',
                    ),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Find online metadata'), findsOneWidget);
    expect(find.text('Use selection'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Use selection'),
          )
          .onPressed,
      isNull,
    );

    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(service.searches, 1);
    expect(find.text('First Song'), findsOneWidget);
    expect(find.textContaining('Alpha'), findsWidgets);

    await tester.tap(find.text('First Song'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No Cover Art Archive image'), findsOneWidget);

    await tester.tap(find.text('Use selection'));
    await tester.pumpAndSettle();

    expect(selection, isNotNull);
    expect(selection!.fields['title'], 'First Song');
    expect(selection!.fields['artist'], 'Alpha');
    expect(selection!.fields['album'], 'Album One');
    expect(selection!.fields['year'], '1999');
    expect(selection!.coverBytes, isNull);
    expect(selection!.sourceUrl, 'https://musicbrainz.org/recording/rec-1');
  });

  testWidgets('shows a friendly provider error without closing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 950);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final service = _FakeService(
      error: const OnlineMetadataException('Provider unavailable.'),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          onlineMetadataServiceProvider.overrideWith((ref) async => service),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => const MetadataSearchDialog(
                    initialTitle: 'First',
                    initialArtist: '',
                    initialAlbum: '',
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();

    expect(find.text('Provider unavailable.'), findsOneWidget);
    expect(find.text('Find online metadata'), findsOneWidget);
  });
}
