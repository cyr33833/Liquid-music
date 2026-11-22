import 'dart:io';

import 'package:flutter/material.dart'
    show
        Colors,
        DialogRoute,
        InputDecoration,
        Slider,
        Switch,
        TextField,
        Theme,
        ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/track.dart';
import '../providers/library_provider.dart';
import '../providers/playback_provider.dart';
import '../providers/theme_provider.dart';
import '../ui/ui.dart';
import '../widgets/bilingual_lyrics_view.dart';
import 'candidate_lookup_sheet.dart';
import 'library_tab_views.dart';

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
    final playbackState = ref.watch(playbackProvider);
    final notifier = ref.read(appUiProvider.notifier);
    final playbackNotifier = ref.read(playbackProvider.notifier);

    final activeRealTrack = playbackState.currentTrack;
    final demoTrack = uiState.activeTrack;
    final hasRealTrackPlayed =
        activeRealTrack != null &&
        !activeRealTrack.filePath.startsWith('demo://');

    final miniPlayerData = hasRealTrackPlayed
        ? MiniPlayerPreviewData(
            title: activeRealTrack.title,
            artist: activeRealTrack.artist,
            album: activeRealTrack.album,
            formatBadge: activeRealTrack.formatBadge,
            accentColor: activeRealTrack.seedColor,
            isPlaying: playbackState.isPlaying,
            progress: playbackState.progress,
            positionLabel: playbackState.positionLabel,
            durationLabel: playbackState.durationLabel,
            originalLyric: playbackState.currentLyricPair.original,
            translatedLyric: playbackState.currentLyricPair.translation,
          )
        : MiniPlayerPreviewData(
            title: demoTrack.title,
            artist: demoTrack.artist,
            album: demoTrack.album,
            formatBadge: demoTrack.formatBadge,
            accentColor: uiState.seedColor,
            isPlaying: uiState.isPlaying,
            progress: demoTrack.progress,
            positionLabel: demoTrack.positionLabel,
            durationLabel: demoTrack.durationLabel,
            originalLyric: demoTrack.originalLyric,
            translatedLyric: demoTrack.translatedLyric,
          );

    return LiquidNavigationShell(
      destinations: kAppDestinations,
      selectedIndex: uiState.selectedNavIndex,
      onSelectDestination: notifier.selectDestination,
      miniPlayerData: miniPlayerData,
      onTogglePlay: () {
        if (hasRealTrackPlayed) {
          playbackNotifier.togglePlayPause();
        } else {
          notifier.togglePlay();
        }
      },
      onNextTrack: () {
        if (hasRealTrackPlayed) {
          playbackNotifier.playNext();
        } else {
          notifier.nextTrack();
        }
      },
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
                  const LibraryExplorerSection(),
                  const SizedBox(height: 20),
                  const PlaylistsAndQueueSection(),
                  const SizedBox(height: 20),
                  const ListeningStatsSection(),
                  const SizedBox(height: 20),
                  const _LocalDirectoryScannerSection(),
                  const SizedBox(height: 20),
                  const VolcengineSettingsCard(),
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

class _LocalDirectoryScannerSection extends ConsumerStatefulWidget {
  const _LocalDirectoryScannerSection();

  @override
  ConsumerState<_LocalDirectoryScannerSection> createState() =>
      _LocalDirectoryScannerSectionState();
}

class _LocalDirectoryScannerSectionState
    extends ConsumerState<_LocalDirectoryScannerSection> {
  late final TextEditingController _dirController;

  @override
  void initState() {
    super.initState();
    final detected =
        ref.read(libraryProvider.notifier).detectDefaultMusicDirectory() ?? '';
    _dirController = TextEditingController(text: detected);
  }

  @override
  void dispose() {
    _dirController.dispose();
    super.dispose();
  }

  Future<void> _triggerScan() async {
    final libraryNotifier = ref.read(libraryProvider.notifier);
    final playbackNotifier = ref.read(playbackProvider.notifier);
    final path = _dirController.text.trim();
    final count = await libraryNotifier.scanLocalDirectory(path);
    if (count > 0 && mounted) {
      final scannedTracks = ref.read(libraryProvider).tracks;
      playbackNotifier.syncQueueFromLibrary(scannedTracks);
    }
  }

  @override
  Widget build(BuildContext context) {
    final libState = ref.watch(libraryProvider);
    final playbackState = ref.watch(playbackProvider);
    final playbackNotifier = ref.read(playbackProvider.notifier);
    final colorScheme = Theme.of(context).colorScheme;

    final realTracks = libState.tracks
        .where((t) => !t.filePath.startsWith('demo://'))
        .toList();

    return PrismSection(
      title: '本地无损曲库扫描引擎 (Rust Lofty Scanner & Audio Engine)',
      trailing: StatusChip(
        label: playbackState.backendName,
        glyph: AppGlyphs.equalizer,
        tone: StatusChipTone.primary,
      ),
      footer: libState.lastScanError ??
          (libState.lastScanRootDir != null
              ? '最近扫描: ${libState.lastScanRootDir} · 检索 ${libState.lastScannedFilesChecked} 个文件 · 耗时 ${libState.lastScanElapsedMs} ms'
              : '支持 FLAC / WAV / MP3 / AAC / M4A / OGG / OPUS 并发目录扫描与内嵌封面主题色提取'),
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _dirController,
                      autocorrect: false,
                      style: AppTextStyle.subheadline.of(context),
                      decoration: const InputDecoration(
                        hintText: '输入本地音乐目录路径 (如 ../音乐/My_music)',
                        isDense: true,
                        border: AppShape.input,
                        enabledBorder: AppShape.input,
                        focusedBorder: AppShape.input,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  PrismButton(
                    label: libState.isScanning ? '扫描中...' : '扫描目录',
                    glyph: AppGlyphs.folder,
                    filled: true,
                    onPressed: libState.isScanning ? null : _triggerScan,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  StatusChip(
                    label: '总曲目: ${libState.tracks.length} 首',
                    glyph: AppGlyphs.musicNote,
                    tone: StatusChipTone.primary,
                  ),
                  StatusChip(
                    label: '无损曲目: ${libState.losslessCount} 首',
                    glyph: AppGlyphs.sparkles,
                    tone: StatusChipTone.success,
                  ),
                  if (realTracks.isNotEmpty)
                    StatusChip(
                      label: '已加载真实本地文件: ${realTracks.length} 首',
                      glyph: AppGlyphs.check,
                      tone: StatusChipTone.success,
                    ),
                ],
              ),
            ],
          ),
        ),
        for (final track in realTracks.take(12))
          PrismListRow(
            leading: _TrackArtworkBadge(track: track),
            title: track.title,
            subtitle:
                '${track.artist} · ${track.album} (${track.formattedDuration})',
            isSelected: playbackState.currentTrack?.id == track.id,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 120),
                  child: StatusChip(
                    label: track.formatBadge,
                    tone: track.isLossless
                        ? StatusChipTone.primary
                        : StatusChipTone.neutral,
                  ),
                ),
                const SizedBox(width: 6),
                PrismIconButton(
                  glyph: AppGlyphs.translate,
                  tooltip: '候选歌词/封面检索与 FLAC 原子写入',
                  size: 32,
                  onPressed: () {
                    showCandidateLookupDialog(context, ref, track);
                  },
                ),
                const SizedBox(width: 6),
                GlyphIcon(
                  playbackState.currentTrack?.id == track.id &&
                          playbackState.isPlaying
                      ? AppGlyphs.equalizer
                      : AppGlyphs.play,
                  size: 18,
                  color: colorScheme.primary,
                  fill: 1.0,
                ),
              ],
            ),
            onPressed: () {
              playbackNotifier.playTrack(
                track,
                newQueue: realTracks,
              );
            },
          ),
      ],
    );
  }
}

class _TrackArtworkBadge extends StatelessWidget {
  const _TrackArtworkBadge({required this.track});

  final TrackModel track;

  @override
  Widget build(BuildContext context) {
    final artPath = track.artworkCachePath;
    if (artPath != null && File(artPath).existsSync()) {
      return SizedBox.square(
        dimension: 24,
        child: ClipPath(
          clipper: const ShapeBorderClipper(shape: AppShape.xs),
          child: Image.file(
            File(artPath),
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _fallbackBox(),
          ),
        ),
      );
    }
    return _fallbackBox();
  }

  Widget _fallbackBox() {
    return SizedBox.square(
      dimension: 24,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: track.seedColor,
          shape: AppShape.xs,
        ),
        child: const Center(
          child: GlyphIcon(
            AppGlyphs.musicNote,
            size: 14,
            color: Colors.white,
            fill: 1.0,
          ),
        ),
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
              tone: isSelected
                  ? StatusChipTone.primary
                  : StatusChipTone.neutral,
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
              PrismButton(
                key: const ValueKey('open_candidate_lookup_btn'),
                label: '候选歌词/封面检索 & 火山翻译',
                glyph: AppGlyphs.translate,
                filled: true,
                onPressed: () {
                  final libTracks = ref.read(libraryProvider).tracks;
                  final activeTrack =
                      ref.read(playbackProvider).currentTrack ??
                      (libTracks.isNotEmpty
                          ? libTracks.first
                          : TrackModel(
                              id: 'demo_0',
                              filePath: 'demo://track_0.flac',
                              parentDir: 'demo://library',
                              fileName: '${track.artist} - ${track.title}.flac',
                              fileSize: 38 * 1024 * 1024,
                              modifiedMs: 0,
                              title: track.title,
                              artist: track.artist,
                              album: track.album,
                              durationMs: 256000,
                              format: 'FLAC',
                              embeddedLyrics:
                                  '${track.originalLyric}\n${track.translatedLyric}',
                              seedColorArgb: track.seedColor.toARGB32(),
                            ));
                  showCandidateLookupDialog(context, ref, activeTrack);
                },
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
    final playbackState = ref.watch(playbackProvider);
    final notifier = ref.read(appUiProvider.notifier);
    final playbackNotifier = ref.read(playbackProvider.notifier);

    final activeRealTrack = playbackState.currentTrack;
    final hasReal =
        activeRealTrack != null &&
        !activeRealTrack.filePath.startsWith('demo://');
    final demoTrack = uiState.activeTrack;

    final title = hasReal ? activeRealTrack.title : demoTrack.title;
    final subtitle = hasReal
        ? '${activeRealTrack.artist} · ${activeRealTrack.album}'
        : '${demoTrack.artist} · ${demoTrack.album}';
    final formatBadge = hasReal
        ? activeRealTrack.formatBadge
        : demoTrack.formatBadge;
    final seedColor = hasReal ? activeRealTrack.seedColor : uiState.seedColor;
    final artworkPath = hasReal ? activeRealTrack.artworkCachePath : null;
    final isPlaying = hasReal ? playbackState.isPlaying : uiState.isPlaying;

    return ElevatedSurfaceTheme(
      child: Builder(
        builder: (elevatedContext) {
          final colorScheme = Theme.of(elevatedContext).colorScheme;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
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
                          Flexible(
                            child: StatusChip(
                              label: formatBadge,
                              glyph: AppGlyphs.sparkles,
                              tone: StatusChipTone.primary,
                            ),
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
                        height: 190,
                        child:
                            artworkPath != null &&
                                File(artworkPath).existsSync()
                            ? ClipPath(
                                clipper: const ShapeBorderClipper(
                                  shape: AppShape.xxl,
                                ),
                                child: Image.file(
                                  File(artworkPath),
                                  fit: BoxFit.cover,
                                ),
                              )
                            : DecoratedBox(
                                decoration: ShapeDecoration(
                                  shape: AppShape.xxl,
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      seedColor,
                                      seedColor.shiftTone(-24),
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
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.title2.of(
                          elevatedContext,
                          emphasized: true,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.callout.of(
                          elevatedContext,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (hasReal) ...[
                        Slider(
                          value: playbackState.progress,
                          onChanged: (v) {
                            final total = playbackState.durationMs > 0
                                ? playbackState.durationMs
                                : activeRealTrack.durationMs;
                            playbackNotifier.seekTo((v * total).round());
                          },
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              playbackState.positionLabel,
                              style: AppTextStyle.caption1.of(
                                elevatedContext,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                            Text(
                              playbackState.durationLabel,
                              style: AppTextStyle.caption1.of(
                                elevatedContext,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                      ],
                      PrismCard(
                        corner: AppCorner.lg,
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '实时滚动双语歌词 (点击任意行跳转进度)',
                                  style: AppTextStyle.caption1.of(
                                    elevatedContext,
                                    emphasized: true,
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                ConnectedSegmentBar<LyricsDisplayMode>(
                                  values: LyricsDisplayMode.values,
                                  selected: uiState.lyricsDisplayMode,
                                  labelBuilder: (m) => m.label,
                                  onChanged: notifier.setLyricsDisplayMode,
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            BilingualLyricsView(
                              document: hasReal
                                  ? playbackState.parsedLyrics
                                  : parseLyricsSafe(
                                      '${demoTrack.originalLyric}\n${demoTrack.translatedLyric}',
                                    ),
                              activeIndex: hasReal
                                  ? playbackState.activeLyricIndex.clamp(0, 999)
                                  : 0,
                              displayMode: uiState.lyricsDisplayMode,
                              maxHeight: 160,
                              onSeekToMs: (ms) {
                                playbackNotifier.seekTo(ms);
                              },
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
                            onPressed: playbackNotifier.toggleShuffle,
                          ),
                          PrismIconButton(
                            glyph: AppGlyphs.skipPrevious,
                            tooltip: '上一首',
                            glass: true,
                            onPressed: () {
                              if (hasReal) {
                                playbackNotifier.playPrevious();
                              } else {
                                notifier.nextTrack();
                              }
                            },
                          ),
                          PrismIconButton(
                            glyph: isPlaying ? AppGlyphs.pause : AppGlyphs.play,
                            tooltip: isPlaying ? '暂停' : '播放',
                            filled: true,
                            size: 52,
                            onPressed: () {
                              if (hasReal) {
                                playbackNotifier.togglePlayPause();
                              } else {
                                notifier.togglePlay();
                              }
                            },
                          ),
                          PrismIconButton(
                            glyph: AppGlyphs.skipNext,
                            tooltip: '下一首',
                            glass: true,
                            onPressed: () {
                              if (hasReal) {
                                playbackNotifier.playNext();
                              } else {
                                notifier.nextTrack();
                              }
                            },
                          ),
                          PrismIconButton(
                            glyph: AppGlyphs.repeat,
                            tooltip: playbackState.repeatMode.label,
                            glass: true,
                            onPressed: playbackNotifier.cycleRepeatMode,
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
