import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/glass.dart';
import 'app/theme.dart';
import 'core/engine/core_engine.dart';
import 'src/rust/frb_generated.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Show a real window immediately. The Rust dylib is loaded afterwards so a
  // slow or broken FFI load can never leave the app as an invisible process.
  runApp(const _BootSplash());
  unawaited(_startEngineAndApp());
}

Future<void> _startEngineAndApp() async {
  Object? initError;
  try {
    await RustLib.init().timeout(const Duration(seconds: 10));
  } catch (error, stackTrace) {
    initError = error;
    debugPrint('Rust engine failed to initialize: $error\n$stackTrace');
  }

  runApp(
    ProviderScope(
      overrides: [engineInitErrorProvider.overrideWithValue(initError)],
      child: const MusicTagApp(),
    ),
  );
}

class _BootSplash extends StatelessWidget {
  const _BootSplash();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      builder: (context, child) =>
          GlassBackdrop(child: child ?? const SizedBox.shrink()),
      home: Scaffold(
        body: Center(
          child: GlassPanel(
            borderRadius: 28,
            blur: 30,
            padding: const EdgeInsets.fromLTRB(40, 36, 40, 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF9B7BFF), Color(0xFF5B3FD6)],
                    ),
                  ),
                  child: const Icon(
                    Icons.graphic_eq_rounded,
                    color: Colors.white,
                    size: 38,
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'MusicTag Studio',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(
                  'Starting the local engine…',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
