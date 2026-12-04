import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_tag_studio/features/library/probe_details_dialog.dart';

import 'support/test_doubles.dart';

void main() {
  setUp(() {});

  Future<void> pumpDialog(
    WidgetTester tester, {
    required int selectionCount,
  }) async {
    tester.view.physicalSize = const Size(1100, 1700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProbeDetailsDialog(
            probe: buildProbe(warnings: const ['No embedded artwork']),
            selectionCount: selectionCount,
          ),
        ),
      ),
    );
  }

  testWidgets('probe dialog displays parsed tags and technical properties', (
    tester,
  ) async {
    await pumpDialog(tester, selectionCount: 1);

    expect(find.text('sample.flac'), findsOneWidget);
    expect(find.textContaining('FLAC'), findsWidgets);
    expect(find.text('Sample Track'), findsOneWidget);
    expect(find.text('Sample Artist'), findsOneWidget);
    expect(find.text('Sample Album'), findsOneWidget);
    expect(find.text('Vorbis Comments'), findsWidgets);
    expect(find.text('3:35'), findsOneWidget);
    expect(find.textContaining('44.1 kHz'), findsOneWidget);
    expect(find.text('No embedded artwork'), findsOneWidget);
    expect(find.textContaining('Read-only inspection'), findsOneWidget);
  });

  testWidgets('probe dialog reports multi-selection count', (tester) async {
    await pumpDialog(tester, selectionCount: 4);

    expect(find.textContaining('4 files selected'), findsOneWidget);
  });

  testWidgets('probe dialog surfaces raw unknown tags', (tester) async {
    await pumpDialog(tester, selectionCount: 1);

    expect(find.textContaining('All raw tag entries (1)'), findsOneWidget);
  });
}
