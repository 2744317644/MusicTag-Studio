import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_tag_studio/app/app.dart';
import 'package:music_tag_studio/app/router.dart';
import 'package:music_tag_studio/core/engine/core_engine.dart';
import 'package:music_tag_studio/core/platform/file_access.dart';
import 'package:music_tag_studio/data/library_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_doubles.dart';

void main() {
  testWidgets('folder scan closes the progress dialog and opens the report', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          coreEngineProvider.overrideWithValue(FakeCoreEngine()),
          fileAccessProvider.overrideWithValue(
            FakePlatformFileAccess(
              pickedDirectory: Uri.directory(r'C:\Music\Library'),
            ),
          ),
          engineInitErrorProvider.overrideWithValue(null),
          libraryRepositoryProvider.overrideWith(
            (ref) async => FakeLibraryRepository(),
          ),
        ],
        child: MusicTagApp(router: createAppRouter(initialLocation: '/home')),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add folder'));
    await tester.pumpAndSettle();

    expect(find.text('Scanning C:\\Music\\Library…'), findsNothing);
    expect(find.text('Library updated'), findsOneWidget);
    expect(find.textContaining('Scanned'), findsOneWidget);
  });
}
