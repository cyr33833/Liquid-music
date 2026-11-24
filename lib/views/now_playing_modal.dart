import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart'
    show
        ColorScheme,
        DialogRoute,
        Material,
        MaterialType,
        Slider,
        SliderTheme,
        SliderThemeData,
        RoundSliderThumbShape,
        Theme;
import 'package:flutter/widgets.dart' hide RepeatMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rust_core/rust_core.dart' show ParsedLyricsDocument;

import '../models/track.dart';
import '../providers/feedback_provider.dart';
import '../providers/library_provider.dart';
import '../providers/playback_provider.dart';
import '../providers/theme_provider.dart';
import '../ui/ui.dart';
import '../widgets/bilingual_lyrics_view.dart';
import 'candidate_lookup_sheet.dart';

/// Opens the flagship adaptive Liquid Glass Now Playing & Bilingual Lyrics modal.
Future<void> showNowPlayingModal(
  BuildContext context, {
  String? fallbackOriginalLyric,
  String? fallbackTranslatedLyric,
}) async {
  await Navigator.of(context).push(
    DialogRoute<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: Theme.of(context).colorScheme.modalScrim,
      builder: (dialogContext) => NowPlayingModal(
        fallbackOriginalLyric: fallbackOriginalLyric,
        fallbackTranslatedLyric: fallbackTranslatedLyric,
      ),
    ),
  );
}

class NowPlayingModal extends ConsumerStatefulWidget {
  const NowPlayingModal({
    super.key,
    this.fallbackOriginalLyric,
    this.fallbackTranslatedLyric,
  });

  final String? fallbackOriginalLyric;
  final String? fallbackTranslatedLyric;

  @override
  ConsumerState<NowPlayingModal> createState() => _NowPlayingModalState();
}

class _NowPlayingModalState extends ConsumerState<NowPlayingModal> {
  double? _draggingSeekMs;

  static const List<double> _speedPresets = [0.8, 1.0, 1.25, 1.5];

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

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: 960,
          maxHeight: 700,
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ElevatedSurfaceTheme(
            child: Builder(
              builder: (elevatedContext) {
                final cs = Theme.of(elevatedContext).colorScheme;
                return Material(
                  type: MaterialType.transparency,
                  child: LiquidGlassPane(
                    style: LiquidGlassStyle.alert(cs),
                    corner: AppCorner.alert,
                    padding: const EdgeInsets.all(22),
                    interactiveGlow: true,
                    child: LayoutBuilder(
                    builder: (context, constraints) {
                      final isWide = constraints.maxWidth >= 700;
                      if (isWide) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              flex: 5,
                              child: SingleChildScrollView(
                                child: _buildLeftPlayerColumn(
                                  elevatedContext,
                                  cs: cs,
                                  activeTrack: activeTrack,
                                  isFavorite: isFavorite,
                                  playbackState: playbackState,
                                  playbackNotifier: playbackNotifier,
                                  libraryNotifier: libraryNotifier,
                                  safeTotalMs: safeTotalMs,
                                  effectivePosMs: effectivePosMs,
                                ),
                              ),
                            ),
                            const SizedBox(width: 20),
                            const HairlineDivider(vertical: true),
                            const SizedBox(width: 20),
                            Expanded(
                              flex: 7,
                              child: _buildRightLyricsColumn(
                                elevatedContext,
                                cs: cs,
                                uiState: uiState,
                                uiNotifier: uiNotifier,
                                playbackState: playbackState,
                                playbackNotifier: playbackNotifier,
                                parsedDoc: parsedDoc,
                                maxHeight: 580,
                              ),
                            ),
                          ],
                        );
                      }
                      return SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildLeftPlayerColumn(
                              elevatedContext,
                              cs: cs,
                              activeTrack: activeTrack,
                              isFavorite: isFavorite,
                              playbackState: playbackState,
                              playbackNotifier: playbackNotifier,
                              libraryNotifier: libraryNotifier,
                              safeTotalMs: safeTotalMs,
                              effectivePosMs: effectivePosMs,
                              showCloseButton: true,
                            ),
                            const SizedBox(height: 18),
                            const HairlineDivider(),
                            const SizedBox(height: 16),
                            _buildRightLyricsColumn(
                              elevatedContext,
                              cs: cs,
                              uiState: uiState,
                              uiNotifier: uiNotifier,
                              playbackState: playbackState,
                              playbackNotifier: playbackNotifier,
                              parsedDoc: parsedDoc,
                              maxHeight: 320,
                              showCloseButton: false,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  ),
                );
              },
            ),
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
    bool showCloseButton = false,
  }) {
    final seedColor = activeTrack?.seedColor ?? cs.primary;
    final posLabel = TrackModel.formatMilliseconds(effectivePosMs.round());
    final durLabel = TrackModel.formatMilliseconds(safeTotalMs);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showCloseButton)
          Align(
            alignment: Alignment.centerRight,
            child: PrismIconButton(
              key: const ValueKey('now_playing_close_btn'),
              glyph: AppGlyphs.close,
              tooltip: '关闭',
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
        const SizedBox(height: 6),
        Stack(
          alignment: Alignment.center,
          children: [
            ScallopedShapeBadge(
              lobes: 12,
              amplitude: 0.055,
              color: seedColor.withValues(alpha: 0.14),
              size: 226,
            ),
            TrackArtworkBox(
              seedColor: seedColor,
              artworkPath: activeTrack?.artworkCachePath,
              size: 196,
              corner: AppCorner.xl,
              isActive: playbackState.isPlaying,
            ),
          ],
        ),
        const SizedBox(height: 18),
        Text(
          activeTrack?.title ?? uiFallbackTitle(ref),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: AppTextStyle.headline.of(context, emphasized: true),
        ),
        const SizedBox(height: 4),
        Text(
          activeTrack == null
              ? 'Liquid Audio Engine'
              : '${activeTrack.artist} · ${activeTrack.album}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: AppTextStyle.subheadline.of(
            context,
            color: cs.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          activeTrack?.formatBadge ?? 'Lossless Ready',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.caption1
              .of(context, color: cs.onSurfaceVariant)
              .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
        ),
        const SizedBox(height: 16),

        // Interactive seek bar
        SliderTheme(
          data: SliderThemeData(
            trackHeight: 4,
            activeTrackColor: cs.primary,
            inactiveTrackColor: cs.onSurface.opacity12,
            thumbColor: cs.primary,
            overlayColor: cs.primary.opacity12,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
          ),
          child: Slider(
            value: effectivePosMs,
            min: 0.0,
            max: safeTotalMs.toDouble(),
            onChanged: (v) {
              setState(() => _draggingSeekMs = v);
            },
            onChangeEnd: (v) {
              setState(() => _draggingSeekMs = null);
              unawaited(playbackNotifier.seekTo(v.round()));
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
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
        ),
        const SizedBox(height: 14),

        // Main transport controls
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            PrismIconButton(
              glyph: AppGlyphs.shuffle,
              tooltip: playbackState.isShuffle ? '随机播放已开启' : '开启随机播放',
              filled: playbackState.isShuffle,
              size: 36,
              onPressed: playbackNotifier.toggleShuffle,
            ),
            PrismIconButton(
              glyph: AppGlyphs.skipPrevious,
              tooltip: '上一首',
              glass: true,
              size: 40,
              onPressed: playbackNotifier.playPrevious,
            ),
            PrismIconButton(
              glyph: playbackState.isPlaying
                  ? AppGlyphs.pause
                  : AppGlyphs.play,
              tooltip: playbackState.isPlaying ? '暂停' : '播放',
              filled: true,
              size: 50,
              onPressed: playbackNotifier.togglePlayPause,
            ),
            PrismIconButton(
              glyph: AppGlyphs.skipNext,
              tooltip: '下一首',
              glass: true,
              size: 40,
              onPressed: playbackNotifier.playNext,
            ),
            PrismIconButton(
              glyph: AppGlyphs.repeat,
              tooltip: '循环模式: ${playbackState.repeatMode.label}',
              filled: playbackState.repeatMode != RepeatMode.off,
              size: 36,
              onPressed: playbackNotifier.cycleRepeatMode,
            ),
            if (activeTrack != null)
              PrismIconButton(
                glyph: AppGlyphs.heart,
                tooltip: isFavorite ? '取消收藏' : '加入收藏',
                filled: isFavorite,
                size: 36,
                onPressed: () {
                  libraryNotifier.toggleFavorite(activeTrack.id);
                  playbackNotifier.syncQueueFromLibrary(
                    ref.read(libraryProvider).tracks,
                  );
                },
              ),
          ],
        ),
        const SizedBox(height: 14),

        // Volume + Speed + Candidate Lookup
        SuperellipseBox(
          color: SurfaceLevel.block.colorOf(cs),
          corner: AppCorner.md,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              GlyphIcon(
                AppGlyphs.volume,
                size: 16,
                color: cs.onSurfaceVariant,
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderThemeData(
                    trackHeight: 3,
                    activeTrackColor: cs.primary,
                    inactiveTrackColor: cs.onSurface.opacity12,
                    thumbColor: cs.primary,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 5,
                    ),
                  ),
                  child: Slider(
                    value: playbackState.volume.clamp(0.0, 1.0),
                    onChanged: (v) {
                      unawaited(playbackNotifier.setVolume(v));
                    },
                  ),
                ),
              ),
              PressSurface(
                fill: SurfaceLevel.inset.colorOf(cs),
                shape: AppShape.full,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                onPressed: () =>
                    _cycleSpeed(playbackNotifier, playbackState.speed),
                child: Text(
                  '${playbackState.speed.toStringAsFixed(playbackState.speed == 1.0 ? 1 : 2)}x',
                  style: AppTextStyle.caption1
                      .of(context, emphasized: true, color: cs.onSurface)
                      .copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
              ),
            ],
          ),
        ),
        if (activeTrack != null) ...[
          const SizedBox(height: 10),
          PrismButton(
            label: '候选歌词/封面匹配与双语注入',
            glyph: AppGlyphs.sparkles,
            onPressed: () {
              unawaited(showCandidateLookupDialog(context, ref, activeTrack));
            },
          ),
        ],
      ],
    );
  }

  Widget _buildRightLyricsColumn(
    BuildContext context, {
    required ColorScheme cs,
    required AppUiState uiState,
    required AppUiNotifier uiNotifier,
    required PlaybackState playbackState,
    required PlaybackNotifier playbackNotifier,
    required ParsedLyricsDocument parsedDoc,
    required double maxHeight,
    bool showCloseButton = true,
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
              color: cs.primary,
            ),
            const SizedBox(width: 8),
            Text(
              '同步双语歌词',
              style: AppTextStyle.headline.of(context, emphasized: true),
            ),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConnectedSegmentBar<LyricsDisplayMode>(
              values: LyricsDisplayMode.values,
              selected: uiState.lyricsDisplayMode,
              scrollable: true,
              labelBuilder: (m) => m.label,
              onChanged: uiNotifier.setLyricsDisplayMode,
            ),
            if (showCloseButton) ...[
              const SizedBox(width: 8),
              PrismIconButton(
                key: const ValueKey('now_playing_close_btn'),
                glyph: AppGlyphs.close,
                tooltip: '关闭',
                size: 34,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ],
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        const SizedBox(height: 12),
        if (showCloseButton)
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

  String uiFallbackTitle(WidgetRef ref) => ref.read(appUiProvider).activeTrack.title;
}
