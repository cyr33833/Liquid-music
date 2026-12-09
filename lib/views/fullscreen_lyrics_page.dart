import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart' show Colors, Scaffold, Theme;
import 'package:flutter/services.dart' show HapticFeedback, SystemUiOverlayStyle;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/window/desktop_window_controller.dart';
import '../models/track.dart';
import '../providers/feedback_provider.dart';
import '../providers/playback_provider.dart';
import '../providers/theme_provider.dart';
import '../ui/ui.dart';
import '../widgets/bilingual_lyrics_view.dart';

/// Opens the Apple Music / BitChord-inspired full-screen pure lyrics experience.
Future<void> showFullScreenLyricsPage(
  BuildContext context, {
  String? fallbackOriginalLyric,
  String? fallbackTranslatedLyric,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  container
      .read(appUiProvider.notifier)
      .pushImmersiveOverlay(isFullscreenLyrics: true);

  try {
    await Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 300),
        reverseTransitionDuration: const Duration(milliseconds: 240),
        pageBuilder: (routeContext, _, _) => FullScreenLyricsPage(
          fallbackOriginalLyric: fallbackOriginalLyric,
          fallbackTranslatedLyric: fallbackTranslatedLyric,
        ),
        transitionsBuilder: (routeContext, animation, _, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.06),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          );
        },
      ),
    );
  } finally {
    try {
      container
          .read(appUiProvider.notifier)
          .popImmersiveOverlay(isFullscreenLyrics: true);
    } catch (_) {}
  }
}

class FullScreenLyricsPage extends ConsumerStatefulWidget {
  const FullScreenLyricsPage({
    super.key,
    this.fallbackOriginalLyric,
    this.fallbackTranslatedLyric,
  });

  final String? fallbackOriginalLyric;
  final String? fallbackTranslatedLyric;

  @override
  ConsumerState<FullScreenLyricsPage> createState() =>
      _FullScreenLyricsPageState();
}

class _FullScreenLyricsPageState extends ConsumerState<FullScreenLyricsPage> {
  double? _draggingSeekMs;

  void _cycleLyricsMode(
    AppUiNotifier uiNotifier,
    LyricsDisplayMode current,
  ) {
    const modes = LyricsDisplayMode.values;
    final next = modes[(modes.indexOf(current) + 1) % modes.length];
    uiNotifier.setLyricsDisplayMode(next);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final uiState = ref.watch(appUiProvider);
    final uiNotifier = ref.read(appUiProvider.notifier);
    final playbackState = ref.watch(playbackProvider);
    final playbackNotifier = ref.read(playbackProvider.notifier);
    final activeTrack = playbackState.currentTrack;

    final totalMs = playbackState.durationMs > 0
        ? playbackState.durationMs
        : (activeTrack?.durationMs ?? 240000);
    final safeTotalMs = math.max(1000, totalMs);
    final effectivePosMs =
        (_draggingSeekMs ?? playbackState.positionMs.toDouble()).clamp(
          0.0,
          safeTotalMs.toDouble(),
        );

    final effectiveLrc =
        (activeTrack?.embeddedLyrics != null &&
            activeTrack!.embeddedLyrics!.trim().isNotEmpty)
        ? activeTrack.embeddedLyrics!
        : '${widget.fallbackOriginalLyric ?? ''}\n'
              '${widget.fallbackTranslatedLyric ?? ''}'
              .trim();
    final parsedDoc = parseLyricsSafe(effectiveLrc);
    final activeIndex = findActiveLyricIndexSafe(
      parsedDoc,
      effectivePosMs.round(),
    );

    final seedColor = activeTrack?.seedColor ?? uiState.seedColor;
    final seedHsl = HSLColor.fromColor(seedColor);
    final topBg = HSLColor.fromAHSL(
      1.0,
      seedHsl.hue,
      (seedHsl.saturation * 0.62).clamp(0.18, 0.56),
      0.16,
    ).toColor();
    final midBg = HSLColor.fromAHSL(
      1.0,
      (seedHsl.hue + 18.0) % 360.0,
      (seedHsl.saturation * 0.54).clamp(0.14, 0.48),
      0.11,
    ).toColor();
    final bottomBg = HSLColor.fromAHSL(
      1.0,
      (seedHsl.hue + 34.0) % 360.0,
      (seedHsl.saturation * 0.48).clamp(0.10, 0.40),
      0.07,
    ).toColor();

    final artPath = activeTrack?.artworkCachePath;
    final hasArtworkBackdrop =
        artPath != null &&
        artPath.isNotEmpty &&
        File(artPath).existsSync() &&
        uiState.glassMode == LiquidGlassMode.standard;

    final posLabel = TrackModel.formatMilliseconds(effectivePosMs.round());
    final durLabel = TrackModel.formatMilliseconds(safeTotalMs);
    final isDesktopWidth =
        MediaQuery.sizeOf(context).width >=
        LiquidNavigationShell.desktopBreakpoint;
    final isDesktopWindows = Platform.isWindows && isDesktopWidth;
    final useAcrylic =
        isDesktopWindows && uiState.glassMode == LiquidGlassMode.standard;
    final horizontalPad = isDesktopWidth ? 40.0 : 20.0;
    final speedIsModified = (playbackState.speed - 1.0).abs() >= 0.05;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Scaffold(
      backgroundColor: useAcrylic ? Colors.transparent : bottomBg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (!useAcrylic) ...[
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [topBg, midBg, bottomBg],
                ),
              ),
            ),
            if (hasArtworkBackdrop)
              Opacity(
                opacity: 0.24,
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 52, sigmaY: 52),
                  child: Image.file(
                    File(artPath),
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                    cacheWidth: 256,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.22),
                    Colors.black.withValues(alpha: 0.14),
                    Colors.black.withValues(alpha: 0.42),
                  ],
                ),
              ),
            ),
          ] else
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
          colors: [
            topBg.withValues(alpha: 0.74),
            Colors.black.withValues(alpha: 0.72),
            Colors.black.withValues(alpha: 0.80),
          ],
                ),
              ),
            ),
          SafeArea(
            child: Padding(
              padding: EdgeInsets.only(
                top: isDesktopWindows
                    ? DesktopWindowTitleStrip.defaultHeight
                    : 0.0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 896),
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onVerticalDragEnd: isDesktopWidth
                            ? null
                            : (details) {
                                if ((details.primaryVelocity ?? 0) > 360) {
                                  Navigator.of(context).pop();
                                }
                              },
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            horizontalPad,
                            isDesktopWidth ? 12 : 6,
                            horizontalPad,
                            8,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!isDesktopWidth) ...[
                                DecoratedBox(
                                  decoration: ShapeDecoration(
                                    color: Colors.white.withValues(alpha: 0.24),
                                    shape: AppShape.full,
                                  ),
                                  child: const SizedBox(width: 36, height: 4),
                                ),
                                const SizedBox(height: 10),
                              ],
                              Row(
                                children: [
                                  TrackArtworkBox(
                                    seedColor: seedColor,
                                    artworkPath: activeTrack?.artworkCachePath,
                                    size: isDesktopWidth ? 48 : 44,
                                    corner: AppCorner.sm,
                                    glassRim: true,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          activeTrack?.title ??
                                              uiState.activeTrack.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTextStyle.headline.of(
                                            context,
                                            emphasized: true,
                                            color: Colors.white,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          activeTrack == null
                                              ? uiState.activeTrack.artist
                                              : '${activeTrack.artist} · ${activeTrack.album}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTextStyle.caption1.of(
                                            context,
                                            color: Colors.white.withValues(
                                              alpha: 0.78,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  PressSurface(
                                    key: const ValueKey('lyrics_mode_cycle_btn'),
                                    fill: Colors.white.withValues(alpha: 0.12),
                                    look: PressLook.tactile,
                                    shape: AppShape.all(
                                      AppCorner.control,
                                      side: BorderSide(
                                        color:
                                            Colors.white.withValues(alpha: 0.12),
                                        width: 1.0,
                                      ),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 7,
                                    ),
                                    onPressed: () {
                                      if (!isDesktopWidth) {
                                        unawaited(
                                          HapticFeedback.selectionClick(),
                                        );
                                      }
                                      _cycleLyricsMode(
                                        uiNotifier,
                                        uiState.lyricsDisplayMode,
                                      );
                                    },
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const GlyphIcon(
                                          AppGlyphs.lyrics,
                                          size: 15,
                                          color: Colors.white,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          uiState.lyricsDisplayMode.label,
                                          style: AppTextStyle.caption1.of(
                                            context,
                                            emphasized: true,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  PressSurface(
                                    key: const ValueKey(
                                      'lyrics_screen_close_btn',
                                    ),
                                    fill: Colors.white.withValues(alpha: 0.12),
                                    look: PressLook.tactile,
                                    shape: AppShape.all(
                                      AppCorner.control,
                                      side: BorderSide(
                                        color:
                                            Colors.white.withValues(alpha: 0.12),
                                        width: 1.0,
                                      ),
                                    ),
                                    padding: const EdgeInsets.all(8),
                                    onPressed: () => Navigator.of(context).pop(),
                                    child: const GlyphIcon(
                                      AppGlyphs.chevronDown,
                                      size: 18,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 896),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: isDesktopWidth ? 24.0 : 4.0,
                          ),
                          child: BilingualLyricsView(
                            document: parsedDoc,
                            activeIndex: activeIndex,
                            displayMode: uiState.lyricsDisplayMode,
                            immersive: true,
                            maxHeight: double.infinity,
                            onSeekToMs: (ms) {
                              unawaited(playbackNotifier.seekTo(ms));
                              ref
                                  .read(appFeedbackProvider.notifier)
                                  .show(
                                    '已跳转至 ${TrackModel.formatMilliseconds(ms)}',
                                    tone: StatusChipTone.primary,
                                    glyph: AppGlyphs.lyrics,
                                  );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 896),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          horizontalPad,
                          6,
                          horizontalPad,
                          20,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FluidTrackSlider(
                              value: effectivePosMs,
                              min: 0.0,
                              max: safeTotalMs.toDouble(),
                              activeColor: Colors.white,
                              inactiveColor: Colors.white.withValues(
                                alpha: 0.22,
                              ),
                              thumbColor: Colors.white,
                              restingTrackHeight: 3.5,
                              activeTrackHeight: 6.0,
                              thumbRadius: isDesktopWidth ? 6.5 : 7.0,
                              hitHeight: isDesktopWidth ? 24.0 : 36.0,
                              enableHaptics: !isDesktopWidth,
                              semanticLabel: '播放进度',
                              onChanged: (v) {
                                setState(() => _draggingSeekMs = v);
                              },
                              onChangeEnd: (v) {
                                setState(() => _draggingSeekMs = null);
                                unawaited(playbackNotifier.seekTo(v.round()));
                              },
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  posLabel,
                                  style: AppTextStyle.caption2
                                      .of(
                                        context,
                                        color: Colors.white.withValues(
                                          alpha: 0.78,
                                        ),
                                      )
                                      .copyWith(
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                ),
                                Text(
                                  durLabel,
                                  style: AppTextStyle.caption2
                                      .of(
                                        context,
                                        color: Colors.white.withValues(
                                          alpha: 0.78,
                                        ),
                                      )
                                      .copyWith(
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 420),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    PressSurface(
                                      fill: Colors.white.withValues(
                                        alpha: 0.10,
                                      ),
                                      look: PressLook.tactile,
                                      shape: AppShape.full,
                                      padding: const EdgeInsets.all(10),
                                      onPressed: () =>
                                          Navigator.of(context).pop(),
                                      child: const GlyphIcon(
                                        AppGlyphs.album,
                                        size: 20,
                                        color: Colors.white,
                                      ),
                                    ),
                                    PressSurface(
                                      fill: Colors.white.withValues(
                                        alpha: 0.10,
                                      ),
                                      look: PressLook.tactile,
                                      shape: AppShape.full,
                                      padding: const EdgeInsets.all(12),
                                      onPressed: () {
                                        if (!isDesktopWidth) {
                                          unawaited(
                                            HapticFeedback.selectionClick(),
                                          );
                                        }
                                        playbackNotifier.playPrevious();
                                      },
                                      child: const GlyphIcon(
                                        AppGlyphs.skipPrevious,
                                        size: 22,
                                        color: Colors.white,
                                      ),
                                    ),
                                    PressSurface(
                                      fill: Colors.white,
                                      look: PressLook.tactile,
                                      shape: AppShape.full,
                                      padding: const EdgeInsets.all(16),
                                      shadows: [
                                        BoxShadow(
                                          color: Colors.white.withValues(
                                            alpha: 0.24,
                                          ),
                                          blurRadius: 18,
                                          offset: const Offset(0, 6),
                                        ),
                                      ],
                                      onPressed: () {
                                        if (!isDesktopWidth) {
                                          unawaited(
                                            HapticFeedback.lightImpact(),
                                          );
                                        }
                                        playbackNotifier.togglePlayPause();
                                      },
                                      child: GlyphIcon(
                                        playbackState.isPlaying
                                            ? AppGlyphs.pause
                                            : AppGlyphs.play,
                                        size: 26,
                                        color: cs.scrim,
                                        fill: 1.0,
                                      ),
                                    ),
                                    PressSurface(
                                      fill: Colors.white.withValues(
                                        alpha: 0.10,
                                      ),
                                      look: PressLook.tactile,
                                      shape: AppShape.full,
                                      padding: const EdgeInsets.all(12),
                                      onPressed: () {
                                        if (!isDesktopWidth) {
                                          unawaited(
                                            HapticFeedback.selectionClick(),
                                          );
                                        }
                                        playbackNotifier.playNext();
                                      },
                                      child: const GlyphIcon(
                                        AppGlyphs.skipNext,
                                        size: 22,
                                        color: Colors.white,
                                      ),
                                    ),
                                    PressSurface(
                                      fill: const Color(0x00000000),
                                      look: PressLook.tactile,
                                      shape: AppShape.all(
                                        AppCorner.full,
                                        side: BorderSide(
                                          color: Colors.white.withValues(
                                            alpha: speedIsModified
                                                ? 0.42
                                                : 0.18,
                                          ),
                                          width: 1.0,
                                        ),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 11,
                                        vertical: 7,
                                      ),
                                      onPressed: () {
                                        if (!isDesktopWidth) {
                                          unawaited(
                                            HapticFeedback.selectionClick(),
                                          );
                                        }
                                        const presets = [0.8, 1.0, 1.25, 1.5];
                                        var nextIdx = 0;
                                        for (var i = 0;
                                            i < presets.length;
                                            i++) {
                                          if ((presets[i] -
                                                      playbackState.speed)
                                                  .abs() <
                                              0.05) {
                                            nextIdx = (i + 1) % presets.length;
                                            break;
                                          }
                                        }
                                        unawaited(
                                          playbackNotifier.setSpeed(
                                            presets[nextIdx],
                                          ),
                                        );
                                      },
                                      child: Text(
                                        '${playbackState.speed.toStringAsFixed(playbackState.speed == 1.0 ? 1 : 2)}x',
                                        style: AppTextStyle.caption1
                                            .of(
                                              context,
                                              emphasized: speedIsModified,
                                              color: Colors.white.withValues(
                                                alpha: speedIsModified
                                                    ? 1.0
                                                    : 0.82,
                                              ),
                                            )
                                            .copyWith(
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (isDesktopWindows)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: DesktopWindowTitleStrip(
                height: DesktopWindowTitleStrip.defaultHeight,
                backgroundColor: Colors.transparent,
                forceLightForeground: true,
                alwaysOnTop: uiState.alwaysOnTop,
                onToggleAlwaysOnTop: () =>
                    unawaited(uiNotifier.toggleAlwaysOnTop()),
                onCloseWindow: () {
                  uiNotifier.persistSettingsNow(sync: true);
                  playbackNotifier.persistCurrentStateNow(sync: true);
                  unawaited(DesktopWindowController.close());
                },
              ),
            ),
        ],
      ),
    ),
    );
  }
}
