import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_tag_studio/core/engine/core_engine.dart';
import 'package:music_tag_studio/data/library_repository.dart';
import 'package:music_tag_studio/features/tag_editor/tag_editor_page.dart';
import 'package:music_tag_studio/src/rust/api.dart' as rust;

import 'support/test_doubles.dart';

class RecordingEngine extends FakeCoreEngine {
  rust.TagEditRequest? saved;

  @override
  Future<rust.AudioProbe> probe(String path) async =>
      buildProbe(withArtwork: false);

  @override
  Future<rust.TagEditResult> saveTagEdit(rust.TagEditRequest request) async {
    saved = request;
    return rust.TagEditResult(
      path: request.path,
      transactionId: 'tx-1',
      bytesWritten: BigInt.from(1024),
      sha256: 'b'.padRight(64, 'b'),
      verified: true,
      diffs: const [
        rust.TagDiff(field: 'title', before: 'Sample Track', after: 'Renamed'),
      ],
      artworkChanged: false,
      warnings: const [],
    );
  }
}

void main() {
  testWidgets('editor loads once, sends only changed fields, saves safely', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final engine = RecordingEngine();
    final repository = FakeLibraryRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          coreEngineProvider.overrideWithValue(engine),
          libraryRepositoryProvider.overrideWith((ref) async => repository),
          libraryLocationProvider.overrideWith(
            (ref) async => const LibraryLocation(
              dbPath: 'C:\\Temp\\library.sqlite3',
              artworkDir: 'C:\\Temp\\artwork',
              backupDir: 'C:\\Temp\\backups',
            ),
          ),
        ],
        child: MaterialApp(home: TagEditorPage(fileId: fakeSong.id)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Edit tags'), findsOneWidget);
    expect(find.text('Sample Track'), findsWidgets);

    await tester.enterText(find.byType(TextField).first, 'Renamed');
    await tester.pump();
    expect(find.text('Unsaved'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Save these changes?'), findsOneWidget);
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    final request = engine.saved;
    expect(request, isNotNull);
    expect(request!.updates.length, 1);
    expect(request.updates.single.field, 'title');
    expect(request.updates.single.values, ['Renamed']);
    expect(request.expectedSha256, isNotNull);
    expect(request.createBackup, isTrue);
    expect(request.backupDir, 'C:\\Temp\\backups');
    expect(find.textContaining('Saved and verified'), findsOneWidget);
  });
}
