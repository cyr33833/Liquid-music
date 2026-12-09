import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart'
    show ColorScheme, Colors, Scaffold, Theme;
import 'package:flutter/services.dart' show HapticFeedback, LogicalKeyboardKey;
import 'package:flutter/widgets.dart' hide RepeatMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rust_core/rust_core.dart' show ParsedLyricsDocument;

import '../core/window/desktop_window_controller.dart';
import '../models/track.dart';
import '../providers/feedback_provider.dart';
import '../providers/library_provider.dart';
import '../providers/playback_provider.dart';
import '../providers/theme_provider.dart';
import '../ui/ui.dart';
import '../widgets/bilingual_lyrics_view.dart';
import 'candidate_lookup_sheet.dart';
import 'fullscreen_lyrics_page.dart';

/// Opens the flagship adaptive Liquid Glass Now Playing screen:
/// Full-window immersive screen on both Desktop (with native Windows Acrylic
/// see-through backdrop) and Android / mobile viewports.
Future<void> showNowPlayingModal(
  BuildContext context, {
  String? fallbackOriginalLyric,
  String? fallbackTranslatedLyric,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final isMobile =
      Platform.isAndroid ||
      MediaQuery.sizeOf(context).width < LiquidNavigationShell.desktopBreakpoint;
  final initialBrightness = Theme.of(context).brightness;

  container.read(appUiProvider.notifier).pushImmersiveOverlay();

  try {
    await Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: true,
        transitionDuration: Duration(milliseconds: isMobile ? 300 : 240),
        reverseTransitionDuration: Duration(milliseconds: isMobile ? 240 : 200),
        pageBuilder: (routeContext, _, _) => NowPlayingModal(
          isFullScreen: true,
          fallbackOriginalLyric: fallbackOriginalLyric,
          fallbackTranslatedLyric: fallbackTranslatedLyric,
        ),
        transitionsBuilder: (routeContext, animation, _, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          if (isMobile) {
            return SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 1),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            );
          }
          return FadeTransition(
            opacity: curved,
            child: child,
          );
        },
      ),
    );
  } finally {
    final isFlutterTest = Platform.environment.containsKey('FLUTTER_TEST');
    if (!kIsWeb && Platform.isWindows && !isFlutterTest) {
      unawaited(
        DesktopWindowController.setWindowBackdrop(
          enabled: false,
          isDark: initialBrightness == Brightness.dark,
        ),
      );
    }
    try {
      final uiNotifier = container.read(appUiProvider.notifier);
      uiNotifier.setDesktopBackdropActive(false);
      uiNotifier.popImmersiveOverlay();
    } catch (_) {}
  }
}

class NowPlayingModal extends ConsumerStatefulWidget {
  const NowPlayingModal({
    super.key,
    this.isFullScreen = true,
    this.fallbackOriginalLyric,
    this.fallbackTranslatedLyric,
  });

  final bool isFullScreen;
  final String? fallbackOriginalLyric;
  final String? fallbackTranslatedLyric;

  @override
  ConsumerState<NowPlayingModal> createState() => _NowPlayingModalState();
}

class _NowPlayingModalState extends ConsumerState<NowPlayingModal> {
  double? _draggingSeekMs;
  bool? _lastSyncedAcrylic;
  bool? _lastSyncedDark;
  AppUiNotifier? _uiNotifier;

  static const List<double> _speedPresets = [0.8, 1.0, 1.25, 1.5];

  @override
  void initState() {
    super.initState();
    _uiNotifier = ref.read(appUiProvider.notifier);
  }

  @override
  void dispose() {
    final isFlutterTest = Platform.environment.containsKey('FLUTTER_TEST');
    if (!kIsWeb &&
        Platform.isWindows &&
        !isFlutterTest &&
        (_lastSyncedAcrylic ?? false)) {
      unawaited(
        DesktopWindowController.setWindowBackdrop(
          enabled: false,
          isDark: _lastSyncedDark ?? true,
        ),
      );
    }
    final notifier = _uiNotifier;
    if (notifier != null) {
      Future.microtask(() {
        try {
          notifier.setDesktopBackdropActive(false);
        } catch (_) {}
      });
    }
    super.dispose();
  }

  void _syncDesktopBackdrop({
    required bool wantAcrylic,
    required bool isDark,
  }) {
    if (_lastSyncedAcrylic == wantAcrylic && _lastSyncedDark == isDark) {
      return;
    }
    _lastSyncedAcrylic = wantAcrylic;
    _lastSyncedDark = isDark;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(appUiProvider.notifier).setDesktopBackdropActive(wantAcrylic);
      final isFlutterTest = Platform.environment.containsKey('FLUTTER_TEST');
      if (!kIsWeb && Platform.isWindows && !isFlutterTest) {
        unawaited(
          DesktopWindowController.setWindowBackdrop(
            enabled: wantAcrylic,
            isDark: isDark,
          ),
        );
      }
    });
  }

  void _cycleSpeed(PlaybackNotifier notifier, double current) {
    var nextIdx = 0;
    for (var i = 0; i < _speedPresets.length; i++) {
      if ((_speedPresets[i] - current).abs() < 0.05) {
        nextIdx = (i + 1) % _speedPresets.length;
        break;
      }
    }
    unawaited(notifier.setSpeed(_speedPresets[nextIdx]));
  }

  @override
  Widget build(BuildContext context) {
    final uiState = ref.watch(appUiProvider);
    final uiNotifier = ref.read(appUiProvider.notifier);
    final playbackState = ref.watch(playbackProvider);
    final playbackNotifier = ref.read(playbackProvider.notifier);
    final libraryState = ref.watch(libraryProvider);
    final libraryNotifier = ref.read(libraryProvider.notifier);
    final activeTrack = playbackState.currentTrack;

    // Resolve live favorite status from library index so heart reacts immediately
    var isFavorite = activeTrack?.isFavorite ?? false;
    if (activeTrack != null) {
      for (final item in libraryState.tracks) {
        if (item.id == activeTrack.id) {
          isFavorite = item.isFavorite;
          break;
        }
      }
    }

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
    final cs = Theme.of(context).colorScheme;
    final isDark = cs.brightness == Brightness.dark;
    final isMobileViewport =
        Platform.isAndroid ||
        MediaQuery.sizeOf(context).width <
            LiquidNavigationShell.desktopBreakpoint;
    final isFlutterTest = Platform.environment.containsKey('FLUTTER_TEST');
    final useAcrylic =
        !isMobileViewport &&
        !kIsWeb &&
        Platform.isWindows &&
        uiState.glassMode == LiquidGlassMode.standard;

    _syncDesktopBackdrop(
      wantAcrylic: useAcrylic && !isFlutterTest,
      isDark: isDark,
    );

    if (isMobileViewport) {
      return _buildFullScreenPlayer(
        context,
        uiState: uiState,
        activeTrack: activeTrack,
        isFavorite: isFavorite,
        playbackState: playbackState,
        playbackNotifier: playbackNotifier,
        libraryNotifier: libraryNotifier,
        safeTotalMs: safeTotalMs,
        effectivePosMs: effectivePosMs,
        parsedDoc: parsedDoc,
      );
    }

    return _buildDesktopFullScreenPlayer(
      context,
      cs: cs,
      uiState: uiState,
      uiNotifier: uiNotifier,
      activeTrack: activeTrack,
      isFavorite: isFavorite,
      playbackState: playbackState,
      playbackNotifier: playbackNotifier,
      libraryNotifier: libraryNotifier,
      safeTotalMs: safeTotalMs,
      effectivePosMs: effectivePosMs,
      parsedDoc: parsedDoc,
      useAcrylic: useAcrylic,
    );
  }

  Widget _buildDesktopFullScreenPlayer(
    BuildContext context, {
    required ColorScheme cs,
    required AppUiState uiState,
    required AppUiNotifier uiNotifier,
    required TrackModel? activeTrack,
    required bool isFavorite,
    required PlaybackState playbackState,
    required PlaybackNotifier playbackNotifier,
    required LibraryNotifier libraryNotifier,
    required int safeTotalMs,
    required double effectivePosMs,
    required ParsedLyricsDocument parsedDoc,
    required bool useAcrylic,
  }) {
    final isDark = cs.brightness == Brightness.dark;
    final pageBg = SurfaceLevel.page.colorOf(cs);
    final seedColor = activeTrack?.seedColor ?? uiState.seedColor;
    final artPath = activeTrack?.artworkCachePath;
    final hasArtworkBackdrop =
        !useAcrylic &&
        artPath != null &&
        artPath.isNotEmpty &&
        File(artPath).existsSync() &&
        uiState.glassMode == LiquidGlassMode.standard;

    final backPill = PressSurface(
      key: const ValueKey('now_playing_close_btn'),
      fill: cs.neutralSelectedSurface,
      shape: AppShape.all(
        AppCorner.control,
        side: BorderSide(color: cs.neutralSelectedBorder, width: 1.0),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      onPressed: () => Navigator.of(context).pop(),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GlyphIcon(
            AppGlyphs.chevronDown,
            size: 14,
            color: cs.neutralSelectedForeground,
          ),
          const SizedBox(width: 6),
          Text(
            '返回音乐库',
            style: AppTextStyle.caption1.of(
              context,
              emphasized: true,
              color: cs.neutralSelectedForeground,
            ),
          ),
        ],
      ),
    );

    final Widget topBar = Platform.isWindows
        ? DesktopWindowTitleStrip(
            height: DesktopWindowTitleStrip.defaultHeight,
            backgroundColor: Colors.transparent,
            showWindowControls: !uiState.fullscreenLyricsOpen,
            alwaysOnTop: uiState.alwaysOnTop,
            onToggleAlwaysOnTop: () => unawaited(uiNotifier.toggleAlwaysOnTop()),
            onCloseWindow: () {
              uiNotifier.persistSettingsNow(sync: true);
              playbackNotifier.persistCurrentStateNow(sync: true);
              unawaited(DesktopWindowController.close());
            },
            leading: backPill,
          )
        : Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: backPill,
            ),
          );

    final decoration = BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: useAcrylic
            ? (isDark
                  ? [
                      Color.lerp(
                        cs.surface,
                        seedColor,
                        0.20,
                      )!
                          .withValues(alpha: 0.72),
                      cs.surface.withValues(alpha: 0.78),
                      cs.surface.withValues(alpha: 0.84),
                    ]
                  : [
                      Color.lerp(
                        cs.surface,
                        seedColor,
                        0.14,
                      )!
                          .withValues(alpha: 0.76),
                      cs.surface.withValues(alpha: 0.82),
                      cs.surface.withValues(alpha: 0.88),
                    ])
            : [
                seedColor.withValues(alpha: isDark ? 0.20 : 0.12),
                pageBg.withValues(alpha: hasArtworkBackdrop ? 0.72 : 1.0),
                pageBg.withValues(alpha: hasArtworkBackdrop ? 0.88 : 1.0),
              ],
        stops: const [0.0, 0.55, 1.0],
      ),
    );

    final topInset = Platform.isWindows
        ? DesktopWindowTitleStrip.defaultHeight
        : 48.0;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).pop(),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: useAcrylic ? Colors.transparent : pageBg,
          body: Stack(
            fit: StackFit.expand,
            children: [
              if (!useAcrylic) Positioned.fill(child: ColoredBox(color: pageBg)),
              if (hasArtworkBackdrop)
                Positioned.fill(
                  child: Opacity(
                    opacity: isDark ? 0.16 : 0.08,
                    child: ImageFiltered(
                      imageFilter: ImageFilter.blur(sigmaX: 60, sigmaY: 60),
                      child: Image.file(
                        File(artPath),
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                        cacheWidth: 256,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
                ),
              Positioned.fill(
                child: DecoratedBox(decoration: decoration),
              ),
              Positioned.fill(
                child: Padding(
                  padding: EdgeInsets.only(top: topInset),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1280),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final isCompactDesktop = constraints.maxWidth < 960;
                          final hPad = isCompactDesktop ? 24.0 : 40.0;
                          final dividerGap = isCompactDesktop ? 20.0 : 32.0;
                          final innerWidth = math.max(
                            0.0,
                            constraints.maxWidth - hPad * 2,
                          );
                          final innerHeight = math.max(
                            0.0,
                            constraints.maxHeight - 40.0,
                          );
                          final leftColWidth =
                              (innerWidth - dividerGap * 2 - 1.0) * (5 / 12);
                          final maxArtByWidth = math.max(
                            156.0,
                            leftColWidth - 28.0,
                          );
                          final maxArtByHeight =
                              (innerHeight * 0.38).clamp(160.0, 286.0);
                          final artSize = math
                              .min(maxArtByWidth, maxArtByHeight)
                              .clamp(156.0, 286.0);

                          return Padding(
                            padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 28),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  flex: 5,
                                  child: Center(
                                    child: SingleChildScrollView(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: isCompactDesktop ? 10 : 14,
                                        vertical: 10,
                                      ),
                                      child: _buildLeftPlayerColumn(
                                        context,
                                        cs: cs,
                                        activeTrack: activeTrack,
                                        isFavorite: isFavorite,
                                        playbackState: playbackState,
                                        playbackNotifier: playbackNotifier,
                                        libraryNotifier: libraryNotifier,
                                        safeTotalMs: safeTotalMs,
                                        effectivePosMs: effectivePosMs,
                                        artworkSize: artSize,
                                      ),
                                    ),
                                  ),
                                ),
                                SizedBox(width: dividerGap),
                                const HairlineDivider(vertical: true),
                                SizedBox(width: dividerGap),
                                Expanded(
                                  flex: 7,
                                  child: _buildRightLyricsColumn(
                                    context,
                                    cs: cs,
                                    uiState: uiState,
                                    uiNotifier: uiNotifier,
                                    activeTrack: activeTrack,
                                    playbackState: playbackState,
                                    playbackNotifier: playbackNotifier,
                                    parsedDoc: parsedDoc,
                                    maxHeight: double.infinity,
                                    showCloseButton: false,
                                    expandLyrics: true,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: topBar,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLeftPlayerColumn(
    BuildContext context, {
    required ColorScheme cs,
    required TrackModel? activeTrack,
    required bool isFavorite,
    required PlaybackState playbackState,
    required PlaybackNotifier playbackNotifier,
    required LibraryNotifier libraryNotifier,
    required int safeTotalMs,
    required double effectivePosMs,
    double artworkSize = 220,
  }) {
    final seedColor = activeTrack?.seedColor ?? cs.primary;
    final posLabel = TrackModel.formatMilliseconds(effectivePosMs.round());
    final durLabel = TrackModel.formatMilliseconds(safeTotalMs);
    final isDark = cs.brightness == Brightness.dark;
    final speedIsModified = (playbackState.speed - 1.0).abs() >= 0.05;
    final compactTransport = artworkSize < 190;
    final modeBtnSize = compactTransport ? 34.0 : 38.0;
    final skipBtnSize = compactTransport ? 40.0 : 44.0;
    final playBtnSize = compactTransport ? 50.0 : 56.0;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 380),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 6),
          TrackArtworkBox(
            seedColor: seedColor,
            artworkPath: activeTrack?.artworkCachePath,
            size: artworkSize,
            corner: AppCorner.card,
            glassRim: true,
            isActive: playbackState.isPlaying,
            shadows: [
              BoxShadow(
                color: seedColor.withValues(alpha: isDark ? 0.34 : 0.24),
                blurRadius: 42,
                spreadRadius: -6,
                offset: const Offset(0, 18),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.38 : 0.14),
                blurRadius: 16,
                spreadRadius: -4,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      activeTrack?.title ?? uiFallbackTitle(ref),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.title2.of(context, emphasized: true),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      activeTrack == null
                          ? 'Liquid Audio Engine'
                          : '${activeTrack.artist} · ${activeTrack.album}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.subheadline.of(
                        context,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (activeTrack != null) ...[
                const SizedBox(width: 8),
                PrismIconButton(
                  glyph: AppGlyphs.heart,
                  tooltip: isFavorite ? '取消收藏' : '加入收藏',
                  ghost: true,
                  active: isFavorite,
                  activeForegroundColor: cs.destructive,
                  size: 36,
                  onPressed: () {
                    libraryNotifier.toggleFavorite(activeTrack.id);
                    playbackNotifier.syncQueueFromLibrary(
                      ref.read(libraryProvider).tracks,
                    );
                  },
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              activeTrack?.formatBadge ?? 'Lossless Ready',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.caption2
                  .of(context, color: cs.onSurfaceVariant)
                  .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ),
          const SizedBox(height: 14),

          // Hover-expanding seek bar
          FluidTrackSlider(
            value: effectivePosMs,
            min: 0.0,
            max: safeTotalMs.toDouble(),
            activeColor: cs.primary,
            inactiveColor: cs.onSurface.opacity12,
            thumbColor: isDark ? Colors.white : cs.primary,
            restingTrackHeight: 3.5,
            activeTrackHeight: 6.0,
            thumbRadius: 6.5,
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
                    .of(context, color: cs.onSurfaceVariant)
                    .copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
              ),
              Text(
                durLabel,
                style: AppTextStyle.caption2
                    .of(context, color: cs.onSurfaceVariant)
                    .copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Symmetrical 5-button transport hierarchy
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              PrismIconButton(
                glyph: AppGlyphs.shuffle,
                tooltip: playbackState.isShuffle ? '随机播放已开启' : '开启随机播放',
                ghost: true,
                active: playbackState.isShuffle,
                showActiveDot: true,
                size: modeBtnSize,
                onPressed: playbackNotifier.toggleShuffle,
              ),
              PrismIconButton(
                glyph: AppGlyphs.skipPrevious,
                tooltip: '上一首',
                ghost: true,
                circular: true,
                foregroundColor: cs.onSurface,
                size: skipBtnSize,
                onPressed: playbackNotifier.playPrevious,
              ),
              PrismIconButton(
                glyph: playbackState.isPlaying
                    ? AppGlyphs.pause
                    : AppGlyphs.play,
                tooltip: playbackState.isPlaying ? '暂停' : '播放',
                filled: true,
                size: playBtnSize,
                shadows: [
                  BoxShadow(
                    color: cs.primary.withValues(alpha: 0.30),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
                onPressed: playbackNotifier.togglePlayPause,
              ),
              PrismIconButton(
                glyph: AppGlyphs.skipNext,
                tooltip: '下一首',
                ghost: true,
                circular: true,
                foregroundColor: cs.onSurface,
                size: skipBtnSize,
                onPressed: playbackNotifier.playNext,
              ),
              PrismIconButton(
                glyph: playbackState.repeatMode == RepeatMode.one
                    ? AppGlyphs.repeatOne
                    : AppGlyphs.repeat,
                tooltip: '循环模式: ${playbackState.repeatMode.label}',
                ghost: true,
                active: playbackState.repeatMode != RepeatMode.off,
                showActiveDot: true,
                size: modeBtnSize,
                onPressed: playbackNotifier.cycleRepeatMode,
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Frameless lightweight volume + speed capsule
          Row(
            children: [
              GlyphIcon(
                AppGlyphs.volume,
                size: 15,
                color: cs.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FluidTrackSlider(
                  value: playbackState.volume.clamp(0.0, 1.0),
                  activeColor: cs.onSurface.opacity80,
                  inactiveColor: cs.onSurface.opacity12,
                  thumbColor: isDark ? Colors.white : cs.onSurface,
                  restingTrackHeight: 3.0,
                  activeTrackHeight: 6.0,
                  thumbRadius: 5.5,
                  semanticLabel: '音量',
                  onChanged: (v) {
                    unawaited(playbackNotifier.setVolume(v));
                  },
                  onChangeEnd: (v) {
                    unawaited(playbackNotifier.setVolume(v));
                  },
                ),
              ),
              const SizedBox(width: 10),
              PressSurface(
                fill: const Color(0x00000000),
                look: PressLook.tactile,
                shape: AppShape.all(
                  AppCorner.full,
                  side: BorderSide(
                    color: speedIsModified
                        ? cs.primary.withValues(alpha: 0.35)
                        : cs.onSurface.opacity12,
                    width: 1.0,
                  ),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 3,
                ),
                semanticLabel: '切换倍速',
                onPressed: () =>
                    _cycleSpeed(playbackNotifier, playbackState.speed),
                child: Text(
                  '${playbackState.speed.toStringAsFixed(playbackState.speed == 1.0 ? 1 : 2)}x',
                  style: AppTextStyle.caption2
                      .of(
                        context,
                        emphasized: speedIsModified,
                        color: speedIsModified
                            ? cs.primary
                            : cs.onSurfaceVariant,
                      )
                      .copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRightLyricsColumn(
    BuildContext context, {
    required ColorScheme cs,
    required AppUiState uiState,
    required AppUiNotifier uiNotifier,
    TrackModel? activeTrack,
    required PlaybackState playbackState,
    required PlaybackNotifier playbackNotifier,
    required ParsedLyricsDocument parsedDoc,
    required double maxHeight,
    bool showCloseButton = true,
    bool expandLyrics = false,
  }) {
    final activeIndex = findActiveLyricIndexSafe(
      parsedDoc,
      playbackState.positionMs,
    );
    final header = Wrap(
      spacing: 10,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.spaceBetween,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            GlyphIcon(
              AppGlyphs.lyrics,
              size: 18,
              color: cs.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Text(
              '同步双语歌词',
              style: AppTextStyle.headline.of(context, emphasized: true),
            ),
          ],
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ConnectedSegmentBar<LyricsDisplayMode>(
              values: LyricsDisplayMode.values,
              selected: uiState.lyricsDisplayMode,
              scrollable: true,
              labelBuilder: (m) => m.label,
              onChanged: uiNotifier.setLyricsDisplayMode,
            ),
            if (activeTrack != null)
              PrismIconButton(
                key: const ValueKey('now_playing_lookup_btn'),
                glyph: AppGlyphs.sparkles,
                tooltip: '匹配歌词/封面与双语注入',
                ghost: true,
                size: 34,
                onPressed: () {
                  unawaited(
                    showCandidateLookupDialog(context, ref, activeTrack),
                  );
                },
              ),
            PrismIconButton(
              key: const ValueKey('open_fullscreen_lyrics_btn'),
              glyph: AppGlyphs.expand,
              tooltip: '全屏歌词',
              ghost: true,
              size: 34,
              onPressed: () {
                unawaited(
                  showFullScreenLyricsPage(
                    context,
                    fallbackOriginalLyric: widget.fallbackOriginalLyric,
                    fallbackTranslatedLyric: widget.fallbackTranslatedLyric,
                  ),
                );
              },
            ),
            if (showCloseButton)
              PrismIconButton(
                key: const ValueKey('now_playing_close_btn'),
                glyph: AppGlyphs.close,
                tooltip: '关闭',
                ghost: true,
                size: 34,
                onPressed: () => Navigator.of(context).pop(),
              ),
          ],
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        const SizedBox(height: 12),
        if (expandLyrics || showCloseButton)
          Expanded(
            child: BilingualLyricsView(
              document: parsedDoc,
              activeIndex: activeIndex,
              displayMode: uiState.lyricsDisplayMode,
              maxHeight: maxHeight,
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
          )
        else
          BilingualLyricsView(
            document: parsedDoc,
            activeIndex: activeIndex,
            displayMode: uiState.lyricsDisplayMode,
            maxHeight: maxHeight,
            onSeekToMs: (ms) {
              unawaited(playbackNotifier.seekTo(ms));
            },
          ),
      ],
    );
  }

  Widget _buildFullScreenPlayer(
    BuildContext context, {
    required AppUiState uiState,
    required TrackModel? activeTrack,
    required bool isFavorite,
    required PlaybackState playbackState,
    required PlaybackNotifier playbackNotifier,
    required LibraryNotifier libraryNotifier,
    required int safeTotalMs,
    required double effectivePosMs,
    required ParsedLyricsDocument parsedDoc,
  }) {
    final cs = Theme.of(context).colorScheme;
    final isDark = cs.brightness == Brightness.dark;
    final pageBg = SurfaceLevel.page.colorOf(cs);
    final seedColor = activeTrack?.seedColor ?? uiState.seedColor;
    final artPath = activeTrack?.artworkCachePath;
    final hasArtworkBackdrop =
        artPath != null &&
        artPath.isNotEmpty &&
        File(artPath).existsSync() &&
        uiState.glassMode == LiquidGlassMode.standard;
    final posLabel = TrackModel.formatMilliseconds(effectivePosMs.round());
    final durLabel = TrackModel.formatMilliseconds(safeTotalMs);
    final activeIdx = findActiveLyricIndexSafe(
      parsedDoc,
      effectivePosMs.round(),
    );
    final activeLine = parsedDoc.lines.isEmpty
        ? null
        : parsedDoc.lines[activeIdx.clamp(0, parsedDoc.lines.length - 1)];
    final previewLine = activeLine?.originalText ?? '轻触打开全屏歌词';
    final rawTranslation = activeLine?.translatedText?.trim();
    final previewTranslation =
        (rawTranslation != null &&
            rawTranslation.isNotEmpty &&
            uiState.lyricsDisplayMode != LyricsDisplayMode.originalOnly)
        ? rawTranslation
        : null;

    void openLyrics() {
      unawaited(HapticFeedback.selectionClick());
      unawaited(
        showFullScreenLyricsPage(
          context,
          fallbackOriginalLyric: widget.fallbackOriginalLyric,
          fallbackTranslatedLyric: widget.fallbackTranslatedLyric,
        ),
      );
    }

    return Scaffold(
      backgroundColor: pageBg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(child: ColoredBox(color: pageBg)),
          if (hasArtworkBackdrop)
            Positioned.fill(
              child: Opacity(
                opacity: isDark ? 0.18 : 0.10,
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 56, sigmaY: 56),
                  child: Image.file(
                    File(artPath),
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                    cacheWidth: 256,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    seedColor.withValues(alpha: isDark ? 0.24 : 0.14),
                    pageBg.withValues(alpha: hasArtworkBackdrop ? 0.78 : 1.0),
                    pageBg.withValues(alpha: hasArtworkBackdrop ? 0.92 : 1.0),
                  ],
                  stops: const [0.0, 0.50, 1.0],
                ),
              ),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compactHeight = constraints.maxHeight < 680;
                final artSize = math
                    .min(
                      constraints.maxWidth - 56,
                      constraints.maxHeight * (compactHeight ? 0.30 : 0.35),
                    )
                    .clamp(156.0, 310.0);
                final useScroll = constraints.maxHeight < 600;

                final contentChildren = <Widget>[
                  GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onVerticalDragEnd: (details) {
                      if ((details.primaryVelocity ?? 0) > 360) {
                        Navigator.of(context).pop();
                      }
                    },
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Center(
                          child: DecoratedBox(
                            decoration: ShapeDecoration(
                              color: cs.onSurface.withValues(alpha: 0.22),
                              shape: AppShape.full,
                            ),
                            child: const SizedBox(width: 36, height: 4),
                          ),
                        ),
                        SizedBox(height: compactHeight ? 4 : 8),
                        // Top navigation & lossless badge
                        Row(
                          children: [
                            PrismIconButton(
                              key: const ValueKey('now_playing_close_btn'),
                              glyph: AppGlyphs.chevronDown,
                              tooltip: '收起',
                              ghost: true,
                              size: 38,
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                            Expanded(
                              child: Center(
                                child: SuperellipseBox(
                                  color: SurfaceLevel.block.colorOf(cs),
                                  corner: AppCorner.full,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 5,
                                  ),
                                  child: Text(
                                    activeTrack?.formatBadge ??
                                        'Lossless Ready',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTextStyle.caption2
                                        .of(
                                          context,
                                          emphasized: true,
                                          color: cs.onSurfaceVariant,
                                        )
                                        .copyWith(
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                  ),
                                ),
                              ),
                            ),
                            if (activeTrack != null)
                              PrismIconButton(
                                key: const ValueKey('now_playing_lookup_btn'),
                                glyph: AppGlyphs.sparkles,
                                tooltip: '匹配歌词/封面与双语注入',
                                ghost: true,
                                size: 38,
                                onPressed: () {
                                  unawaited(
                                    showCandidateLookupDialog(
                                      context,
                                      ref,
                                      activeTrack,
                                    ),
                                  );
                                },
                              )
                            else
                              const SizedBox(width: 38),
                          ],
                        ),
                        SizedBox(height: compactHeight ? 8 : 16),
                        // Pure clean Hero Cover Art with Ambient Shadow & 1px Glass Rim
                        Center(
                          child: TrackArtworkBox(
                            seedColor: seedColor,
                            artworkPath: activeTrack?.artworkCachePath,
                            size: artSize,
                            corner: AppCorner.card,
                            glassRim: true,
                            shadows: [
                              BoxShadow(
                                color: seedColor.withValues(
                                  alpha: isDark ? 0.34 : 0.24,
                                ),
                                blurRadius: 36,
                                spreadRadius: -6,
                                offset: const Offset(0, 16),
                              ),
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: isDark ? 0.34 : 0.14,
                                ),
                                blurRadius: 16,
                                spreadRadius: -4,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!useScroll)
                    const Spacer(flex: 2)
                  else
                    const SizedBox(height: 18),

                  // Prominent Song Title & Artist Row
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              activeTrack?.title ?? uiFallbackTitle(ref),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyle.title1.of(
                                context,
                                emphasized: true,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              activeTrack == null
                                  ? uiState.activeTrack.artist
                                  : '${activeTrack.artist} · ${activeTrack.album}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyle.callout.of(
                                context,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (activeTrack != null) ...[
                        const SizedBox(width: 12),
                        PrismIconButton(
                          glyph: AppGlyphs.heart,
                          tooltip: isFavorite ? '取消收藏' : '加入收藏',
                          ghost: true,
                          active: isFavorite,
                          activeForegroundColor: cs.destructive,
                          size: 40,
                          onPressed: () {
                            unawaited(HapticFeedback.selectionClick());
                            libraryNotifier.toggleFavorite(activeTrack.id);
                            playbackNotifier.syncQueueFromLibrary(
                              ref.read(libraryProvider).tracks,
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                  SizedBox(height: compactHeight ? 8 : 12),

                  // Interactive bilingual live lyric preview strip -> Full-Screen Lyrics
                  PressSurface(
                    fill: cs.segmentTrackSurface,
                    look: PressLook.tactile,
                    shape: AppShape.all(
                      AppCorner.control,
                      side: BorderSide(
                        color: cs.segmentTrackBorder,
                        width: 1.0,
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    onPressed: openLyrics,
                    child: Row(
                      children: [
                        GlyphIcon(
                          AppGlyphs.lyrics,
                          size: 16,
                          color: cs.onSurfaceVariant,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                previewLine,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyle.subheadline.of(
                                  context,
                                  emphasized: true,
                                  color: cs.onSurface,
                                ),
                              ),
                              if (previewTranslation != null) ...[
                                const SizedBox(height: 2),
                                Text(
                                  previewTranslation,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyle.caption1.of(
                                    context,
                                    color: (isDark ? Colors.white : cs.onSurface)
                                        .withValues(alpha: 0.80),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        GlyphIcon(
                          AppGlyphs.chevronRight,
                          size: 14,
                          color: cs.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: compactHeight ? 8 : 12),

                  // Seek bar + Tabular timestamps
                  FluidTrackSlider(
                    value: effectivePosMs,
                    min: 0.0,
                    max: safeTotalMs.toDouble(),
                    activeColor: cs.primary,
                    inactiveColor: cs.onSurface.opacity12,
                    thumbColor: isDark ? Colors.white : cs.primary,
                    restingTrackHeight: 3.5,
                    activeTrackHeight: 6.0,
                    thumbRadius: 7.0,
                    hitHeight: compactHeight ? 30.0 : 36.0,
                    enableHaptics: true,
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
                            .of(context, color: cs.onSurfaceVariant)
                            .copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                      Text(
                        durLabel,
                        style: AppTextStyle.caption2
                            .of(context, color: cs.onSurfaceVariant)
                            .copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Main transport controls
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      PrismIconButton(
                        glyph: AppGlyphs.shuffle,
                        tooltip: playbackState.isShuffle
                            ? '随机播放已开启'
                            : '开启随机播放',
                        ghost: true,
                        active: playbackState.isShuffle,
                        showActiveDot: true,
                        size: 38,
                        onPressed: () {
                          unawaited(HapticFeedback.selectionClick());
                          playbackNotifier.toggleShuffle();
                        },
                      ),
                      PrismIconButton(
                        glyph: AppGlyphs.skipPrevious,
                        tooltip: '上一首',
                        ghost: true,
                        circular: true,
                        foregroundColor: cs.onSurface,
                        size: 46,
                        onPressed: () {
                          unawaited(HapticFeedback.selectionClick());
                          playbackNotifier.playPrevious();
                        },
                      ),
                      PrismIconButton(
                        glyph: playbackState.isPlaying
                            ? AppGlyphs.pause
                            : AppGlyphs.play,
                        tooltip: playbackState.isPlaying ? '暂停' : '播放',
                        filled: true,
                        size: 62,
                        shadows: [
                          BoxShadow(
                            color: cs.primary.withValues(alpha: 0.30),
                            blurRadius: 18,
                            offset: const Offset(0, 6),
                          ),
                        ],
                        onPressed: () {
                          unawaited(HapticFeedback.lightImpact());
                          playbackNotifier.togglePlayPause();
                        },
                      ),
                      PrismIconButton(
                        glyph: AppGlyphs.skipNext,
                        tooltip: '下一首',
                        ghost: true,
                        circular: true,
                        foregroundColor: cs.onSurface,
                        size: 46,
                        onPressed: () {
                          unawaited(HapticFeedback.selectionClick());
                          playbackNotifier.playNext();
                        },
                      ),
                      PrismIconButton(
                        glyph: playbackState.repeatMode == RepeatMode.one
                            ? AppGlyphs.repeatOne
                            : AppGlyphs.repeat,
                        tooltip: '循环模式: ${playbackState.repeatMode.label}',
                        ghost: true,
                        active: playbackState.repeatMode != RepeatMode.off,
                        showActiveDot: true,
                        size: 38,
                        onPressed: () {
                          unawaited(HapticFeedback.selectionClick());
                          playbackNotifier.cycleRepeatMode();
                        },
                      ),
                    ],
                  ),
                  if (!useScroll) const Spacer() else const SizedBox(height: 14),

                  // Bottom menu bar with Lyrics entry & lightweight speed capsule
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      PrismButton(
                        key: const ValueKey('open_fullscreen_lyrics_btn'),
                        label: '歌词',
                        glyph: AppGlyphs.lyrics,
                        onPressed: openLyrics,
                      ),
                      PressSurface(
                        fill: const Color(0x00000000),
                        look: PressLook.tactile,
                        shape: AppShape.all(
                          AppCorner.full,
                          side: BorderSide(
                            color: (playbackState.speed - 1.0).abs() >= 0.05
                                ? cs.primary.withValues(alpha: 0.35)
                                : cs.onSurface.opacity12,
                            width: 1.0,
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 5,
                        ),
                        semanticLabel: '切换倍速',
                        onPressed: () {
                          unawaited(HapticFeedback.selectionClick());
                          _cycleSpeed(playbackNotifier, playbackState.speed);
                        },
                        child: Text(
                          '${playbackState.speed.toStringAsFixed(playbackState.speed == 1.0 ? 1 : 2)}x',
                          style: AppTextStyle.caption1
                              .of(
                                context,
                                emphasized:
                                    (playbackState.speed - 1.0).abs() >= 0.05,
                                color:
                                    (playbackState.speed - 1.0).abs() >= 0.05
                                    ? cs.primary
                                    : cs.onSurfaceVariant,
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
                ];

                if (useScroll) {
                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: contentChildren,
                    ),
                  );
                }
                return Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: contentChildren,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  String uiFallbackTitle(WidgetRef ref) => ref.read(appUiProvider).activeTrack.title;
}
