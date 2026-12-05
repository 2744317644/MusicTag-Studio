import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_tag_studio/app/app.dart';
import 'package:music_tag_studio/app/router.dart';
import 'package:music_tag_studio/core/engine/core_engine.dart';
import 'package:music_tag_studio/core/platform/file_access.dart';
import 'package:music_tag_studio/data/library_repository.dart';
import 'package:music_tag_studio/src/rust/api.dart' as rust;
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_doubles.dart';

class _ThrowingRepository extends FakeLibraryRepository {
  @override
  rust.SongPage songs({
    String? search,
    String sort = 'title',
    bool favoriteOnly = false,
    int limit = 200,
    int offset = 0,
  }) {
    throw StateError('database is locked');
  }
}

Widget _buildApp(FakeLibraryRepository repository) {
  return ProviderScope(
    overrides: [
      coreEngineProvider.overrideWithValue(FakeCoreEngine()),
      fileAccessProvider.overrideWithValue(FakePlatformFileAccess()),
      engineInitErrorProvider.overrideWithValue(null),
      libraryRepositoryProvider.overrideWith((ref) async => repository),
    ],
    child: MusicTagApp(router: createAppRouter(initialLocation: '/library')),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('empty library renders a recoverable empty state', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_buildApp(FakeLibraryRepository(songs: [])));
    await tester.pumpAndSettle();

    expect(find.text('No indexed songs yet'), findsOneWidget);
    expect(
      find.textContaining('Your local index is empty'),
      findsOneWidget,
    );
    expect(find.text('Import music'), findsOneWidget);
  });

  testWidgets('database failure is shown instead of a blank page', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_buildApp(_ThrowingRepository()));
    await tester.pumpAndSettle();

    expect(find.text('Library unavailable'), findsOneWidget);
    expect(find.textContaining('database is locked'), findsOneWidget);
  });

  testWidgets('song subtitle separates fields with a real middle dot', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_buildApp(FakeLibraryRepository()));
    await tester.pumpAndSettle();

    expect(
      find.text('Sample Artist · Sample Album · FLAC'),
      findsOneWidget,
    );
  });
}
