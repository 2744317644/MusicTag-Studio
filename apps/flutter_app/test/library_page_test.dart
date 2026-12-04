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

Widget buildLibraryApp() {
  return ProviderScope(
    overrides: [
      coreEngineProvider.overrideWithValue(FakeCoreEngine()),
      fileAccessProvider.overrideWithValue(FakePlatformFileAccess()),
      engineInitErrorProvider.overrideWithValue(null),
      libraryRepositoryProvider.overrideWith(
        (ref) async => FakeLibraryRepository(),
      ),
    ],
    child: MusicTagApp(router: createAppRouter(initialLocation: '/library')),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('library lists indexed songs and exposes search', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildLibraryApp());
    await tester.pumpAndSettle();

    expect(find.text('All Songs'), findsWidgets);
    expect(find.text('Sample Track'), findsOneWidget);
    expect(find.textContaining('1 track'), findsWidgets);

    await tester.enterText(find.byType(TextField).first, 'no-such-track');
    await tester.pumpAndSettle();
    expect(find.text('No indexed songs yet'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'sample');
    await tester.pumpAndSettle();
    expect(find.text('Sample Track'), findsOneWidget);
  });

  testWidgets('selecting a song fills the desktop inspector', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildLibraryApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sample Track'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Sample Artist'), findsWidgets);
    expect(find.text('FLAC'), findsWidgets);
    expect(find.text('Ambient'), findsWidgets);
  });

  testWidgets('albums grid opens a real album detail route', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildLibraryApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Albums'));
    await tester.pumpAndSettle();
    expect(find.text('Sample Album'), findsWidgets);

    await tester.tap(find.text('Sample Album').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Sample Album Artist'), findsWidgets);
    expect(find.text('Sample Track'), findsOneWidget);
  });
}
