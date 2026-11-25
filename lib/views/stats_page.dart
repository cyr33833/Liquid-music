import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' show ColorScheme, Theme;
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

    final mediaPad = MediaQuery.paddingOf(context);
    final isMobileWidth =
        MediaQuery.sizeOf(context).width < LiquidNavigationShell.desktopBreakpoint;
    final topPad = mediaPad.top + 16.0;
    final bottomPad = isMobileWidth ? mediaPad.bottom + 188.0 : 132.0;

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(24, topPad, 24, bottomPad),
          sliver: SliverList.list(
            children: [
              // Clean page header
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '听歌统计与音质分析',
                          style: AppTextStyle.headline.of(
                            context,
                            emphasized: true,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '汇总本地曲库格式分布、无损纯度及高频播放偏好',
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
                ],
              ),
              const SizedBox(height: 18),

              // 4 Bento Stat Cards
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 780 ? 4 : 2;
                  const gap = 14.0;
                  final itemW =
                      (constraints.maxWidth - gap * (cols - 1)) / cols;
                  final ratioPct = (stats.losslessRatio * 100)
                      .toStringAsFixed(0);
                  final metrics = [
                    (
                      title: '曲库规模',
                      value: '${stats.totalTracks} 首',
                      sub: '含 ${stats.losslessTracks} 首无损音频',
                      glyph: AppGlyphs.musicNote,
                      accent: cs.primary,
                    ),
                    (
                      title: '无损纯度',
                      value: '$ratioPct%',
                      sub: 'FLAC / WAV / ALAC 占比',
                      glyph: AppGlyphs.sparkles,
                      accent: cs.success,
                    ),
                    (
                      title: '累计播放',
                      value: '${stats.totalPlays} 次',
                      sub: '本地曲目播放计数',
                      glyph: AppGlyphs.play,
                      accent: cs.tertiary,
                    ),
                    (
                      title: '聆听总时长',
                      value: stats.formattedListeningDuration,
                      sub: '已记录播放累计时长',
                      glyph: AppGlyphs.timer,
                      accent: cs.secondary,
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
                            corner: AppCorner.lg,
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    SuperellipseBox(
                                      color: m.accent.opacity12,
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
                                const SizedBox(height: 2),
                                Text(
                                  m.sub,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyle.caption2.of(
                                    context,
                                    color: cs.onSurfaceVariant,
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

              // FlClash-inspired Listening Curve + Format Purity Bento Card
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 760;
                  final chartCard = PrismCard(
                    corner: AppCorner.xl,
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
                              'Top ${math.min(10, stats.topTracks.length)}',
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
                        SizedBox(
                          height: 112,
                          width: double.infinity,
                          child: stats.totalPlays <= 0
                              ? Center(
                                  child: Text(
                                    '开始播放曲目后将生成实时热度曲线',
                                    style: AppTextStyle.caption1.of(
                                      context,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                )
                              : CustomPaint(
                                  painter: _PlayActivitySparklinePainter(
                                    values: [
                                      for (final t in stats.topTracks.take(10))
                                        t.playCount.toDouble(),
                                    ],
                                    color: cs.primary,
                                    gridColor: cs.onSurface.opacity08,
                                  ),
                                ),
                        ),
                      ],
                    ),
                  );

                  final formatsCard = PrismCard(
                    corner: AppCorner.xl,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '音频编码格式分布',
                          style: AppTextStyle.subheadline.of(
                            context,
                            emphasized: true,
                          ),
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
                              total: math.max(1, libState.tracks.length),
                            ),
                          ],
                      ],
                    ),
                  );

                  if (wide) {
                    return IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(flex: 7, child: chartCard),
                          const SizedBox(width: 14),
                          Expanded(flex: 5, child: formatsCard),
                        ],
                      ),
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
                    color: rank <= 3 ? cs.primary : cs.onSurfaceVariant,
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
                  color: cs.primary,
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
                            color: i < 3 ? cs.primary : cs.onSurfaceVariant,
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
    final barColor = isLossless ? cs.primary : cs.secondary;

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

class _PlayActivitySparklinePainter extends CustomPainter {
  const _PlayActivitySparklinePainter({
    required this.values,
    required this.color,
    required this.gridColor,
  });

  final List<double> values;
  final Color color;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;
    for (var i = 1; i <= 3; i++) {
      final y = size.height * (i / 4.0);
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

    if (pts.length == 1) {
      canvas.drawCircle(pts.first, 4, Paint()..color = color);
      return;
    }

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
      ..lineTo(pts.last.dx, size.height)
      ..lineTo(pts.first.dx, size.height)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          color.withValues(alpha: 0.24),
          color.withValues(alpha: 0.0),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawPath(fillPath, fillPaint);

    final strokePaint = Paint()
      ..color = color
      ..strokeWidth = 2.4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(strokePath, strokePaint);
  }

  @override
  bool shouldRepaint(_PlayActivitySparklinePainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.values.length != values.length;
}
