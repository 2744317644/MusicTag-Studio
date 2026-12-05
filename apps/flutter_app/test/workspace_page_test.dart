import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_tag_studio/app/app.dart';
import 'package:music_tag_studio/app/router.dart';
import 'package:music_tag_studio/core/engine/core_engine.dart';
import 'package:music_tag_studio/core/platform/file_access.dart';
import 'package:music_tag_studio/data/library_repository.dart';
import 'package:music_tag_studio/features/tag_editor/tag_editor_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_doubles.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('folder workspace opens a folder and edits a selected row', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'app.locale': 'zh'});

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          coreEngineProvider.overrideWithValue(FakeCoreEngine()),
          libraryRepositoryProvider.overrideWith(
            (ref) async => FakeLibraryRepository(),
          ),
          fileAccessProvider.overrideWithValue(
            FakePlatformFileAccess(pickedDirectory: Uri.file(r'C:\Music')),
          ),
          engineInitErrorProvider.overrideWithValue(null),
        ],
        child: MusicTagApp(
          router: createAppRouter(initialLocation: '/workspace'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('打开文件夹'), findsOneWidget);
    await tester.tap(find.text('打开文件夹'));
    await tester.pumpAndSettle();

    expect(find.text('选择一首歌曲以编辑标签'), findsOneWidget);
    expect(find.text('Sample Track'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('workspace-row-7')));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(find.byType(TagEditorPage), findsOneWidget);
    expect(find.text('编辑标签'), findsOneWidget);
    expect(find.text('保存'), findsOneWidget);
  });

  testWidgets('view menu switches to the dark glass theme', (tester) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'app.locale': 'en'});

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          coreEngineProvider.overrideWithValue(FakeCoreEngine()),
          libraryRepositoryProvider.overrideWith(
            (ref) async => FakeLibraryRepository(),
          ),
          fileAccessProvider.overrideWithValue(FakePlatformFileAccess()),
          engineInitErrorProvider.overrideWithValue(null),
        ],
        child: MusicTagApp(
          router: createAppRouter(initialLocation: '/workspace'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('View'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Toggle theme'));
    await tester.pumpAndSettle();

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);

    final dialogTheme = Theme.of(tester.element(find.byType(Scaffold).first))
        .dialogTheme;
    expect(dialogTheme.backgroundColor!.a, lessThan(0.95));
    expect(dialogTheme.elevation, greaterThan(0));
  });
}
