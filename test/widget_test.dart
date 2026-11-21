import 'package:flutter/material.dart' show BackdropFilter, Brightness, Color, Colors;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_player/main.dart';
import 'package:liquid_player/providers/theme_provider.dart';
import 'package:liquid_player/ui/ui.dart';
import 'package:rust_core/rust_core.dart';

void main() {
  group('Design System: SurfaceLevel, SeededColorScheme & Superellipse', () {
    test('SurfaceLevel steps page -> card -> block -> inset and floors at inset', () {
      expect(SurfaceLevel.page.next, SurfaceLevel.card);
      expect(SurfaceLevel.card.next, SurfaceLevel.block);
      expect(SurfaceLevel.block.next, SurfaceLevel.inset);
      expect(SurfaceLevel.inset.next, SurfaceLevel.inset);
    });

    test('Dark mode surface levels monotonically increase in tone and support Pure Black', () {
      const seed = Color(0xFF0A84FF);
      final darkScheme = seededColorScheme(
        seedColor: seed,
        brightness: Brightness.dark,
      );

      final pageTone = SurfaceLevel.page.colorOf(darkScheme).tone;
      final cardTone = SurfaceLevel.card.colorOf(darkScheme).tone;
      final blockTone = SurfaceLevel.block.colorOf(darkScheme).tone;
      final insetTone = SurfaceLevel.inset.colorOf(darkScheme).tone;

      expect(cardTone, greaterThan(pageTone));
      expect(blockTone, greaterThan(cardTone));
      expect(insetTone, greaterThan(blockTone));

      final pureBlackScheme = seededColorScheme(
        seedColor: seed,
        brightness: Brightness.dark,
        isPureBlack: true,
      );
      expect(SurfaceLevel.page.colorOf(pureBlackScheme), Colors.black);
      expect(
        SurfaceLevel.card.colorOf(pureBlackScheme).tone,
        greaterThan(0.0),
      );
    });

    test('AppCorner.fit snaps to largest token <= 1/3 shortest side', () {
      expect(AppCorner.fit(90), AppCorner.xxl);
      expect(AppCorner.fit(72), AppCorner.xl);
      expect(AppCorner.fit(60), AppCorner.lg);
      expect(AppCorner.fit(48), AppCorner.md);
      expect(AppCorner.fit(24), AppCorner.sm);
      expect(AppCorner.fit(12), AppCorner.xs);
      expect(AppCorner.fit(9), AppCorner.none);
    });
  });

  group('Phase 1 Widget Tests: Liquid Glass Tiers, Dynamic Theme & Navigation', () {
    testWidgets(
      'LiquidGlassMode 3-tier switch toggles Ultra / Standard / None degradation',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const LiquidPlayerApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Default is Standard mode -> BackdropFilter is active on glass panes
        expect(container.read(appUiProvider).glassMode, LiquidGlassMode.standard);
        expect(find.byType(BackdropFilter), findsWidgets);

        // Switch to Ultra mode
        await tester.tap(find.text('极致液态玻璃 (Ultra)').first);
        await tester.pumpAndSettle();
        expect(container.read(appUiProvider).glassMode, LiquidGlassMode.ultra);
        expect(find.byType(BackdropFilter), findsWidgets);

        // Switch to None (Low-performance degradation mode) -> zero BackdropFilters!
        await tester.tap(find.text('纯色降级 (None / 省电)').first);
        await tester.pumpAndSettle();
        expect(container.read(appUiProvider).glassMode, LiquidGlassMode.none);
        expect(find.byType(BackdropFilter), findsNothing);
      },
    );

    testWidgets(
      'Switching demo lossless tracks updates dynamic HCT seed color and bilingual lyrics mode',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const LiquidPlayerApp(),
          ),
        );
        await tester.pumpAndSettle();

        final initialSeed = container.read(appUiProvider).seedColor;
        expect(initialSeed, const Color(0xFF0A84FF));

        // Tap the second demo track (First Love - 宇多田ヒカル)
        await tester.tap(find.text('First Love (2022 Mix)'));
        await tester.pumpAndSettle();

        expect(
          container.read(appUiProvider).seedColor,
          const Color(0xFF8E54E9),
        );
        expect(
          find.text('[02:16.40] You are always gonna be my love'),
          findsOneWidget,
        );
        expect(
          find.text('[02:16.40] 你将永远是我的挚爱'),
          findsOneWidget,
        );

        // Switch lyrics mode to "仅原文"
        await tester.ensureVisible(find.text('仅原文'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('仅原文'));
        await tester.pumpAndSettle();
        expect(
          container.read(appUiProvider).lyricsDisplayMode,
          LyricsDisplayMode.originalOnly,
        );
        expect(
          find.text('[02:16.40] 你将永远是我的挚爱'),
          findsNothing,
        );
      },
    );

    testWidgets(
      'Responsive shell renders floating LiquidNavigationDock on mobile and Chrome Sidebar on desktop',
      (tester) async {
        // Mobile viewport (< 680 dp)
        tester.view.physicalSize = const Size(420, 880);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          const ProviderScope(
            child: LiquidPlayerApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(LiquidNavigationDock), findsOneWidget);

        // Desktop viewport (>= 680 dp)
        tester.view.physicalSize = const Size(1100, 800);
        await tester.pumpAndSettle();

        expect(find.byType(LiquidNavigationDock), findsNothing);
        expect(find.text('Hi-Res Audio Engine'), findsOneWidget);
      },
    );
  });

  group('Phase 1 Rust FFI Bridge Verification (flutter_rust_bridge 2.13 + lofty)', () {
    test('RustCore FFI initializes and returns lofty capabilities and dominant seed color', () async {
      await initRustCore();
      expect(isRustCoreInitialized, isTrue);

      final status = getRustCoreStatus();
      expect(status.loftyReady, isTrue);
      expect(status.supportedFormats, containsAll(['FLAC', 'WAV', 'MP3']));

      final dominantArgb = extractDominantColorArgb(
        rgbaBytes: [
          24, 136, 240, 255,
          24, 136, 240, 255,
          24, 136, 240, 255,
          24, 136, 240, 255,
        ],
      );
      expect(dominantArgb, 0xFF1888F0);
    });
  });
}
