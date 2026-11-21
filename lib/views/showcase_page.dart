import 'package:flutter/material.dart' show Colors, DialogRoute, Switch, Theme, ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/theme_provider.dart';
import '../ui/ui.dart';

const List<NavigationDestinationSpec> kAppDestinations = [
  NavigationDestinationSpec(
    id: 'library',
    label: '曲库',
    glyph: AppGlyphs.library,
  ),
  NavigationDestinationSpec(
    id: 'playlists',
    label: '歌单',
    glyph: AppGlyphs.playlists,
  ),
  NavigationDestinationSpec(
    id: 'stats',
    label: '统计',
    glyph: AppGlyphs.stats,
  ),
  NavigationDestinationSpec(
    id: 'settings',
    label: '玻璃实验室',
    glyph: AppGlyphs.settings,
  ),
];

class LiquidShowcaseScreen extends ConsumerWidget {
  const LiquidShowcaseScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uiState = ref.watch(appUiProvider);
    final notifier = ref.read(appUiProvider.notifier);
    final track = uiState.activeTrack;

    final miniPlayerData = MiniPlayerPreviewData(
      title: track.title,
      artist: track.artist,
      album: track.album,
      formatBadge: track.formatBadge,
      accentColor: track.seedColor,
      isPlaying: uiState.isPlaying,
      progress: track.progress,
      positionLabel: track.positionLabel,
      durationLabel: track.durationLabel,
      originalLyric: track.originalLyric,
      translatedLyric: track.translatedLyric,
    );

    return LiquidNavigationShell(
      destinations: kAppDestinations,
      selectedIndex: uiState.selectedNavIndex,
      onSelectDestination: notifier.selectDestination,
      miniPlayerData: miniPlayerData,
      onTogglePlay: notifier.togglePlay,
      onNextTrack: notifier.nextTrack,
      onOpenNowPlaying: () => _openNowPlayingModal(context),
      sidebarTranslucent: uiState.sidebarTranslucent,
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 160),
              sliver: SliverList.list(
                children: [
                  _TopHeaderBar(uiState: uiState),
                  const SizedBox(height: 20),
                  _LiquidGlassDegradationSection(uiState: uiState),
                  const SizedBox(height: 20),
                  _DynamicAlbumPaletteSection(uiState: uiState),
                  const SizedBox(height: 20),
                  _SurfaceHierarchyAndBilingualSection(uiState: uiState),
                  const SizedBox(height: 20),
                  _RustCoreStatusSection(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openNowPlayingModal(BuildContext context) {
    Navigator.of(context).push(
      DialogRoute<void>(
        context: context,
        barrierDismissible: true,
        barrierColor: Theme.of(context).colorScheme.modalScrim,
        builder: (modalContext) => const _NowPlayingPreviewDialog(),
      ),
    );
  }
}

class _TopHeaderBar extends ConsumerWidget {
  const _TopHeaderBar({required this.uiState});

  final AppUiState uiState;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final notifier = ref.read(appUiProvider.notifier);
    final currentDest = kAppDestinations[uiState.selectedNavIndex];

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      '${currentDest.label} · Liquid Glass UI',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.pageTitle.of(
                        context,
                        emphasized: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: StatusChip(
                      label: uiState.glassMode.label,
                      glyph: AppGlyphs.sparkles,
                      tone: uiState.glassMode.isEnabled
                          ? StatusChipTone.primary
                          : StatusChipTone.neutral,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'FlClash 连续超椭圆 (Squircle) + 四级明度表面层级 + 三档毛玻璃降级引擎',
                style: AppTextStyle.subheadline.of(
                  context,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        PrismIconButton(
          glyph: AppGlyphs.translate,
          tooltip: '切换歌词模式',
          glass: true,
          onPressed: () {
            final nextIndex =
                (uiState.lyricsDisplayMode.index + 1) %
                LyricsDisplayMode.values.length;
            notifier.setLyricsDisplayMode(LyricsDisplayMode.values[nextIndex]);
          },
        ),
        const SizedBox(width: 8),
        PrismIconButton(
          glyph: AppGlyphs.sliders,
          tooltip: '循环切换毛玻璃档位',
          glass: true,
          onPressed: () {
            final nextIndex =
                (uiState.glassMode.index + 1) % LiquidGlassMode.values.length;
            notifier.setGlassMode(LiquidGlassMode.values[nextIndex]);
          },
        ),
      ],
    );
  }
}

class _LiquidGlassDegradationSection extends ConsumerWidget {
  const _LiquidGlassDegradationSection({required this.uiState});

  final AppUiState uiState;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(appUiProvider.notifier);
    final colorScheme = Theme.of(context).colorScheme;

    return PrismSection(
      title: '液态玻璃分级与低性能降级开关 (Liquid Glass Tiers)',
      footer: uiState.glassMode.description,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ConnectedSegmentBar<LiquidGlassMode>(
                values: LiquidGlassMode.values,
                selected: uiState.glassMode,
                labelBuilder: (mode) => mode.label,
                glyphBuilder: (mode) => switch (mode) {
                  LiquidGlassMode.ultra => AppGlyphs.sparkles,
                  LiquidGlassMode.standard => AppGlyphs.sliders,
                  LiquidGlassMode.none => AppGlyphs.check,
                },
                onChanged: notifier.setGlassMode,
              ),
              const SizedBox(height: 14),
              ConnectedSegmentBar<ColorStyle>(
                values: ColorStyle.values,
                selected: uiState.colorStyle,
                labelBuilder: (style) => style.label,
                onChanged: notifier.setColorStyle,
              ),
              const SizedBox(height: 14),
              ConnectedSegmentBar<ThemeMode>(
                values: const [
                  ThemeMode.dark,
                  ThemeMode.light,
                  ThemeMode.system,
                ],
                selected: uiState.themeMode,
                labelBuilder: (mode) => switch (mode) {
                  ThemeMode.dark => '深色模式 (Dark)',
                  ThemeMode.light => '浅色模式 (Light)',
                  ThemeMode.system => '跟随系统 (System)',
                },
                onChanged: notifier.setThemeMode,
              ),
            ],
          ),
        ),
        PrismListRow(
          leading: GlyphIcon(
            AppGlyphs.sparkles,
            size: 18,
            color: colorScheme.primary,
          ),
          title: 'OLED 纯黑背景 (toPureBlack)',
          subtitle: '暗色下 Page 底色降为 #000000，Card/Block/Inset 保持单调抬升层次',
          trailing: Switch(
            value: uiState.isPureBlack,
            onChanged: notifier.togglePureBlack,
          ),
          onPressed: () => notifier.togglePureBlack(!uiState.isPureBlack),
        ),
        PrismListRow(
          leading: GlyphIcon(
            AppGlyphs.folder,
            size: 18,
            color: colorScheme.primary,
          ),
          title: '桌面窗口侧边栏半透明材质 (Window Chrome Blur)',
          subtitle: '桌面端侧边导航栏保持 50%~72% 主题表面不透明度与 14% 分割线',
          trailing: Switch(
            value: uiState.sidebarTranslucent,
            onChanged: notifier.toggleSidebarTranslucent,
          ),
          onPressed: () =>
              notifier.toggleSidebarTranslucent(!uiState.sidebarTranslucent),
        ),
      ],
    );
  }
}

class _DynamicAlbumPaletteSection extends ConsumerWidget {
  const _DynamicAlbumPaletteSection({required this.uiState});

  final AppUiState uiState;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(appUiProvider.notifier);
    final colorScheme = Theme.of(context).colorScheme;

    return PrismSection(
      title: '专辑封面动态取色与无损曲目演示 (Dynamic HCT Seed)',
      trailing: StatusChip(
        label: '种子色 ${uiState.seedColor.hex}',
        tone: StatusChipTone.primary,
      ),
      children: [
        for (var i = 0; i < kDemoLosslessTracks.length; i++)
          _buildTrackRow(
            context,
            track: kDemoLosslessTracks[i],
            index: i,
            isSelected: i == uiState.activeTrackIndex,
            colorScheme: colorScheme,
            onTap: () => notifier.selectTrack(i),
          ),
      ],
    );
  }

  Widget _buildTrackRow(
    BuildContext context, {
    required DemoTrackSpec track,
    required int index,
    required bool isSelected,
    required dynamic colorScheme,
    required VoidCallback onTap,
  }) {
    return PrismListRow(
      leading: SizedBox.square(
        dimension: 20,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: track.seedColor,
            shape: AppShape.xs,
          ),
          child: Center(
            child: GlyphIcon(
              isSelected ? AppGlyphs.equalizer : AppGlyphs.musicNote,
              size: 13,
              color: Colors.white,
              fill: 1.0,
            ),
          ),
        ),
      ),
      title: track.title,
      subtitle: '${track.artist} · ${track.album}',
      isSelected: isSelected,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 110),
            child: StatusChip(
              label: track.formatBadge,
              tone: isSelected ? StatusChipTone.primary : StatusChipTone.neutral,
            ),
          ),
          const SizedBox(width: 8),
          SelectionBadge(selected: isSelected),
        ],
      ),
      onPressed: onTap,
    );
  }
}

class _SurfaceHierarchyAndBilingualSection extends ConsumerWidget {
  const _SurfaceHierarchyAndBilingualSection({required this.uiState});

  final AppUiState uiState;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final notifier = ref.read(appUiProvider.notifier);
    final track = uiState.activeTrack;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text(
                '四级表面嵌套 (Page -> Card -> Block -> Inset) 与双语歌词预览',
                style: AppTextStyle.headline.of(context),
              ),
              ConnectedSegmentBar<LyricsDisplayMode>(
                values: LyricsDisplayMode.values,
                selected: uiState.lyricsDisplayMode,
                labelBuilder: (mode) => mode.label,
                onChanged: notifier.setLyricsDisplayMode,
              ),
            ],
          ),
        ),
        // Level 2: Card (automatically raised from Page)
        PrismCard(
          corner: AppCorner.xl,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'SurfaceLevel.card (外层分组卡片 · AppCorner.xl = 24 dp)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.subheadline.of(
                        context,
                        emphasized: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const StatusChip(
                    label: 'Card Level',
                    tone: StatusChipTone.neutral,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Level 3: Block (automatically raised from Card)
              PrismCard(
                corner: AppCorner.lg,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'SurfaceLevel.block (内嵌双语歌词与候选槽位 · AppCorner.lg = 20 dp)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyle.footnote.of(
                              context,
                              emphasized: true,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const StatusChip(
                          label: 'Δ +0.3s · 完美吻合',
                          tone: StatusChipTone.success,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (uiState.lyricsDisplayMode !=
                        LyricsDisplayMode.translationOnly)
                      Text(
                        track.originalLyric,
                        style: AppTextStyle.title3.of(
                          context,
                          emphasized: true,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    if (uiState.lyricsDisplayMode ==
                        LyricsDisplayMode.bilingual)
                      const SizedBox(height: 4),
                    if (uiState.lyricsDisplayMode !=
                        LyricsDisplayMode.originalOnly)
                      Text(
                        track.translatedLyric,
                        style:
                            (uiState.lyricsDisplayMode ==
                                    LyricsDisplayMode.translationOnly
                                ? AppTextStyle.title3
                                : AppTextStyle.subheadline)
                                .of(
                                  context,
                                  emphasized:
                                      uiState.lyricsDisplayMode ==
                                      LyricsDisplayMode.translationOnly,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                      ),
                    const SizedBox(height: 14),
                    // Level 4: Inset (automatically raised from Block -> floor level)
                    const Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        StatusChip(
                          label: 'SurfaceLevel.inset (最深微构件层)',
                          glyph: AppGlyphs.check,
                          tone: StatusChipTone.neutral,
                        ),
                        StatusChip(
                          label: 'LRCLIB · 逐行时间轴',
                          glyph: AppGlyphs.musicNote,
                          tone: StatusChipTone.primary,
                        ),
                        StatusChip(
                          label: '火山翻译 · 同时间戳双行对齐',
                          glyph: AppGlyphs.translate,
                          tone: StatusChipTone.success,
                        ),
                        StatusChip(
                          label: '时长差 Δ +3.8s',
                          glyph: AppGlyphs.warning,
                          tone: StatusChipTone.warning,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RustCoreStatusSection extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(rustCoreStatusProvider);

    return PrismSection(
      title: 'Rust 核心桥接状态 (flutter_rust_bridge 2.13 + lofty)',
      trailing: StatusChip(
        label: status.loftyReady ? 'Lofty Ready' : 'Offline',
        glyph: AppGlyphs.check,
        tone: status.loftyReady
            ? StatusChipTone.success
            : StatusChipTone.warning,
      ),
      children: [
        PrismListRow(
          leading: const GlyphIcon(AppGlyphs.sparkles, size: 18),
          title: 'Rust Core 版本与架构',
          subtitle: 'v${status.version} · Target: ${status.targetArch}',
          trailing: const StatusChip(
            label: 'FFI Connected',
            tone: StatusChipTone.primary,
          ),
        ),
        PrismListRow(
          leading: const GlyphIcon(AppGlyphs.album, size: 18),
          title: '支持的无损/有损音频容器',
          subtitle: status.supportedFormats.join(' · '),
        ),
      ],
    );
  }
}

class _NowPlayingPreviewDialog extends ConsumerWidget {
  const _NowPlayingPreviewDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uiState = ref.watch(appUiProvider);
    final notifier = ref.read(appUiProvider.notifier);
    final track = uiState.activeTrack;

    return ElevatedSurfaceTheme(
      child: Builder(
        builder: (elevatedContext) {
          final colorScheme = Theme.of(elevatedContext).colorScheme;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: LiquidGlassPane(
                  style: LiquidGlassStyle.alert(colorScheme),
                  corner: AppCorner.alert,
                  padding: const EdgeInsets.all(24),
                  interactiveGlow: true,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          StatusChip(
                            label: track.formatBadge,
                            glyph: AppGlyphs.sparkles,
                            tone: StatusChipTone.primary,
                          ),
                          PrismIconButton(
                            glyph: AppGlyphs.close,
                            tooltip: '关闭全屏预览',
                            size: 34,
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        height: 180,
                        child: DecoratedBox(
                          decoration: ShapeDecoration(
                            shape: AppShape.xxl,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                track.seedColor,
                                track.seedColor.shiftTone(-24),
                              ],
                            ),
                          ),
                          child: const Center(
                            child: GlyphIcon(
                              AppGlyphs.album,
                              size: 64,
                              color: Colors.white,
                              fill: 1.0,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        track.title,
                        style: AppTextStyle.title2.of(
                          elevatedContext,
                          emphasized: true,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${track.artist} · ${track.album}',
                        style: AppTextStyle.callout.of(
                          elevatedContext,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 16),
                      PrismCard(
                        corner: AppCorner.lg,
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              track.originalLyric,
                              style: AppTextStyle.body.of(
                                elevatedContext,
                                emphasized: true,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              track.translatedLyric,
                              style: AppTextStyle.subheadline.of(
                                elevatedContext,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          PrismIconButton(
                            glyph: AppGlyphs.shuffle,
                            tooltip: '随机播放',
                            glass: true,
                            onPressed: () {},
                          ),
                          PrismIconButton(
                            glyph: AppGlyphs.skipPrevious,
                            tooltip: '上一首',
                            glass: true,
                            onPressed: notifier.nextTrack,
                          ),
                          PrismIconButton(
                            glyph: uiState.isPlaying
                                ? AppGlyphs.pause
                                : AppGlyphs.play,
                            tooltip: uiState.isPlaying ? '暂停' : '播放',
                            filled: true,
                            size: 52,
                            onPressed: notifier.togglePlay,
                          ),
                          PrismIconButton(
                            glyph: AppGlyphs.skipNext,
                            tooltip: '下一首',
                            glass: true,
                            onPressed: notifier.nextTrack,
                          ),
                          PrismIconButton(
                            glyph: AppGlyphs.heart,
                            tooltip: '收藏',
                            glass: true,
                            onPressed: () {},
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
