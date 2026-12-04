import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_tag_studio/data/library_repository.dart';
import 'package:music_tag_studio/features/batch/batch_page.dart';

import 'support/test_doubles.dart';

void main() {
  testWidgets('batch page previews only checked fields without writing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repository = FakeLibraryRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          libraryRepositoryProvider.overrideWith((ref) async => repository),
          libraryLocationProvider.overrideWith(
            (ref) async => const LibraryLocation(
              dbPath: 'C:\\Temp\\library.sqlite3',
              artworkDir: 'C:\\Temp\\artwork',
              backupDir: 'C:\\Temp\\backups',
            ),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: BatchPage())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Batch Edit'), findsOneWidget);
    await tester.tap(find.text('Select all'));
    await tester.pump();
    expect(find.textContaining('1 of 1 tracks selected'), findsOneWidget);

    // The first checkbox belongs to the track list; the next one enables Title.
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'Preview Only');

    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();

    expect(find.text('Preview complete'), findsOneWidget);
    expect(find.textContaining('1 succeeded'), findsOneWidget);
    expect(find.textContaining('title'), findsWidgets);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
  });
}
