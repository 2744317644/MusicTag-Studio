import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'core/engine/core_engine.dart';
import 'src/rust/frb_generated.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  Object? initError;
  try {
    await RustLib.init();
  } catch (error, stackTrace) {
    initError = error;
    debugPrint('Rust engine failed to initialize: $error\n$stackTrace');
  }

  runApp(
    ProviderScope(
      overrides: [
        engineInitErrorProvider.overrideWithValue(initError),
      ],
      child: const MusicTagApp(),
    ),
  );
}
