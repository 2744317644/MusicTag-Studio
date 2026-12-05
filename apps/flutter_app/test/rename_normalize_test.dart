import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_tag_studio/data/library_repository.dart';
import 'package:music_tag_studio/features/library/normalize_dialog.dart';
import 'package:music_tag_studio/features/library/rename_dialog.dart';

import 'support/test_doubles.dart';

Widget _host(Widget child, FakeLibraryRepository repository) {
  return ProviderScope(
    overrides: [
      libraryRepositoryProvider.overrideWith((ref) async => repository),
    ],
    child: MaterialApp(home: Scaffold(body: child)),
  );
}

void main() {
  testWidgets('rename dialog previews a template before moving files', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(RenameDialog(songs: [fakeSong]), FakeLibraryRepository()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rename files from tags'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '%artist% - %title%');
    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();

    expect(find.textContaining('1 ready'), findsOneWidget);
    expect(find.textContaining('%artist% - %title%'), findsWidgets);
    expect(find.text('Rename'), findsWidgets);
  });

  testWidgets('normalize dialog previews and disables apply with no changes', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(NormalizeDialog(songs: [fakeSong]), FakeLibraryRepository()),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();

    expect(find.textContaining('0 change'), findsOneWidget);
    expect(find.textContaining('1 unchanged'), findsOneWidget);
    final apply = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Normalize'),
    );
    expect(apply.onPressed, isNull);
  });
}
