import 'package:flutter/material.dart' show Brightness, MaterialApp, Scaffold, ThemeData;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rust_core/rust_core.dart';

import 'providers/theme_provider.dart';
import 'ui/ui.dart';
import 'views/showcase_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await initRustCore();
  } catch (_) {
    // Allows pure UI preview even if the native dynamic library is not bundled yet.
  }
  runApp(
    const ProviderScope(
      child: LiquidPlayerApp(),
    ),
  );
}

class LiquidPlayerApp extends ConsumerWidget {
  const LiquidPlayerApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uiState = ref.watch(appUiProvider);
    final lightScheme = uiState.schemeFor(Brightness.light);
    final darkScheme = uiState.schemeFor(Brightness.dark);

    return LiquidGlassHost(
      mode: uiState.glassMode,
      child: MaterialApp(
        title: 'Liquid Player',
        debugShowCheckedModeBanner: false,
        themeMode: uiState.themeMode,
        themeAnimationDuration: const Duration(milliseconds: 350),
        themeAnimationCurve: Curves.easeOutCubic,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: lightScheme,
          scaffoldBackgroundColor: SurfaceLevel.page.colorOf(lightScheme),
        ),
        darkTheme: ThemeData(
          useMaterial3: true,
          colorScheme: darkScheme,
          scaffoldBackgroundColor: SurfaceLevel.page.colorOf(darkScheme),
        ),
        home: const Scaffold(
          body: LiquidShowcaseScreen(),
        ),
      ),
    );
  }
}
