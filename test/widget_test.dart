import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_player/main.dart';
import 'package:liquid_player/providers/theme_provider.dart';
import 'package:liquid_player/ui/ui.dart';
import 'package:liquid_player/views/now_playing_modal.dart';
import 'package:rust_core/rust_core.dart';

void main() {
  group('Phase 1 Widget Tests: Liquid Glass Tiers, Dynamic Theme & Navigation', () {
    testWidgets(
      'LiquidGlassMode 2-tier switch toggles Standard / None degradation',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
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

        // Switch to Settings page ('设置') where LiquidGlassMode selector lives
        await tester.tap(find.text('设置'));
        await tester.pumpAndSettle();

        // Standard default
        expect(
          container.read(appUiProvider).glassMode,
          LiquidGlassMode.standard,
        );

        // Tap None (solid SurfaceLevel degradation for low-power devices)
        await tester.tap(find.text('纯色性能'));
        await tester.pumpAndSettle();
        expect(container.read(appUiProvider).glassMode, LiquidGlassMode.none);

        // Tap back to Standard
        await tester.tap(find.text('液态玻璃'));
        await tester.pumpAndSettle();
        expect(
          container.read(appUiProvider).glassMode,
          LiquidGlassMode.standard,
        );
      },
    );

    testWidgets(
      'Opening NowPlayingModal switches bilingual lyrics mode cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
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

        // Tap the FloatingMiniPlayer to open the full NowPlayingModal
        await tester.tap(find.byType(FloatingMiniPlayer));
        await tester.pumpAndSettle();

        expect(find.byType(NowPlayingModal), findsOneWidget);
        expect(find.text('同步双语歌词'), findsOneWidget);

        // Toggle lyrics display mode inside the modal
        await tester.tap(find.text('仅原文'));
        await tester.pumpAndSettle();
        expect(
          container.read(appUiProvider).lyricsDisplayMode,
          LyricsDisplayMode.originalOnly,
        );

        await tester.tap(find.text('仅译文'));
        await tester.pumpAndSettle();
        expect(
          container.read(appUiProvider).lyricsDisplayMode,
          LyricsDisplayMode.translationOnly,
        );
      },
    );

    testWidgets(
      'Responsive shell renders floating LiquidNavigationDock on mobile and Chrome Sidebar on desktop',
      (tester) async {
        // Mobile viewport (< 680 dp)
        tester.view.physicalSize = const Size(430, 880);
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
        expect(tester.takeException(), isNull);

        // Desktop viewport (>= 680 dp)
        tester.view.physicalSize = const Size(1100, 800);
        await tester.pumpAndSettle();

        expect(find.byType(LiquidNavigationDock), findsNothing);
        expect(find.text('音乐库'), findsOneWidget);
        expect(find.text('队列与歌单'), findsOneWidget);
        expect(find.text('听歌统计'), findsOneWidget);
        expect(find.text('设置'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    test('Seeded color scheme guarantees surface contrast ladder in light and dark modes', () {
      const seed = Color(0xFF0A84FF);
      final light = seededColorScheme(
        seedColor: seed,
        brightness: Brightness.light,
      );
      final dark = seededColorScheme(
        seedColor: seed,
        brightness: Brightness.dark,
        isPureBlack: true,
      );

      expect(SurfaceLevel.page.colorOf(light).tone, lessThan(97));
      expect(SurfaceLevel.card.colorOf(light).tone, greaterThan(97));
      expect(SurfaceLevel.page.colorOf(dark).toARGB32(), 0xFF000000);
      expect(
        SurfaceLevel.card.colorOf(dark).tone,
        greaterThan(SurfaceLevel.page.colorOf(dark).tone),
      );
    });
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
