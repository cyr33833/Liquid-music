import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' show ColorScheme, Colors, Theme;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/library_views.dart';
import '../models/track.dart';
import '../providers/feedback_provider.dart';
import '../providers/library_provider.dart';
import '../providers/playback_provider.dart';
import '../providers/theme_provider.dart';
import '../ui/ui.dart';

/// Clean FlClash-style Bento analytics & listening statistics page.
class ListeningStatsPage extends ConsumerWidget {
  const ListeningStatsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final libState = ref.watch(libraryProvider);
    final libNotifier = ref.read(libraryProvider.notifier);
    final playbackNotifier = ref.read(playbackProvider.notifier);
    final uiNotifier = ref.read(appUiProvider.notifier);
    final stats = libNotifier.statsSummary;

    final formatCounts = <String, int>{};
    for (final t in libState.tracks) {
      final fmt = t.format.toUpperCase();
      formatCounts[fmt] = (formatCounts[fmt] ?? 0) + 1;
    }
    final sortedFormats = formatCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final losslessCount = libState.losslessCount;
    final totalTracks = libState.tracks.length;
    final ratioPct = totalTracks == 0
        ? 0
        : ((losslessCount / totalTracks) * 100).round();

    var maxSampleRate = 0;
    var maxBitDepth = 0;
    var bitrateSum = 0;
    var bitrateCount = 0;
    for (final t in libState.tracks) {
      final sr = t.sampleRate ?? 0;
      final bd = t.bitDepth ?? 0;
      final br = t.bitrateKbps ?? 0;
      if (sr > maxSampleRate) maxSampleRate = sr;
      if (bd > maxBitDepth) maxBitDepth = bd;
      if (br > 0) {
        bitrateSum += br;
        bitrateCount++;
      }
    }
    final peakSpecLabel = maxSampleRate > 0
        ? '${maxBitDepth > 0 ? "$maxBitDepth-bit / " : ""}${(maxSampleRate / 1000).toStringAsFixed(maxSampleRate % 1000 == 0 ? 0 : 1)} kHz'
        : '标准音质';
    final avgBitrateLabel = bitrateCount > 0
        ? '${(bitrateSum / bitrateCount).round()} kbps'
        : '—';

    final mediaPad = MediaQuery.paddingOf(context);
    final topPad = mediaPad.top + 16.0;
    final bottomPad = AppLayout.scrollBottomPadding(context);
    final hPad = AppLayout.pageHorizontalPadding(context);

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(hPad, topPad, hPad, bottomPad),
          sliver: SliverList.list(
            children: [
              // Clean page header
              Text(
                '听歌统计与音质分析',
                style: AppTextStyle.headline.of(
                  context,
                  emphasized: true,
                ),
              ),
              const SizedBox(height: 16),

              // 4 Bento Stat Cards
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 780 ? 4 : 2;
                  final gap = constraints.maxWidth < 480 ? 10.0 : 14.0;
                  final cardPad = constraints.maxWidth < 480 ? 13.0 : 16.0;
                  final itemW =
                      (constraints.maxWidth - gap * (cols - 1)) / cols;
                  final ratioPct = (stats.losslessRatio * 100)
                      .toStringAsFixed(0);
                  final metrics = [
                    (
                      title: '曲库规模',
                      value: '${stats.totalTracks} 首',
                      glyph: AppGlyphs.musicNote,
                      accent: cs.onSurfaceVariant,
                      bg: SurfaceLevel.inset.colorOf(cs),
                    ),
                    (
                      title: '无损纯度',
                      value: '$ratioPct%',
                      glyph: AppGlyphs.sparkles,
                      accent: cs.success,
                      bg: cs.successContainer,
                    ),
                    (
                      title: '累计播放',
                      value: '${stats.totalPlays} 次',
                      glyph: AppGlyphs.play,
                      accent: cs.onSurfaceVariant,
                      bg: SurfaceLevel.inset.colorOf(cs),
                    ),
                    (
                      title: '聆听总时长',
                      value: stats.formattedListeningDuration,
                      glyph: AppGlyphs.timer,
                      accent: cs.onSurfaceVariant,
                      bg: SurfaceLevel.inset.colorOf(cs),
                    ),
                  ];
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (final m in metrics)
                        SizedBox(
                          width: itemW,
                          child: PrismCard(
                            corner: AppCorner.card,
                            padding: EdgeInsets.all(cardPad),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    SuperellipseBox(
                                      color: m.bg,
                                      corner: AppCorner.sm,
                                      padding: const EdgeInsets.all(7),
                                      child: GlyphIcon(
                                        m.glyph,
                                        size: 16,
                                        color: m.accent,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        m.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTextStyle.caption1.of(
                                          context,
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  m.value,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyle.headline
                                      .of(context, emphasized: true)
                                      .copyWith(
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),

              // Interactive Listening Curve + Format Purity Bento Card
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 760;
                  final topCurveTracks = stats.topTracks.take(10).toList();
                  final chartCard = PrismCard(
                    corner: AppCorner.card,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '高频曲目播放热度曲线',
                              style: AppTextStyle.subheadline.of(
                                context,
                                emphasized: true,
                              ),
                            ),
                            Text(
                              'Top ${topCurveTracks.length}',
                              style: AppTextStyle.caption1
                                  .of(context, color: cs.onSurfaceVariant)
                                  .copyWith(
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        if (stats.totalPlays <= 0 || topCurveTracks.isEmpty)
                          SizedBox(
                            height: 140,
                            width: double.infinity,
                            child: Center(
                              child: Text(
                                '开始播放曲目后将生成实时热度曲线',
                                style: AppTextStyle.caption1.of(
                                  context,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ),
                          )
                        else
                          _InteractivePlayCurveChart(
                            tracks: topCurveTracks,
                            cs: cs,
                          ),
                      ],
                    ),
                  );

                  final formatsCard = PrismCard(
                    corner: AppCorner.card,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '音频编码格式分布',
                              style: AppTextStyle.subheadline.of(
                                context,
                                emphasized: true,
                              ),
                            ),
                            Text(
                              '无损 $ratioPct%',
                              style: AppTextStyle.caption1
                                  .of(context, color: cs.onSurfaceVariant)
                                  .copyWith(
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        if (sortedFormats.isEmpty)
                          Text(
                            '暂无曲库数据',
                            style: AppTextStyle.caption1.of(
                              context,
                              color: cs.onSurfaceVariant,
                            ),
                          )
                        else
                          for (var i = 0; i < sortedFormats.length; i++) ...[
                            if (i > 0) const SizedBox(height: 10),
                            _FormatBarRow(
                              format: sortedFormats[i].key,
                              count: sortedFormats[i].value,
                              total: math.max(1, totalTracks),
                            ),
                          ],
                        const SizedBox(height: 16),
                        const HairlineDivider(),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: _CompactSpecCell(
                                label: '最高采样规格',
                                value: peakSpecLabel,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _CompactSpecCell(
                                label: '曲库平均码率',
                                value: avgBitrateLabel,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );

                  if (wide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 7, child: chartCard),
                        const SizedBox(width: 14),
                        Expanded(flex: 5, child: formatsCard),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      chartCard,
                      const SizedBox(height: 14),
                      formatsCard,
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),

              // Top Tracks & Top Artists Leaderboards
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 760;
                  final tracksSection = _buildTopTracksCard(
                    context,
                    ref,
                    cs: cs,
                    stats: stats,
                    onPlayTrack: (track) {
                      unawaited(
                        playbackNotifier.playTrack(
                          track,
                          newQueue: libState.tracks,
                        ),
                      );
                      uiNotifier.setCustomSeedColor(track.seedColor);
                      ref
                          .read(appFeedbackProvider.notifier)
                          .show('正在播放 ${track.title}');
                    },
                  );
                  final artistsSection = _buildTopArtistsCard(
                    context,
                    cs: cs,
                    stats: stats,
                  );

                  if (wide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 6, child: tracksSection),
                        const SizedBox(width: 14),
                        Expanded(flex: 5, child: artistsSection),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      tracksSection,
                      const SizedBox(height: 14),
                      artistsSection,
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTopTracksCard(
    BuildContext context,
    WidgetRef ref, {
    required ColorScheme cs,
    required ListeningStatsSummary stats,
    required ValueChanged<TrackModel> onPlayTrack,
  }) {
    return PrismSection(
      title: '最多播放单曲排行',
      children: [
        if (stats.topTracks.isEmpty)
          Padding(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: Text(
                '播放几首歌曲后，将展示播放排行榜',
                style: AppTextStyle.subheadline.of(
                  context,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
          )
        else
          for (var i = 0; i < stats.topTracks.take(10).length; i++)
            _buildTopTrackRow(
              context,
              rank: i + 1,
              track: stats.topTracks[i],
              cs: cs,
              onTap: () => onPlayTrack(stats.topTracks[i]),
            ),
      ],
    );
  }

  Widget _buildTopTrackRow(
    BuildContext context, {
    required int rank,
    required TrackModel track,
    required ColorScheme cs,
    required VoidCallback onTap,
  }) {
    return PressSurface(
      shape: AppShape.none,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      onPressed: onTap,
      child: Row(
        children: [
          SizedBox(
            width: 24,
            child: Text(
              '#$rank',
              style: AppTextStyle.caption1
                  .of(
                    context,
                    emphasized: rank <= 3,
                    color: rank <= 3 ? cs.onSurface : cs.onSurfaceVariant,
                  )
                  .copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
            ),
          ),
          const SizedBox(width: 8),
          TrackArtworkBox(
            seedColor: track.seedColor,
            artworkPath: track.artworkCachePath,
            size: 38,
            corner: AppCorner.sm,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.subheadline.of(
                    context,
                    emphasized: true,
                  ),
                ),
                Text(
                  '${track.artist} · ${track.album}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.caption1.of(
                    context,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            '${track.playCount} 次',
            style: AppTextStyle.caption1
                .of(
                  context,
                  emphasized: true,
                  color: cs.onSurfaceVariant,
                )
                .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ],
      ),
    );
  }

  Widget _buildTopArtistsCard(
    BuildContext context, {
    required ColorScheme cs,
    required ListeningStatsSummary stats,
  }) {
    return PrismSection(
      title: '热门歌手排行',
      children: [
        if (stats.topArtists.isEmpty)
          Padding(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: Text(
                '暂无歌手统计数据',
                style: AppTextStyle.subheadline.of(
                  context,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
          )
        else
          for (var i = 0; i < stats.topArtists.take(10).length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 24,
                    child: Text(
                      '#${i + 1}',
                      style: AppTextStyle.caption1
                          .of(
                            context,
                            emphasized: i < 3,
                            color: i < 3 ? cs.onSurface : cs.onSurfaceVariant,
                          )
                          .copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          stats.topArtists[i].artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyle.subheadline.of(
                            context,
                            emphasized: true,
                          ),
                        ),
                        Text(
                          '曲库收录 ${stats.topArtists[i].trackCount} 首',
                          style: AppTextStyle.caption2.of(
                            context,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${stats.topArtists[i].playCount} 次播放',
                    style: AppTextStyle.caption1
                        .of(context, color: cs.onSurfaceVariant)
                        .copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

class _FormatBarRow extends StatelessWidget {
  const _FormatBarRow({
    required this.format,
    required this.count,
    required this.total,
  });

  final String format;
  final int count;
  final int total;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fraction = (count / total).clamp(0.0, 1.0);
    final isLossless =
        format == 'FLAC' || format == 'WAV' || format == 'ALAC';
    final barColor = isLossless ? cs.onSurface.opacity80 : cs.onSurface.opacity38;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              format,
              style: AppTextStyle.caption1.of(context, emphasized: true),
            ),
            Text(
              '$count 首 (${(fraction * 100).toStringAsFixed(0)}%)',
              style: AppTextStyle.caption2
                  .of(context, color: cs.onSurfaceVariant)
                  .copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        SizedBox(
          height: 6,
          width: double.infinity,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: cs.onSurface.opacity08,
              shape: AppShape.full,
            ),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: math.max(0.04, fraction),
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: barColor,
                  shape: AppShape.full,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CompactSpecCell extends StatelessWidget {
  const _CompactSpecCell({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.caption2.of(context, color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.caption1
              .of(context, emphasized: true, color: cs.onSurface)
              .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
        ),
      ],
    );
  }
}

class _InteractivePlayCurveChart extends StatefulWidget {
  const _InteractivePlayCurveChart({
    required this.tracks,
    required this.cs,
  });

  final List<TrackModel> tracks;
  final ColorScheme cs;

  @override
  State<_InteractivePlayCurveChart> createState() =>
      _InteractivePlayCurveChartState();
}

class _InteractivePlayCurveChartState
    extends State<_InteractivePlayCurveChart> {
  int? _hoveredIndex;

  int _indexFromDx(double dx, double width) {
    final count = widget.tracks.length;
    if (count <= 1 || width <= 8) return 0;
    final t = ((dx - 4) / (width - 8)).clamp(0.0, 1.0);
    return (t * (count - 1)).round().clamp(0, count - 1);
  }

  @override
  Widget build(BuildContext context) {
    final cs = widget.cs;
    final isDark = cs.brightness == Brightness.dark;
    final tracks = widget.tracks;
    final values = [for (final t in tracks) t.playCount.toDouble()];
    final maxVal = math.max(1, values.reduce(math.max).round());
    final midVal = (maxVal / 2).round();
    final activeIdx = _hoveredIndex?.clamp(0, tracks.length - 1);
    final activeTrack = activeIdx != null ? tracks[activeIdx] : null;

    final axisLabelStyle = AppTextStyle.caption2
        .of(context, color: cs.onSurfaceVariant)
        .copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 126,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 28,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('$maxVal', style: axisLabelStyle),
                    Text('$midVal', style: axisLabelStyle),
                    Text('0', style: axisLabelStyle),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final plotW = constraints.maxWidth;
                    const plotH = 126.0;
                    const tooltipW = 192.0;

                    double? hoveredX;
                    if (activeIdx != null) {
                      hoveredX = tracks.length == 1
                          ? plotW / 2
                          : (activeIdx / (tracks.length - 1)) * (plotW - 8) + 4;
                    }

                    return MouseRegion(
                      cursor: SystemMouseCursors.precise,
                      onHover: (event) {
                        final idx = _indexFromDx(event.localPosition.dx, plotW);
                        if (_hoveredIndex != idx) {
                          setState(() => _hoveredIndex = idx);
                        }
                      },
                      onExit: (_) {
                        if (_hoveredIndex != null) {
                          setState(() => _hoveredIndex = null);
                        }
                      },
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (details) {
                          setState(
                            () => _hoveredIndex = _indexFromDx(
                              details.localPosition.dx,
                              plotW,
                            ),
                          );
                        },
                        onHorizontalDragUpdate: (details) {
                          final idx = _indexFromDx(
                            details.localPosition.dx,
                            plotW,
                          );
                          if (_hoveredIndex != idx) {
                            setState(() => _hoveredIndex = idx);
                          }
                        },
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Positioned.fill(
                              child: CustomPaint(
                                size: Size(plotW, plotH),
                                painter: _PlayActivitySparklinePainter(
                                  values: values,
                                  color: cs.onSurface.opacity80,
                                  gridColor: cs.onSurface.opacity08,
                                  guideColor: cs.onSurface.opacity20,
                                  highlightColor: cs.primary,
                                  hoveredIndex: activeIdx,
                                  surfaceBg: SurfaceLevel.card.colorOf(cs),
                                ),
                              ),
                            ),
                            if (activeTrack != null && hoveredX != null)
                              Positioned(
                                top: 2,
                                left: (hoveredX - tooltipW / 2).clamp(
                                  0.0,
                                  math.max(0.0, plotW - tooltipW),
                                ),
                                width: math.min(tooltipW, plotW),
                                child: IgnorePointer(
                                  child: SuperellipseBox(
                                    color: SurfaceLevel.block.colorOf(cs),
                                    corner: AppCorner.sm,
                                    borderSide: BorderSide(
                                      color: cs.neutralSelectedBorder,
                                      width: 1.0,
                                    ),
                                    shadows: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: isDark ? 0.36 : 0.12,
                                        ),
                                        blurRadius: 12,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '#${activeIdx! + 1} · ${activeTrack.title}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTextStyle.caption2.of(
                                            context,
                                            emphasized: true,
                                            color: cs.onSurface,
                                          ),
                                        ),
                                        const SizedBox(height: 1),
                                        Text(
                                          '${activeTrack.artist} · ${activeTrack.playCount} 次播放',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTextStyle.caption2
                                              .of(
                                                context,
                                                color: cs.onSurfaceVariant,
                                              )
                                              .copyWith(
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures(),
                                                ],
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
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.only(left: 36),
          child: Row(
            mainAxisAlignment: tracks.length == 1
                ? MainAxisAlignment.center
                : MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < tracks.length; i++)
                Text(
                  '#${i + 1}',
                  style: AppTextStyle.caption2
                      .of(
                        context,
                        emphasized: i == activeIdx,
                        color: i == activeIdx
                            ? cs.onSurface
                            : cs.onSurfaceVariant,
                      )
                      .copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.only(left: 36),
          child: Text(
            activeTrack != null
                ? '#${activeIdx! + 1} ${activeTrack.title} — ${activeTrack.playCount} 次播放'
                : '悬停或点击曲线查看对应曲目播放次数',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.caption2.of(
              context,
              color: cs.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class _PlayActivitySparklinePainter extends CustomPainter {
  const _PlayActivitySparklinePainter({
    required this.values,
    required this.color,
    required this.gridColor,
    required this.guideColor,
    required this.highlightColor,
    required this.surfaceBg,
    this.hoveredIndex,
  });

  final List<double> values;
  final Color color;
  final Color gridColor;
  final Color guideColor;
  final Color highlightColor;
  final Color surfaceBg;
  final int? hoveredIndex;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;
    for (var i = 0; i <= 2; i++) {
      final y = 10 + (size.height - 20) * (i / 2.0);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    if (values.isEmpty) return;
    final maxVal = math.max(1.0, values.reduce(math.max));
    final count = values.length;
    final pts = <Offset>[];
    for (var i = 0; i < count; i++) {
      final x = count == 1
          ? size.width / 2
          : (i / (count - 1)) * (size.width - 8) + 4;
      final norm = (values[i] / maxVal).clamp(0.0, 1.0);
      final y = size.height - 10 - norm * (size.height - 20);
      pts.add(Offset(x, y));
    }

    if (pts.length > 1) {
      final strokePath = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (var i = 0; i < pts.length - 1; i++) {
        final midX = (pts[i].dx + pts[i + 1].dx) / 2;
        strokePath.cubicTo(
          midX,
          pts[i].dy,
          midX,
          pts[i + 1].dy,
          pts[i + 1].dx,
          pts[i + 1].dy,
        );
      }

      final fillPath = Path.from(strokePath)
        ..lineTo(pts.last.dx, size.height - 10)
        ..lineTo(pts.first.dx, size.height - 10)
        ..close();

      final fillPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: 0.22),
            color.withValues(alpha: 0.0),
          ],
        ).createShader(Offset.zero & size);
      canvas.drawPath(fillPath, fillPaint);

      final strokePaint = Paint()
        ..color = color
        ..strokeWidth = 2.2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(strokePath, strokePaint);
    }

    final dotPaint = Paint()..color = color.withValues(alpha: 0.85);
    for (var i = 0; i < pts.length; i++) {
      if (i == hoveredIndex) continue;
      canvas.drawCircle(pts[i], 2.5, dotPaint);
    }

    final hi = hoveredIndex;
    if (hi != null && hi >= 0 && hi < pts.length) {
      final p = pts[hi];
      canvas.drawLine(
        Offset(p.dx, 8),
        Offset(p.dx, size.height - 8),
        Paint()
          ..color = guideColor
          ..strokeWidth = 1.0,
      );
      canvas.drawCircle(p, 5.5, Paint()..color = surfaceBg);
      canvas.drawCircle(p, 4.0, Paint()..color = highlightColor);
    }
  }

  @override
  bool shouldRepaint(_PlayActivitySparklinePainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.guideColor != guideColor ||
      oldDelegate.highlightColor != highlightColor ||
      oldDelegate.hoveredIndex != hoveredIndex ||
      oldDelegate.values.length != values.length;
}
