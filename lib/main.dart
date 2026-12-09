import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart'
    show
        Brightness,
        ColorScheme,
        Colors,
        InputDecorationTheme,
        MaterialApp,
        Scaffold,
        SwitchThemeData,
        Theme,
        ThemeData,
        ThemeMode,
        WidgetState,
        WidgetStateProperty;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rust_core/rust_core.dart';

import 'core/platform/android_platform_bridge.dart';
import 'core/translation/translation_provider.dart';
import 'core/window/desktop_window_controller.dart';
import 'database/library_database.dart';
import 'providers/library_provider.dart';
import 'providers/playback_provider.dart';
import 'providers/theme_provider.dart';
import 'ui/ui.dart';
import 'views/showcase_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final isFlutterTest = Platform.environment.containsKey('FLUTTER_TEST');
  if (!kIsWeb && Platform.isAndroid && !isFlutterTest) {
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
      ),
    );
    final paths = await AndroidPlatformBridge.getAppPaths();
    if (paths != null) {
      LibraryDatabase.configureAppPaths(
        storageDirPath: paths.filesDir,
        artworkCacheDirPath: paths.artworkCacheDir,
      );
      VolcengineCredentialStore.configureDefaultStorageDir(paths.filesDir);
    }
  }

  try {
    await initRustCore();
  } catch (_) {
    // Allows UI preview if the native dynamic library is not bundled.
  }
  runApp(
    const ProviderScope(
      child: LiquidPlayerApp(),
    ),
  );
}

class LiquidPlayerApp extends ConsumerStatefulWidget {
  const LiquidPlayerApp({super.key});

  @override
  ConsumerState<LiquidPlayerApp> createState() => _LiquidPlayerAppState();
}

class _LiquidPlayerAppState extends ConsumerState<LiquidPlayerApp>
    with WidgetsBindingObserver {
  bool? _lastSyncedDark;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final isFlutterTest = Platform.environment.containsKey('FLUTTER_TEST');
    if (!isFlutterTest) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (DesktopWindowController.isSupported) {
          final ui = ref.read(appUiProvider);
          if (ui.alwaysOnTop) {
            unawaited(DesktopWindowController.setAlwaysOnTop(true));
          }
          unawaited(
            DesktopWindowController.setMinimizeToTrayOnClose(
              ui.minimizeToTrayOnClose,
            ),
          );
          DesktopWindowController.setTrayActionHandler(
            onTogglePlay: () {
              unawaited(ref.read(playbackProvider.notifier).togglePlayPause());
            },
            onNextTrack: () {
              unawaited(ref.read(playbackProvider.notifier).playNext());
            },
            onQuit: () {
              ref.read(appUiProvider.notifier).persistSettingsNow(sync: true);
              ref
                  .read(playbackProvider.notifier)
                  .persistCurrentStateNow(sync: true);
              unawaited(DesktopWindowController.exitApp());
            },
          );
        }
        unawaited(_bootstrapAppLibrary());
      });
    }
  }

  @override
  void dispose() {
    DesktopWindowController.setTrayActionHandler();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(playbackProvider.notifier).syncOnAppResumed());
      return;
    }
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      ref.read(appUiProvider.notifier).persistSettingsNow(sync: true);
      ref.read(playbackProvider.notifier).persistCurrentStateNow(sync: true);
    }
  }

  Future<void> _bootstrapAppLibrary() async {
    if (!mounted) return;
    if (!kIsWeb && Platform.isAndroid) {
      final hasPerm = await AndroidPlatformBridge.hasAudioPermission();
      if (!hasPerm) {
        await AndroidPlatformBridge.requestAudioPermission();
      }
    }
    if (!mounted) return;
    final libNotifier = ref.read(libraryProvider.notifier);
    final tracks = await libNotifier.bootstrapLibraryAndAutoScan();
    if (!mounted) return;

    final playbackNotifier = ref.read(playbackProvider.notifier);
    await playbackNotifier.restoreFromLibraryAndSavedState(tracks);
  }

  void _syncNativeWindowTheme(ThemeMode mode, Brightness platformBrightness) {
    if (!DesktopWindowController.isSupported) return;
    final isDark = switch (mode) {
      ThemeMode.dark => true,
      ThemeMode.light => false,
      ThemeMode.system => platformBrightness == Brightness.dark,
    };
    if (_lastSyncedDark != isDark) {
      _lastSyncedDark = isDark;
      unawaited(DesktopWindowController.setTheme(isDark: isDark));
    }
  }

  SwitchThemeData _buildSwitchTheme(ColorScheme scheme) {
    final dark = scheme.brightness == Brightness.dark;
    return SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return Colors.white;
        }
        return scheme.onSurfaceVariant;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return dark
              ? Colors.white.withValues(alpha: 0.28)
              : scheme.onSurface.withValues(alpha: 0.78);
        }
        return scheme.onSurface.opacity12;
      }),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    );
  }

  InputDecorationTheme _buildInputDecorationTheme(ColorScheme scheme) {
    return InputDecorationTheme(
      border: AppShape.inputBorder(scheme),
      enabledBorder: AppShape.inputBorder(scheme),
      focusedBorder: AppShape.inputBorder(scheme, focused: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    final uiState = ref.watch(appUiProvider);
    final platformBrightness = MediaQuery.platformBrightnessOf(context);
    _syncNativeWindowTheme(uiState.themeMode, platformBrightness);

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
          fontFamily: kAppPrimaryFontFamily,
          fontFamilyFallback: kAppFontFamilyFallback,
          scaffoldBackgroundColor: SurfaceLevel.page.colorOf(lightScheme),
          switchTheme: _buildSwitchTheme(lightScheme),
          inputDecorationTheme: _buildInputDecorationTheme(lightScheme),
        ),
        darkTheme: ThemeData(
          useMaterial3: true,
          colorScheme: darkScheme,
          fontFamily: kAppPrimaryFontFamily,
          fontFamilyFallback: kAppFontFamilyFallback,
          scaffoldBackgroundColor: SurfaceLevel.page.colorOf(darkScheme),
          switchTheme: _buildSwitchTheme(darkScheme),
          inputDecorationTheme: _buildInputDecorationTheme(darkScheme),
        ),
        home: Builder(
          builder: (builderContext) {
            final isDark = Theme.of(builderContext).brightness == Brightness.dark;
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
                systemNavigationBarDividerColor: Colors.transparent,
                systemNavigationBarContrastEnforced: false,
                statusBarIconBrightness:
                    isDark ? Brightness.light : Brightness.dark,
                systemNavigationBarIconBrightness:
                    isDark ? Brightness.light : Brightness.dark,
                statusBarBrightness:
                    isDark ? Brightness.dark : Brightness.light,
              ),
              child: Scaffold(
                backgroundColor: uiState.desktopBackdropActive
                    ? Colors.transparent
                    : null,
                body: const LiquidShowcaseScreen(),
              ),
            );
          },
        ),
      ),
    );
  }
}
