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

Widget buildApp() {
  return ProviderScope(
    overrides: [
      coreEngineProvider.overrideWithValue(FakeCoreEngine()),
      fileAccessProvider.overrideWithValue(FakePlatformFileAccess()),
      engineInitErrorProvider.overrideWithValue(null),
      libraryRepositoryProvider.overrideWith(
        (ref) async => FakeLibraryRepository(),
      ),
    ],
    child: MusicTagApp(router: createAppRouter(initialLocation: '/home')),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('desktop shell exposes sidebar and inspector', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    expect(find.text('MusicTag'), findsOneWidget);
    expect(find.text('Your music, your rules.'), findsOneWidget);
    expect(find.text('Inspector'), findsOneWidget);
    expect(find.text('No track selected'), findsOneWidget);
    expect(find.text('Rust core online'), findsOneWidget);
    expect(find.textContaining('v1.2.3'), findsWidgets);
  });

  testWidgets('desktop navigation opens settings', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    expect(
      find.text('Engine, appearance, file access and online providers.'),
      findsOneWidget,
    );
    expect(find.text('Run self-test'), findsOneWidget);
    expect(find.text('MusicBrainz'), findsOneWidget);
  });

  testWidgets('online provider switches persist locally', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    final switches = find.byType(Switch);
    expect(switches, findsNWidgets(2));
    await tester.ensureVisible(switches.first);
    await tester.pumpAndSettle();
    await tester.tap(switches.first);
    await tester.pumpAndSettle();

    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getBool('online.musicbrainz'), isTrue);
  });

  testWidgets('mobile shell uses bottom navigation', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Library'), findsOneWidget);
    expect(find.text('Batch'), findsOneWidget);

    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Find tracks in your local library first'),
      findsOneWidget,
    );
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('settings self-test renders real report shape', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Run self-test'));
    await tester.pumpAndSettle();

    expect(find.text('Storage safety verified'), findsOneWidget);
    expect(find.textContaining('2 of 2 checks passed'), findsOneWidget);
    expect(find.text('temp write'), findsOneWidget);
    expect(find.text('conflict guard'), findsOneWidget);
  });
}
