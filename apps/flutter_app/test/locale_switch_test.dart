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
  testWidgets('saved Chinese locale renders Chinese navigation', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'app.locale': 'zh'});
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    expect(find.text('首页'), findsWidgets);
    expect(find.text('全部歌曲'), findsWidgets);
    expect(find.text('设置'), findsWidgets);

    await tester.tap(find.text('设置').first);
    await tester.pumpAndSettle();

    expect(find.text('外观'), findsWidgets);
    expect(find.text('语言'), findsWidgets);
  });
}
