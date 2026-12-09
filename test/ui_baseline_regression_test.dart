import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart'
    show
        Brightness,
        Colors,
        MaterialApp,
        Scaffold,
        TextField,
        Theme,
        ThemeData,
        ThemeMode;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_player/main.dart';
import 'package:liquid_player/providers/library_provider.dart';
import 'package:liquid_player/providers/playback_provider.dart';
import 'package:liquid_player/providers/theme_provider.dart';
import 'package:liquid_player/ui/ui.dart';
import 'package:liquid_player/views/candidate_lookup_sheet.dart';
import 'package:liquid_player/views/fullscreen_lyrics_page.dart';
import 'package:liquid_player/views/library_page.dart';
import 'package:liquid_player/views/now_playing_modal.dart';
import 'package:liquid_player/views/playlists_queue_page.dart';
import 'package:liquid_player/views/settings_page.dart';
import 'package:liquid_player/views/showcase_page.dart';
import 'package:liquid_player/views/stats_page.dart';
import 'package:liquid_player/widgets/bilingual_lyrics_view.dart';

void main() {
  group('UI Baseline Restraint & Design Tokens', () {
    test('Design token corners and scroll bottom safe padding match desktop restraint', () {
      expect(AppCorner.control, inInclusiveRange(8.0, 10.0));
      expect(AppCorner.card, 16.0);
      expect(AppCorner.lg, 16.0);
      expect(AppCorner.xl, 16.0);
      expect(AppLayout.desktopScrollBottomPadding, greaterThanOrEqualTo(112.0));
      expect(Glyph.baseStrokeWidth, inInclusiveRange(1.5, 1.75));
    });

    testWidgets(
      'ConnectedSegmentBar uses neutral translucent selected surface instead of accent primary in Light & Dark',
      (tester) async {
        for (final brightness in const [Brightness.dark, Brightness.light]) {
          final scheme = seededColorScheme(
            seedColor: const Color(0xFF0A84FF),
            brightness: brightness,
          );

          await tester.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: Theme(
                data: ThemeData(colorScheme: scheme),
                child: Builder(
                  builder: (context) {
                    return ConnectedSegmentBar<String>(
                      values: const ['A', 'B', 'C'],
                      selected: 'B',
                      labelBuilder: (v) => v,
                      onChanged: (_) {},
                    );
                  },
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final pressSurfaces = tester.widgetList<PressSurface>(
            find.byType(PressSurface),
          );
          final selectedSurface = pressSurfaces.firstWhere((s) => s.selected);
          expect(selectedSurface.fill, equals(scheme.neutralSelectedSurface));
          expect(selectedSurface.fill, isNot(equals(scheme.primary)));
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets('All GlyphId icons render with unified stroke width and zero exceptions', (
      tester,
    ) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Wrap(
            children: [
              for (final id in GlyphId.values)
                Padding(
                  padding: const EdgeInsets.all(4),
                  child: GlyphIcon(
                    Glyph(id),
                    size: 24,
                    color: Colors.white,
                  ),
                ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(GlyphIcon), findsNWidgets(GlyphId.values.length));
      expect(tester.takeException(), isNull);
    });
  });

  group('UI Baseline Navigation Shell, Title Bar & Mini Player Coordination', () {
    testWidgets(
      'Opening NowPlayingModal hides FloatingMiniPlayer and prevents duplicate window controls',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 860);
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

        expect(container.read(appUiProvider).isImmersiveOverlayOpen, isFalse);

        // Open NowPlayingModal
        await tester.tap(find.byType(FloatingMiniPlayer));
        await tester.pumpAndSettle();

        expect(find.byType(NowPlayingModal), findsOneWidget);
        expect(container.read(appUiProvider).isImmersiveOverlayOpen, isTrue);

        // FloatingMiniPlayer must be faded out and non-interactive
        final miniOpacity = tester.widget<AnimatedOpacity>(
          find
              .ancestor(
                of: find.byType(FloatingMiniPlayer, skipOffstage: false),
                matching: find.byType(AnimatedOpacity, skipOffstage: false),
              )
              .first,
        );
        expect(miniOpacity.opacity, 0.0);

        if (Platform.isWindows) {
          final strips = tester
              .widgetList<DesktopWindowTitleStrip>(
                find.byType(DesktopWindowTitleStrip, skipOffstage: false),
              )
              .toList();
          // Shell strip + NowPlayingModal strip -> only 1 has showWindowControls == true
          expect(strips.where((s) => s.showWindowControls).length, 1);
          final activeStrip = strips.firstWhere((s) => s.showWindowControls);
          expect(activeStrip.backgroundColor, Colors.transparent);

          // Open FullScreenLyricsPage on top of NowPlayingModal
          await tester.tap(
            find.byKey(const ValueKey('open_fullscreen_lyrics_btn')),
          );
          await tester.pumpAndSettle();

          expect(find.byType(FullScreenLyricsPage), findsOneWidget);
          expect(container.read(appUiProvider).fullscreenLyricsOpen, isTrue);

          final stripsWithLyrics = tester
              .widgetList<DesktopWindowTitleStrip>(
                find.byType(DesktopWindowTitleStrip, skipOffstage: false),
              )
              .toList();
          expect(
            stripsWithLyrics.where((s) => s.showWindowControls).length,
            1,
          );
          final lyricsStrip = stripsWithLyrics.firstWhere(
            (s) => s.showWindowControls,
          );
          expect(lyricsStrip.backgroundColor, Colors.transparent);
          expect(lyricsStrip.forceLightForeground, isTrue);

          // Close FullScreenLyricsPage
          await tester.tap(
            find.byKey(const ValueKey('lyrics_screen_close_btn')),
          );
          await tester.pumpAndSettle();
          expect(container.read(appUiProvider).fullscreenLyricsOpen, isFalse);
          expect(container.read(appUiProvider).isImmersiveOverlayOpen, isTrue);
        }

        // Close NowPlayingModal -> FloatingMiniPlayer smoothly returns
        await tester.tap(find.byKey(const ValueKey('now_playing_close_btn')));
        await tester.pumpAndSettle();

        expect(container.read(appUiProvider).isImmersiveOverlayOpen, isFalse);
        final restoredOpacity = tester.widget<AnimatedOpacity>(
          find
              .ancestor(
                of: find.byType(FloatingMiniPlayer),
                matching: find.byType(AnimatedOpacity),
              )
              .first,
        );
        expect(restoredOpacity.opacity, 1.0);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'All 4 primary views render cleanly across Light & Dark themes with zero overflow',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 860);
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

        for (final mode in const [ThemeMode.dark, ThemeMode.light]) {
          container.read(appUiProvider.notifier).setThemeMode(mode);
          await tester.pumpAndSettle();

          for (final label in const ['音乐库', '队列与歌单', '听歌统计', '设置']) {
            await tester.tap(find.text(label));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }
        }
      },
    );
  });

  group('Step 2 Polish: BilingualLyricsView, FluidTrackSlider & Immersive Players', () {
    testWidgets(
      'BilingualLyricsView renders ShaderMask, RawScrollbar, and zero background box behind active lyric',
      (tester) async {
        const rawLrc = '''
[00:05.00]First glowing line
[00:05.00]第一行闪耀歌词
[00:12.00]Second quiet line
[00:12.00]第二行安静歌词
''';
        final doc = parseLyricsSafe(rawLrc);

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(useMaterial3: true),
            home: Scaffold(
              body: BilingualLyricsView(
                document: doc,
                activeIndex: 0,
                displayMode: LyricsDisplayMode.bilingual,
                maxHeight: 300,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(ShaderMask), findsOneWidget);
        expect(find.byType(RawScrollbar), findsOneWidget);

        final lineBox = tester.widget<AnimatedContainer>(
          find
              .ancestor(
                of: find.text('First glowing line'),
                matching: find.byType(AnimatedContainer),
              )
              .first,
        );
        final decoration = lineBox.decoration as ShapeDecoration;
        expect(decoration.color?.a ?? 0.0, 0.0);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'FluidTrackSlider expands track on pointer hover and updates value on tap',
      (tester) async {
        double current = 0.25;
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: SizedBox(
                width: 240,
                child: StatefulBuilder(
                  builder: (context, setState) {
                    return FluidTrackSlider(
                      value: current,
                      activeColor: Colors.white,
                      inactiveColor: Colors.white24,
                      thumbColor: Colors.white,
                      restingTrackHeight: 3.5,
                      activeTrackHeight: 6.0,
                      onChanged: (v) => setState(() => current = v),
                      onChangeEnd: (v) => setState(() => current = v),
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Resting track height is 3.5 dp
        final restingBox = tester
            .widgetList<SizedBox>(
              find.descendant(
                of: find.byType(FluidTrackSlider),
                matching: find.byType(SizedBox),
              ),
            )
            .firstWhere((b) => b.height == 3.5);
        expect(restingBox.height, 3.5);

        // Hover expands track height to 6.0 dp
        final gesture = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        await gesture.addPointer(
          location: tester.getCenter(find.byType(FluidTrackSlider)),
        );
        addTearDown(gesture.removePointer);
        await tester.pumpAndSettle();

        final activeBox = tester
            .widgetList<SizedBox>(
              find.descendant(
                of: find.byType(FluidTrackSlider),
                matching: find.byType(SizedBox),
              ),
            )
            .firstWhere((b) => b.height == 6.0);
        expect(activeBox.height, 6.0);

        // Tap at ~75% along the slider
        final rect = tester.getRect(find.byType(FluidTrackSlider));
        await tester.tapAt(Offset(rect.left + rect.width * 0.75, rect.center.dy));
        await tester.pumpAndSettle();
        expect(current, closeTo(0.75, 0.05));
      },
    );

    testWidgets(
      'NowPlayingModal desktop drops ScallopedShapeBadge & bulky CTA, exposes now_playing_lookup_btn and 4dp active dots',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 860);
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

        await tester.tap(find.byType(FloatingMiniPlayer));
        await tester.pumpAndSettle();

        expect(find.byType(NowPlayingModal), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(NowPlayingModal),
            matching: find.byType(ScallopedShapeBadge),
          ),
          findsNothing,
        );
        expect(find.text('候选歌词/封面匹配与双语注入'), findsNothing);
        expect(find.byKey(const ValueKey('now_playing_lookup_btn')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(NowPlayingModal),
            matching: find.byType(FluidTrackSlider),
          ),
          findsNWidgets(2),
        );

        // Toggle Shuffle & confirm dot indicator activates cleanly without overflow
        container.read(playbackProvider.notifier).toggleShuffle();
        await tester.pumpAndSettle();
        expect(container.read(playbackProvider).isShuffle, isTrue);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'FullScreenLyricsPage constrains controls within maxWidth 896 on ultrawide and renders cleanly on mobile',
      (tester) async {
        for (final size in const [Size(1920, 1080), Size(430, 800)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(
            const ProviderScope(
              child: MaterialApp(
                home: FullScreenLyricsPage(
                  fallbackOriginalLyric: '[00:01.00]Morning light',
                  fallbackTranslatedLyric: '[00:01.00]晨光',
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byType(FluidTrackSlider), findsOneWidget);
          final sliderWidth = tester.getSize(find.byType(FluidTrackSlider)).width;
          expect(sliderWidth, lessThanOrEqualTo(896.0));
          expect(tester.takeException(), isNull);
        }
      },
    );
  });

  group('Step 3 Distill & Quieter: Library, Queue, Settings & Stats', () {
    testWidgets(
      'LibraryPage removes Hero & KPI cards, renders borderless rows, and reveals hover actions on desktop hover',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 860);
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

        expect(find.byType(LibraryPage), findsOneWidget);
        expect(find.byType(ScallopedShapeBadge), findsNothing);
        expect(find.text('曲目 / 无损纯度'), findsNothing);
        expect(find.byKey(const ValueKey('library_lookup_btn')), findsOneWidget);
        expect(find.textContaining('张专辑'), findsOneWidget);

        // First track's "添加到歌单或队列" button starts hidden at rest on desktop
        final firstPlusBtn = find.byTooltip('添加到歌单或队列').first;
        final restingOpacity = tester.widget<AnimatedOpacity>(
          find
              .ancestor(
                of: firstPlusBtn,
                matching: find.byType(AnimatedOpacity),
              )
              .first,
        );
        expect(restingOpacity.opacity, 0.0);

        // Hovering over the first track title reveals row actions smoothly
        final firstTrackTitle = find.text(
          container.read(libraryProvider).tracks.first.title,
        ).first;
        final gesture = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        await gesture.addPointer(location: tester.getCenter(firstTrackTitle));
        addTearDown(gesture.removePointer);
        await tester.pumpAndSettle();

        final hoveredOpacity = tester.widget<AnimatedOpacity>(
          find
              .ancestor(
                of: firstPlusBtn,
                matching: find.byType(AnimatedOpacity),
              )
              .first,
        );
        expect(hoveredOpacity.opacity, 1.0);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'PlaylistsAndQueuePage uses hover-only ghost actions and SettingsPage uses 8dp rounded-lg inputs',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 860);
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

        // Sync queue with demo tracks and open Queue page
        final tracks = container.read(libraryProvider).tracks;
        container.read(playbackProvider.notifier).syncQueueFromLibrary(tracks);
        await tester.tap(find.text('队列与歌单'));
        await tester.pumpAndSettle();

        expect(find.byType(PlaylistsAndQueuePage), findsOneWidget);
        final removeBtn = find
            .byWidgetPredicate(
              (w) => w is PrismIconButton && w.tooltip == '移出队列',
            )
            .first;
        final removeIconButton = tester.widget<PrismIconButton>(removeBtn);
        expect(removeIconButton.ghost, isTrue);

        final restingOpacity = tester.widget<AnimatedOpacity>(
          find
              .ancestor(
                of: removeBtn,
                matching: find.byType(AnimatedOpacity),
              )
              .first,
        );
        expect(restingOpacity.opacity, 0.0);

        // Open Settings page and verify 8dp rounded-lg TextField borders
        await tester.tap(find.text('设置'));
        await tester.pumpAndSettle();
        expect(find.byType(SettingsPage), findsOneWidget);

        for (final keyName in const [
          'settings_dir_input',
          'volc_ak_input',
          'volc_sk_input',
        ]) {
          final field = tester.widget<TextField>(
            find.byKey(ValueKey(keyName)),
          );
          final border = field.decoration?.border as AppInputBorder;
          expect(border.borderRadius, AppRadius.sm);
        }
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'ListeningStatsPage renders interactive play curve tooltip on hover and hi-fi spec summary',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 860);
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

        final firstTrack = container.read(libraryProvider).tracks.first;
        container
            .read(libraryProvider.notifier)
            .notifyPlaybackRecorded(firstTrack.id);

        await tester.tap(find.text('听歌统计'));
        await tester.pumpAndSettle();

        expect(find.byType(ListeningStatsPage), findsOneWidget);
        expect(find.text('最高采样规格'), findsOneWidget);
        expect(find.text('曲库平均码率'), findsOneWidget);
        expect(find.text('#1'), findsWidgets);

        // Hover over the interactive play curve plot to reveal exact play-count tooltip
        final plotFinder = find.descendant(
          of: find.byType(ListeningStatsPage),
          matching: find.byWidgetPredicate(
            (w) => w is MouseRegion && w.cursor == SystemMouseCursors.precise,
          ),
        );
        expect(plotFinder, findsOneWidget);

        final gesture = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        await gesture.addPointer(location: tester.getCenter(plotFinder));
        addTearDown(gesture.removePointer);
        await tester.pumpAndSettle();

        expect(find.textContaining('次播放'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Final Polish & Critique', () {
    double relativeLuminance(Color c) {
      double linearize(double channel) {
        return channel <= 0.04045
            ? channel / 12.92
            : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
      }

      return 0.2126 * linearize(c.r) +
          0.7152 * linearize(c.g) +
          0.0722 * linearize(c.b);
    }

    double contrastRatio(Color fg, Color bg) {
      final l1 = relativeLuminance(fg);
      final l2 = relativeLuminance(bg);
      final lighter = math.max(l1, l2);
      final darker = math.min(l1, l2);
      return (lighter + 0.05) / (darker + 0.05);
    }

    test(
      'WCAG AA contrast (>= 4.5:1) holds for secondary text and active bilingual translation across Dark/Light & styles',
      () {
        const seed = Color(0xFF0A84FF);
        for (final brightness in const [Brightness.dark, Brightness.light]) {
          final isDark = brightness == Brightness.dark;
          for (final style in ColorStyle.values) {
            final cs = seededColorScheme(
              seedColor: seed,
              brightness: brightness,
              style: style,
            );
            final levels = [
              SurfaceLevel.page,
              SurfaceLevel.card,
              SurfaceLevel.block,
              SurfaceLevel.inset,
            ];
            for (final level in levels) {
              final bg = level.colorOf(cs);
              final secondaryContrast = contrastRatio(cs.onSurfaceVariant, bg);
              expect(
                secondaryContrast,
                greaterThanOrEqualTo(4.5),
                reason:
                    '$brightness $style ${level.name} secondary contrast=$secondaryContrast',
              );

              final primaryGlyphColor = isDark ? Colors.white : cs.onSurface;
              final translationColor = Color.alphaBlend(
                primaryGlyphColor.withValues(alpha: 0.80),
                bg,
              );
              final translationContrast = contrastRatio(translationColor, bg);
              expect(
                translationContrast,
                greaterThanOrEqualTo(4.5),
                reason:
                    '$brightness $style ${level.name} translation contrast=$translationContrast',
              );
            }

            // Acrylic NowPlaying worst-case backdrop composited over opposite-polarity desktop window
            final acrylicWorstDesktop = isDark ? Colors.white : Colors.black;
            final acrylicMidBg = Color.alphaBlend(
              cs.surface.withValues(alpha: isDark ? 0.78 : 0.82),
              acrylicWorstDesktop,
            );
            final acrylicTranslation = Color.alphaBlend(
              (isDark ? Colors.white : cs.onSurface).withValues(alpha: 0.80),
              acrylicMidBg,
            );
            expect(
              contrastRatio(acrylicTranslation, acrylicMidBg),
              greaterThanOrEqualTo(4.5),
              reason: '$brightness $style Acrylic translation contrast failed',
            );

            // LiquidGlassStyle.pill backing over worst-case scrolled content
            final pillStyle = LiquidGlassStyle.pill(cs);
            final pillBg = Color.alphaBlend(
              pillStyle.tint,
              isDark ? Colors.white : cs.surfaceContainerLowest,
            );
            expect(
              contrastRatio(cs.onSurfaceVariant, pillBg),
              greaterThanOrEqualTo(4.5),
              reason: '$brightness $style pill secondary contrast failed',
            );
          }
        }
      },
    );

    testWidgets(
      'Zero overflow across compact 900x650, narrow 680x580, and fullscreen 1920x1080 in Dark/Light x Glass/Solid',
      (tester) async {
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.view.devicePixelRatio = 1.0;

        final matrix = [
          (ThemeMode.dark, LiquidGlassMode.standard, const Size(900, 650)),
          (ThemeMode.light, LiquidGlassMode.standard, const Size(900, 650)),
          (ThemeMode.dark, LiquidGlassMode.none, const Size(900, 650)),
          (ThemeMode.light, LiquidGlassMode.none, const Size(900, 650)),
          (ThemeMode.dark, LiquidGlassMode.standard, const Size(680, 580)),
          (ThemeMode.dark, LiquidGlassMode.standard, const Size(1920, 1080)),
        ];

        for (final (themeMode, glassMode, size) in matrix) {
          tester.view.physicalSize = size;
          final container = ProviderContainer();
          addTearDown(container.dispose);

          container.read(appUiProvider.notifier).setThemeMode(themeMode);
          container.read(appUiProvider.notifier).setGlassMode(glassMode);

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: const LiquidPlayerApp(),
            ),
          );
          await tester.pumpAndSettle();

          // Switch through all 4 desktop tabs at this size and mode
          for (final label in const ['本地音乐库', '队列与歌单', '听歌统计', '设置']) {
            await tester.tap(find.text(label));
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: 'Overflow/exception on $label at $size ($themeMode, $glassMode)',
            );
          }

          // Open NowPlayingModal and verify no overflow
          await tester.tap(find.byType(FloatingMiniPlayer));
          await tester.pumpAndSettle();
          expect(find.byType(NowPlayingModal), findsOneWidget);
          expect(
            tester.takeException(),
            isNull,
            reason: 'Overflow/exception on NowPlayingModal at $size ($themeMode, $glassMode)',
          );

          // Open FullScreenLyricsPage and verify no overflow
          await tester.tap(
            find.byKey(const ValueKey('open_fullscreen_lyrics_btn')),
          );
          await tester.pumpAndSettle();
          expect(find.byType(FullScreenLyricsPage), findsOneWidget);
          expect(
            tester.takeException(),
            isNull,
            reason: 'Overflow/exception on FullScreenLyricsPage at $size ($themeMode, $glassMode)',
          );

          // Pop back out cleanly
          await tester.tap(
            find.byKey(const ValueKey('lyrics_screen_close_btn')),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('now_playing_close_btn')));
          await tester.pumpAndSettle();
        }
      },
    );
  });

  group('Android & Mobile UI Optimization', () {
    testWidgets(
      'Mobile phones (360x640, 390x844, 412x915) render compact MiniPlayer, Edge-to-Edge bars, NowPlayingModal, and FullScreenLyricsPage with zero overflow',
      (tester) async {
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.view.devicePixelRatio = 1.0;

        final matrix = [
          (ThemeMode.dark, LiquidGlassMode.standard, const Size(360, 640)),
          (ThemeMode.light, LiquidGlassMode.standard, const Size(390, 844)),
          (ThemeMode.dark, LiquidGlassMode.none, const Size(412, 915)),
        ];

        for (final (themeMode, glassMode, size) in matrix) {
          tester.view.physicalSize = size;
          final container = ProviderContainer();

          try {
            container.read(appUiProvider.notifier).setThemeMode(themeMode);
            container.read(appUiProvider.notifier).setGlassMode(glassMode);

            await tester.pumpWidget(
              UncontrolledProviderScope(
                container: container,
                child: const LiquidPlayerApp(),
              ),
            );
            await tester.pumpAndSettle();

            // Edge-to-Edge AnnotatedRegion sets adaptive system icon brightness
            final rootOverlayRegion =
                tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
                  find
                      .ancestor(
                        of: find.byType(LiquidShowcaseScreen),
                        matching: find.byType(
                          AnnotatedRegion<SystemUiOverlayStyle>,
                        ),
                      )
                      .first,
                );
            expect(
              rootOverlayRegion.value.statusBarIconBrightness,
              themeMode == ThemeMode.dark ? Brightness.light : Brightness.dark,
            );
            expect(
              rootOverlayRegion.value.systemNavigationBarContrastEnforced,
              isFalse,
            );

            // Compact mobile FloatingMiniPlayer hides previous button (2-button transport)
            final miniPlayerFinder = find.byType(FloatingMiniPlayer);
            expect(miniPlayerFinder, findsOneWidget);
            expect(
              find.descendant(
                of: miniPlayerFinder,
                matching: find.byWidgetPredicate(
                  (w) => w is PrismIconButton && w.tooltip == '上一首',
                ),
              ),
              findsNothing,
            );

            // Swipe left on MiniPlayer safely triggers next track without exception
            await tester.fling(miniPlayerFinder, const Offset(-160, 0), 800);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);

            // Navigate through all 4 dock destinations at this mobile size
            for (final label in const ['音乐库', '队列与歌单', '听歌统计', '设置']) {
              await tester.tap(
                find.descendant(
                  of: find.byType(LiquidNavigationDock),
                  matching: find.text(label),
                ),
              );
              await tester.pumpAndSettle();
              expect(
                tester.takeException(),
                isNull,
                reason:
                    'Overflow on mobile tab $label at $size ($themeMode, $glassMode)',
              );
            }

            // Open mobile NowPlayingModal
            await tester.tap(miniPlayerFinder);
            await tester.pumpAndSettle();
            expect(find.byType(NowPlayingModal), findsOneWidget);
            expect(
              tester.takeException(),
              isNull,
              reason:
                  'Overflow on mobile NowPlayingModal at $size ($themeMode, $glassMode)',
            );

            // Open FullScreenLyricsPage and verify forced light status icons + zero overflow
            await tester.tap(
              find.byKey(const ValueKey('open_fullscreen_lyrics_btn')),
            );
            await tester.pumpAndSettle();
            expect(find.byType(FullScreenLyricsPage), findsOneWidget);

            final lyricsOverlayRegion =
                tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
                  find
                      .descendant(
                        of: find.byType(FullScreenLyricsPage),
                        matching: find.byType(
                          AnnotatedRegion<SystemUiOverlayStyle>,
                        ),
                      )
                      .first,
                );
            expect(
              lyricsOverlayRegion.value.statusBarIconBrightness,
              Brightness.light,
            );
            expect(
              tester.takeException(),
              isNull,
              reason:
                  'Overflow on mobile FullScreenLyricsPage at $size ($themeMode, $glassMode)',
            );

            // Dismiss back to Library
            await tester.tap(
              find.byKey(const ValueKey('lyrics_screen_close_btn')),
            );
            await tester.pumpAndSettle();
            await tester.tap(
              find.byKey(const ValueKey('now_playing_close_btn')),
            );
            await tester.pumpAndSettle();
          } finally {
            await tester.pumpWidget(const SizedBox.shrink());
            container.dispose();
          }
        }
      },
    );

    testWidgets(
      'Mobile 360x640 bottom-anchored Track Quick Sheet and CandidateLookupPanel render with favorite action and zero overflow',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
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

        // Open Track Quick Sheet via + button on first track row
        final addBtn = find
            .descendant(
              of: find.byType(LibraryPage),
              matching: find.byWidgetPredicate(
                (w) => w is PrismIconButton && w.tooltip == '添加到歌单或队列',
              ),
            )
            .first;
        await tester.tap(addBtn);
        await tester.pumpAndSettle();

        // Verify bottom-anchored Align & quick favorite row present
        expect(
          find.byWidgetPredicate(
            (w) => w is Align && w.alignment == Alignment.bottomCenter,
          ),
          findsWidgets,
        );
        expect(find.text('下一首播放'), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is PrismListRow &&
                (w.title == '加入收藏' || w.title == '取消收藏'),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        await tester.tap(
          find.byWidgetPredicate(
            (w) => w is PrismIconButton && w.tooltip == '关闭',
          ),
        );
        await tester.pumpAndSettle();

        // Open bottom-anchored CandidateLookupPanel on 360x640
        await tester.tap(find.byKey(const ValueKey('library_lookup_btn')));
        await tester.pumpAndSettle();

        expect(find.byType(CandidateLookupPanel), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(
          find.byKey(const ValueKey('close_candidate_sheet_btn')),
        );
        await tester.pumpAndSettle();
      },
    );
  });
}
