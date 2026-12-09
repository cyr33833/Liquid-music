import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart'
    show
        ColorScheme,
        Colors,
        DialogRoute,
        InputDecoration,
        Material,
        MaterialType,
        TextField,
        Theme;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/platform/android_platform_bridge.dart';
import '../models/library_views.dart';
import '../models/track.dart';
import '../providers/feedback_provider.dart';
import '../providers/library_provider.dart';
import '../providers/playback_provider.dart';
import '../providers/theme_provider.dart';
import '../ui/ui.dart';
import 'candidate_lookup_sheet.dart';

/// Flagship FlClash Bento Library & Explorer Page:
/// - Clean Hero Now Playing card + Library Overview card
/// - Responsive 7-tab Library Explorer with full Search, Sort & Lazy Slivers
/// - Interactive drill-down for Albums, Artists, Genres, and Folders
class LibraryPage extends ConsumerStatefulWidget {
  const LibraryPage({super.key});

  @override
  ConsumerState<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends ConsumerState<LibraryPage> {
  late final TextEditingController _searchController;
  String? _selectedAlbumId;
  String? _selectedArtistName;
  String? _selectedGenreName;
  String? _selectedFolderPath;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _clearDrillDown() {
    if (_selectedAlbumId != null ||
        _selectedArtistName != null ||
        _selectedGenreName != null ||
        _selectedFolderPath != null) {
      setState(() {
        _selectedAlbumId = null;
        _selectedArtistName = null;
        _selectedGenreName = null;
        _selectedFolderPath = null;
      });
    }
  }

  Future<void> _scanDetectedOrPickFolder() async {
    final libNotifier = ref.read(libraryProvider.notifier);
    if (Platform.isAndroid) {
      final hasPerm = await AndroidPlatformBridge.hasAudioPermission();
      if (!hasPerm) {
        final granted = await AndroidPlatformBridge.requestAudioPermission();
        if (!granted && mounted) {
          ref
              .read(appFeedbackProvider.notifier)
              .show(
                '需要授予本地音频读取权限后才能扫描音乐',
                tone: StatusChipTone.warning,
                glyph: AppGlyphs.warning,
              );
          return;
        }
      }
      final pickRes = await AndroidPlatformBridge.pickDirectoryWithResult();
      if (!mounted) return;
      if (pickRes.errorMessage != null) {
        ref
            .read(appFeedbackProvider.notifier)
            .show(
              pickRes.errorMessage!,
              tone: StatusChipTone.warning,
              glyph: AppGlyphs.warning,
            );
        return;
      }
      final targetPath = pickRes.path;
      if (targetPath == null || targetPath.isEmpty) {
        return;
      }
      final count = await libNotifier.scanLocalDirectory(
        targetPath,
        replaceExistingDirs: true,
      );
      if (!mounted) return;
      final libState = ref.read(libraryProvider);
      if (libState.lastScanError != null) {
        ref
            .read(appFeedbackProvider.notifier)
            .show(
              libState.lastScanError!,
              tone: StatusChipTone.error,
              glyph: AppGlyphs.warning,
            );
      } else {
        ref
            .read(playbackProvider.notifier)
            .syncQueueFromLibrary(libState.tracks);
        ref
            .read(appFeedbackProvider.notifier)
            .show('已扫描所选目录：共 $count 首曲目');
      }
      return;
    }

    if (Platform.isWindows) {
      try {
        const script =
            'Add-Type -AssemblyName System.Windows.Forms; '
            '\$d = New-Object System.Windows.Forms.FolderBrowserDialog; '
            '\$d.Description = "选择无损音乐目录"; '
            'if (\$d.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { '
            'Write-Output \$d.SelectedPath }';
        final result = await Process.run(
          'powershell',
          ['-NoProfile', '-STA', '-Command', script],
        );
        final path = result.stdout.toString().trim();
        if (path.isEmpty || !mounted) {
          return;
        }
        final count = await libNotifier.scanLocalDirectory(
          path,
          replaceExistingDirs: true,
        );
        if (!mounted) return;
        final libState = ref.read(libraryProvider);
        if (libState.lastScanError != null) {
          ref
              .read(appFeedbackProvider.notifier)
              .show(
                libState.lastScanError!,
                tone: StatusChipTone.error,
                glyph: AppGlyphs.warning,
              );
        } else {
          ref
              .read(playbackProvider.notifier)
              .syncQueueFromLibrary(libState.tracks);
          ref
              .read(appFeedbackProvider.notifier)
              .show('已扫描所选目录：共 $count 首曲目');
        }
        return;
      } catch (_) {}
    }

    final detected = libNotifier.detectDefaultMusicDirectory();
    if (detected != null) {
      final count = await libNotifier.scanLocalDirectory(detected);
      if (!mounted) return;
      final libState = ref.read(libraryProvider);
      if (libState.lastScanError != null) {
        ref
            .read(appFeedbackProvider.notifier)
            .show(
              libState.lastScanError!,
              tone: StatusChipTone.error,
              glyph: AppGlyphs.warning,
            );
      } else {
        ref
            .read(playbackProvider.notifier)
            .syncQueueFromLibrary(libState.tracks);
        ref
            .read(appFeedbackProvider.notifier)
            .show('已刷新 $count 首本地曲目');
      }
      return;
    }

    if (mounted) {
      ref.read(appUiProvider.notifier).selectDestination(3);
      ref
          .read(appFeedbackProvider.notifier)
          .show(
            '请在设置页添加本地音乐文件夹路径',
            tone: StatusChipTone.primary,
            glyph: AppGlyphs.folder,
          );
    }
  }

  void _playTrackList(List<TrackModel> tracks, TrackModel target) {
    if (tracks.isEmpty) return;
    unawaited(
      ref.read(playbackProvider.notifier).playTrack(target, newQueue: tracks),
    );
    ref.read(appUiProvider.notifier).setCustomSeedColor(target.seedColor);
  }

  void _playAllInOrder(List<TrackModel> tracks) {
    if (tracks.isEmpty) return;
    unawaited(ref.read(playbackProvider.notifier).playAllInOrder(tracks));
    ref.read(appUiProvider.notifier).setCustomSeedColor(tracks.first.seedColor);
  }

  void _shufflePlayTrackList(List<TrackModel> tracks) {
    if (tracks.isEmpty) return;
    unawaited(ref.read(playbackProvider.notifier).playShuffled(tracks));
    ref
        .read(appFeedbackProvider.notifier)
        .show('已开启随机播放（${tracks.length} 首曲目）');
  }

  Future<void> _showTrackQuickMenu(TrackModel track) async {
    final playlists = ref.read(libraryProvider).playlists;
    final isMobileSheet =
        Platform.isAndroid ||
        MediaQuery.sizeOf(context).width <
            LiquidNavigationShell.desktopBreakpoint;
    await Navigator.of(context).push(
      DialogRoute<void>(
        context: context,
        barrierDismissible: true,
        barrierColor: Theme.of(context).colorScheme.modalScrim,
        builder: (dialogContext) {
          final size = MediaQuery.sizeOf(dialogContext);
          final bottomPad = MediaQuery.paddingOf(dialogContext).bottom;
          return Align(
            alignment: isMobileSheet
                ? Alignment.bottomCenter
                : Alignment.center,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: isMobileSheet ? 520 : 420,
                maxHeight: size.height * (isMobileSheet ? 0.80 : 0.86),
              ),
              child: Padding(
                padding: isMobileSheet
                    ? EdgeInsets.fromLTRB(
                        12,
                        12,
                        12,
                        math.max(12.0, bottomPad + 6.0),
                      )
                    : const EdgeInsets.all(16),
                child: ElevatedSurfaceTheme(
                  child: Builder(
                    builder: (elevatedContext) {
                      final cs = Theme.of(elevatedContext).colorScheme;
                      return Material(
                        type: MaterialType.transparency,
                        child: LiquidGlassPane(
                          style: LiquidGlassStyle.alert(cs),
                          corner: AppCorner.card,
                          padding: const EdgeInsets.all(18),
                          child: SingleChildScrollView(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (isMobileSheet) ...[
                                  Center(
                                    child: DecoratedBox(
                                      decoration: ShapeDecoration(
                                        color: cs.onSurface.withValues(
                                          alpha: 0.22,
                                        ),
                                        shape: AppShape.full,
                                      ),
                                      child: const SizedBox(
                                        width: 36,
                                        height: 4,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                ],
                            Row(
                              children: [
                                TrackArtworkBox(
                                  seedColor: track.seedColor,
                                  artworkPath: track.artworkCachePath,
                                  size: 40,
                                  corner: AppCorner.sm,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        track.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTextStyle.subheadline.of(
                                          elevatedContext,
                                          emphasized: true,
                                        ),
                                      ),
                                      Text(
                                        track.artist,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTextStyle.caption1.of(
                                          elevatedContext,
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                PrismIconButton(
                                  glyph: AppGlyphs.close,
                                  tooltip: '关闭',
                                  size: 32,
                                  onPressed: () =>
                                      Navigator.of(dialogContext).pop(),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            const HairlineDivider(),
                            const SizedBox(height: 10),
                            PrismListRow(
                              leading: GlyphIcon(
                                AppGlyphs.play,
                                size: 17,
                                color: cs.onSurfaceVariant,
                              ),
                              title: '下一首播放',
                              onPressed: () {
                                ref
                                    .read(playbackProvider.notifier)
                                    .insertPlayNext(track);
                                Navigator.of(dialogContext).pop();
                                ref
                                    .read(appFeedbackProvider.notifier)
                                    .show('已插入下一首播放：${track.title}');
                              },
                            ),
                            PrismListRow(
                              leading: GlyphIcon(
                                AppGlyphs.heart,
                                size: 17,
                                fill: track.isFavorite ? 1.0 : 0.0,
                                color: track.isFavorite
                                    ? cs.destructive
                                    : cs.onSurfaceVariant,
                              ),
                              title: track.isFavorite ? '取消收藏' : '加入收藏',
                              onPressed: () {
                                ref
                                    .read(libraryProvider.notifier)
                                    .toggleFavorite(track.id);
                                ref
                                    .read(playbackProvider.notifier)
                                    .syncQueueFromLibrary(
                                      ref.read(libraryProvider).tracks,
                                    );
                                Navigator.of(dialogContext).pop();
                                ref
                                    .read(appFeedbackProvider.notifier)
                                    .show(
                                      track.isFavorite
                                          ? '已移出我喜欢的音乐'
                                          : '已收藏：${track.title}',
                                    );
                              },
                            ),
                            PrismListRow(
                              leading: GlyphIcon(
                                AppGlyphs.playlists,
                                size: 17,
                                color: cs.onSurfaceVariant,
                              ),
                              title: '加入播放队列末尾',
                              onPressed: () {
                                ref
                                    .read(playbackProvider.notifier)
                                    .addToQueue(track);
                                Navigator.of(dialogContext).pop();
                                ref
                                    .read(appFeedbackProvider.notifier)
                                    .show('已添加到当前播放队列');
                              },
                            ),
                            PrismListRow(
                              leading: GlyphIcon(
                                AppGlyphs.sparkles,
                                size: 17,
                                color: cs.onSurfaceVariant,
                              ),
                              title: '匹配歌词/封面并写入双语标签',
                              onPressed: () {
                                Navigator.of(dialogContext).pop();
                                unawaited(
                                  showCandidateLookupDialog(
                                    context,
                                    ref,
                                    track,
                                  ),
                                );
                              },
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '添加到自建歌单',
                              style: AppTextStyle.caption1.of(
                                elevatedContext,
                                emphasized: true,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 6),
                            if (playlists.isEmpty)
                              PrismButton(
                                label: '新建歌单并收录',
                                glyph: AppGlyphs.plus,
                                onPressed: () {
                                  final created = ref
                                      .read(libraryProvider.notifier)
                                      .createPlaylist('默认收藏歌单');
                                  ref
                                      .read(libraryProvider.notifier)
                                      .addTrackToPlaylist(created.id, track.id);
                                  Navigator.of(dialogContext).pop();
                                  ref
                                      .read(appFeedbackProvider.notifier)
                                      .show('已加入歌单「${created.name}」');
                                },
                              )
                            else
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxHeight: 160,
                                ),
                                child: SingleChildScrollView(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      for (final pl in playlists)
                                        PrismListRow(
                                          leading: GlyphIcon(
                                            AppGlyphs.plus,
                                            size: 16,
                                            color: cs.onSurfaceVariant,
                                          ),
                                          title: pl.name,
                                          subtitle: '${pl.trackIds.length} 首曲目',
                                          onPressed: () {
                                            ref
                                                .read(libraryProvider.notifier)
                                                .addTrackToPlaylist(
                                                  pl.id,
                                                  track.id,
                                                );
                                            Navigator.of(dialogContext).pop();
                                            ref
                                                .read(
                                                  appFeedbackProvider.notifier,
                                                )
                                                .show('已加入歌单「${pl.name}」');
                                          },
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final libState = ref.watch(libraryProvider);
    final libNotifier = ref.read(libraryProvider.notifier);
    final playbackMeta = ref.watch(
      playbackProvider.select((s) => (s.currentTrack?.id, s.isPlaying)),
    );
    final currentTrackId = playbackMeta.$1;
    final isAudioPlaying = playbackMeta.$2;
    final filteredSongs = libState.filteredTracks;
    final albums = libNotifier.albums;
    final artists = libNotifier.artists;
    final genres = libState.browseTab == LibraryBrowseTab.genres
        ? libNotifier.genres
        : const <GenreSummary>[];
    final folders = libState.browseTab == LibraryBrowseTab.folders
        ? libNotifier.folders
        : const <FolderSummary>[];

    // Resolve active drill-down slice if selected
    ({
      String title,
      String subtitle,
      List<TrackModel> tracks,
      String? artworkPath,
      Color seedColor,
    })?
    drillDown;

    if (libState.browseTab == LibraryBrowseTab.albums &&
        _selectedAlbumId != null) {
      for (final a in albums) {
        if (a.id == _selectedAlbumId) {
          drillDown = (
            title: a.title,
            subtitle: '${a.artist} · ${a.trackCount} 首曲目',
            tracks: a.tracks,
            artworkPath: a.artworkCachePath,
            seedColor: a.seedColor,
          );
          break;
        }
      }
    } else if (libState.browseTab == LibraryBrowseTab.artists &&
        _selectedArtistName != null) {
      for (final a in artists) {
        if (a.name == _selectedArtistName) {
          drillDown = (
            title: a.name,
            subtitle: '${a.albumCount} 张专辑 · ${a.trackCount} 首曲目',
            tracks: a.tracks,
            artworkPath: a.tracks.firstOrNull?.artworkCachePath,
            seedColor: a.seedColor,
          );
          break;
        }
      }
    } else if (libState.browseTab == LibraryBrowseTab.genres &&
        _selectedGenreName != null) {
      for (final g in genres) {
        if (g.name == _selectedGenreName) {
          drillDown = (
            title: g.name,
            subtitle: '${g.trackCount} 首曲目',
            tracks: g.tracks,
            artworkPath: g.tracks.firstOrNull?.artworkCachePath,
            seedColor: g.seedColor,
          );
          break;
        }
      }
    } else if (libState.browseTab == LibraryBrowseTab.folders &&
        _selectedFolderPath != null) {
      for (final f in folders) {
        if (f.path == _selectedFolderPath) {
          drillDown = (
            title: f.folderName,
            subtitle: '${f.path} · ${f.trackCount} 首曲目',
            tracks: f.tracks,
            artworkPath: f.tracks.firstOrNull?.artworkCachePath,
            seedColor: f.tracks.firstOrNull?.seedColor ?? cs.primary,
          );
          break;
        }
      }
    }

    final List<TrackModel> activeSongSlice = switch (libState.browseTab) {
      LibraryBrowseTab.favorites => libState.favoriteTracks,
      LibraryBrowseTab.recent => libState.recentlyPlayedTracks,
      _ => filteredSongs,
    };

    final mediaPad = MediaQuery.paddingOf(context);
    final topPad = mediaPad.top + 16.0;
    final bottomPad = AppLayout.scrollBottomPadding(context);
    final hPad = AppLayout.pageHorizontalPadding(context);
    final losslessPct = libState.tracks.isEmpty
        ? 0
        : ((libState.losslessCount / libState.tracks.length) * 100).round();

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(hPad, topPad, hPad, 0),
          sliver: SliverList.list(
            children: [
              // Clean Page Title Row with condensed metadata subtitle
              Wrap(
                spacing: 12,
                runSpacing: 10,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '本地音乐库',
                        style: AppTextStyle.headline.of(
                          context,
                          emphasized: true,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${libState.tracks.length} 首曲目 · ${albums.length} 张专辑 · ${artists.length} 位歌手 · 无损 $losslessPct%',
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
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      PrismButton(
                        key: const ValueKey('scan_sample_dir_btn'),
                        label: libState.isScanning ? '扫描中...' : '扫描目录',
                        glyph: AppGlyphs.folderSearch,
                        onPressed: libState.isScanning
                            ? null
                            : _scanDetectedOrPickFolder,
                      ),
                      PrismButton(
                        key: const ValueKey('shuffle_play_all_btn'),
                        label: '随机播放',
                        glyph: AppGlyphs.shuffle,
                        onPressed: filteredSongs.isEmpty
                            ? null
                            : () => _shufflePlayTrackList(filteredSongs),
                      ),
                      PrismButton(
                        key: const ValueKey('play_all_btn'),
                        label: '全部播放',
                        glyph: AppGlyphs.play,
                        filled: true,
                        onPressed: filteredSongs.isEmpty
                            ? null
                            : () => _playAllInOrder(filteredSongs),
                      ),
                      PrismIconButton(
                        key: const ValueKey('library_lookup_btn'),
                        glyph: AppGlyphs.sparkles,
                        tooltip: '匹配歌词/封面与双语注入',
                        ghost: true,
                        size: 36,
                        onPressed: filteredSongs.isEmpty &&
                                ref.read(playbackProvider).currentTrack == null
                            ? null
                            : () {
                                final target =
                                    ref.read(playbackProvider).currentTrack ??
                                    filteredSongs.firstOrNull;
                                if (target != null) {
                                  unawaited(
                                    showCandidateLookupDialog(
                                      context,
                                      ref,
                                      target,
                                    ),
                                  );
                                }
                              },
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Flat Search, Sort & 7-Tab Toolbar (no nested outer box)
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('library_search_input'),
                      controller: _searchController,
                      onChanged: (v) {
                        _clearDrillDown();
                        libNotifier.setSearchQuery(v);
                      },
                      style: AppTextStyle.subheadline.of(context),
                      decoration: InputDecoration(
                        hintText: '搜索曲名、歌手、专辑、流派、格式或双语歌词...',
                        prefixIcon: Padding(
                          padding: const EdgeInsets.only(
                            left: 12,
                            right: 8,
                          ),
                          child: GlyphIcon(
                            AppGlyphs.search,
                            size: 16,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        prefixIconConstraints: const BoxConstraints(
                          minWidth: 34,
                          minHeight: 34,
                        ),
                        suffixIcon: libState.searchQuery.isNotEmpty
                            ? Padding(
                                padding: const EdgeInsets.only(right: 4),
                                child: PrismIconButton(
                                  glyph: AppGlyphs.close,
                                  tooltip: '清空搜索',
                                  ghost: true,
                                  size: 28,
                                  onPressed: () {
                                    _searchController.clear();
                                    libNotifier.setSearchQuery('');
                                  },
                                ),
                              )
                            : null,
                        isDense: true,
                        filled: true,
                        fillColor: cs.segmentTrackSurface,
                        border: AppShape.inputBorder(cs),
                        enabledBorder: AppShape.inputBorder(cs),
                        focusedBorder: AppShape.inputBorder(
                          cs,
                          focused: true,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  PrismButton(
                    label: libState.sortOption.label,
                    glyph: AppGlyphs.sliders,
                    onPressed: () {
                      const opts = TrackSortOption.values;
                      final next =
                          opts[(opts.indexOf(libState.sortOption) + 1) %
                              opts.length];
                      libNotifier.setSortOption(next);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ConnectedSegmentBar<LibraryBrowseTab>(
                key: const ValueKey('library_browse_segment'),
                values: LibraryBrowseTab.values,
                selected: libState.browseTab,
                scrollable: true,
                labelBuilder: (tab) => tab.label,
                glyphBuilder: (tab) => switch (tab) {
                  LibraryBrowseTab.songs => AppGlyphs.musicNote,
                  LibraryBrowseTab.albums => AppGlyphs.album,
                  LibraryBrowseTab.artists => AppGlyphs.artist,
                  LibraryBrowseTab.genres => AppGlyphs.sparkles,
                  LibraryBrowseTab.folders => AppGlyphs.folder,
                  LibraryBrowseTab.favorites => AppGlyphs.heart,
                  LibraryBrowseTab.recent => AppGlyphs.play,
                },
                onChanged: (tab) {
                  _clearDrillDown();
                  libNotifier.setBrowseTab(tab);
                },
              ),
              const SizedBox(height: 14),

              // Drill-down header if viewing specific Album / Artist / Genre / Folder
              if (drillDown != null) ...[
                PrismCard(
                  corner: AppCorner.lg,
                  padding: const EdgeInsets.all(14),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          PrismIconButton(
                            key: const ValueKey('drilldown_back_btn'),
                            glyph: AppGlyphs.arrowLeft,
                            tooltip: '返回上级分类',
                            size: 36,
                            onPressed: _clearDrillDown,
                          ),
                          const SizedBox(width: 10),
                          TrackArtworkBox(
                            seedColor: drillDown.seedColor,
                            artworkPath: drillDown.artworkPath,
                            size: 46,
                            corner: AppCorner.md,
                          ),
                          const SizedBox(width: 12),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 420),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  drillDown.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyle.subheadline.of(
                                    context,
                                    emphasized: true,
                                  ),
                                ),
                                Text(
                                  drillDown.subtitle,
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
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          PrismButton(
                            label: '播放本列表',
                            glyph: AppGlyphs.play,
                            filled: true,
                            onPressed: drillDown.tracks.isEmpty
                                ? null
                                : () => _playAllInOrder(drillDown!.tracks),
                          ),
                          PrismButton(
                            label: '随机播放',
                            glyph: AppGlyphs.shuffle,
                            onPressed: drillDown.tracks.isEmpty
                                ? null
                                : () => _shufflePlayTrackList(drillDown!.tracks),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ],
          ),
        ),

        // Sliver Body Content (Drill-down OR Songs/Favorites/Recent OR Category Grids)
        ..._buildBodySlivers(
          context,
          cs: cs,
          libState: libState,
          currentTrackId: currentTrackId,
          isAudioPlaying: isAudioPlaying,
          activeSongSlice: drillDown?.tracks ?? activeSongSlice,
          isDrillDown: drillDown != null,
          albums: albums,
          artists: artists,
          genres: genres,
          folders: folders,
        ),

        // Bottom inset clearing FloatingMiniPlayer (+ NavigationDock on mobile)
        SliverToBoxAdapter(child: SizedBox(height: bottomPad)),
      ],
    );
  }

  List<Widget> _buildBodySlivers(
    BuildContext context, {
    required ColorScheme cs,
    required LibraryState libState,
    required String? currentTrackId,
    required bool isAudioPlaying,
    required List<TrackModel> activeSongSlice,
    required bool isDrillDown,
    required List<AlbumSummary> albums,
    required List<ArtistSummary> artists,
    required List<GenreSummary> genres,
    required List<FolderSummary> folders,
  }) {
    final hPad = AppLayout.pageHorizontalPadding(context);
    if (isDrillDown ||
        libState.browseTab == LibraryBrowseTab.songs ||
        libState.browseTab == LibraryBrowseTab.favorites ||
        libState.browseTab == LibraryBrowseTab.recent) {
      if (activeSongSlice.isEmpty) {
        return [
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: hPad),
            sliver: SliverToBoxAdapter(
              child: PrismCard(
                corner: AppCorner.lg,
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    libState.browseTab == LibraryBrowseTab.favorites
                        ? '尚未收藏任何曲目，点击曲目右侧心形图标即可收藏'
                        : (libState.browseTab == LibraryBrowseTab.recent
                              ? '暂无最近播放记录，点击任意曲目开始聆听'
                              : '未找到匹配的曲目，请调整搜索关键词或扫描本地目录'),
                    style: AppTextStyle.subheadline.of(
                      context,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ];
      }

      final isDark = cs.brightness == Brightness.dark;
      final headerHairline = (isDark ? Colors.white : Colors.black).withValues(
        alpha: 0.06,
      );

      return [
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: hPad),
          sliver: SliverToBoxAdapter(
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth < 560) {
                  return const SizedBox.shrink();
                }
                final headerStyle = AppTextStyle.caption2.of(
                  context,
                  emphasized: true,
                  color: cs.onSurfaceVariant,
                );
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 2, 10, 8),
                      child: Row(
                        children: [
                          Expanded(child: Text('曲目', style: headerStyle)),
                          const SizedBox(width: 12),
                          SizedBox(
                            width: 136,
                            child: Text('音质', style: headerStyle),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 56,
                            child: Text(
                              '时长',
                              textAlign: TextAlign.right,
                              style: headerStyle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 96,
                            child: Text(
                              '操作',
                              textAlign: TextAlign.right,
                              style: headerStyle,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      height: 1,
                      width: double.infinity,
                      child: ColoredBox(color: headerHairline),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: hPad),
          sliver: SliverList.builder(
            itemCount: activeSongSlice.length,
            itemBuilder: (context, index) {
              final track = activeSongSlice[index];
              final isPlayingTrack = currentTrackId == track.id;
              return _TrackListRow(
                track: track,
                isPlayingTrack: isPlayingTrack,
                isCurrentlyPlayingAudio: isPlayingTrack && isAudioPlaying,
                onTap: () => _playTrackList(activeSongSlice, track),
                onToggleFavorite: () {
                  ref.read(libraryProvider.notifier).toggleFavorite(track.id);
                  ref
                      .read(playbackProvider.notifier)
                      .syncQueueFromLibrary(
                        ref.read(libraryProvider).tracks,
                      );
                },
                onLookup: () {
                  unawaited(showCandidateLookupDialog(context, ref, track));
                },
                onMore: () => _showTrackQuickMenu(track),
              );
            },
          ),
        ),
      ];
    }

    if (libState.browseTab == LibraryBrowseTab.albums) {
      return [
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: hPad),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 210,
              mainAxisSpacing: 14,
              crossAxisSpacing: 14,
              mainAxisExtent: 224,
            ),
            itemCount: albums.length,
            itemBuilder: (context, index) {
              final album = albums[index];
              return PrismCard(
                corner: AppCorner.lg,
                padding: const EdgeInsets.all(12),
                onPressed: () {
                  setState(() => _selectedAlbumId = album.id);
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: LayoutBuilder(
                        builder: (context, artConstraints) {
                          return TrackArtworkBox(
                            seedColor: album.seedColor,
                            artworkPath: album.artworkCachePath,
                            size: math.min(132.0, artConstraints.maxWidth),
                            corner: AppCorner.md,
                            glyph: AppGlyphs.album,
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      album.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.subheadline.of(
                        context,
                        emphasized: true,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${album.artist} · ${album.trackCount} 首',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.caption1.of(
                        context,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ];
    }

    if (libState.browseTab == LibraryBrowseTab.artists) {
      return [
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: hPad),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 270,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              mainAxisExtent: 82,
            ),
            itemCount: artists.length,
            itemBuilder: (context, index) {
              final artist = artists[index];
              return PrismCard(
                corner: AppCorner.lg,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                onPressed: () {
                  setState(() => _selectedArtistName = artist.name);
                },
                child: Row(
                  children: [
                    TrackArtworkBox(
                      seedColor: artist.seedColor,
                      artworkPath: artist.tracks.firstOrNull?.artworkCachePath,
                      size: 46,
                      corner: AppCorner.md,
                      glyph: AppGlyphs.artist,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            artist.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyle.subheadline.of(
                              context,
                              emphasized: true,
                            ),
                          ),
                          Text(
                            '${artist.albumCount} 张专辑 · ${artist.trackCount} 首曲目',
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
                    GlyphIcon(
                      AppGlyphs.chevronRight,
                      size: 16,
                      color: cs.onSurfaceVariant,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ];
    }

    if (libState.browseTab == LibraryBrowseTab.genres) {
      return [
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: hPad),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 250,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              mainAxisExtent: 76,
            ),
            itemCount: genres.length,
            itemBuilder: (context, index) {
              final genre = genres[index];
              return PrismCard(
                corner: AppCorner.lg,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                onPressed: () {
                  setState(() => _selectedGenreName = genre.name);
                },
                child: Row(
                  children: [
                    SuperellipseBox(
                      color: genre.seedColor.withValues(alpha: 0.16),
                      corner: AppCorner.sm,
                      padding: const EdgeInsets.all(10),
                      child: GlyphIcon(
                        AppGlyphs.sparkles,
                        size: 18,
                        color: genre.seedColor,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            genre.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyle.subheadline.of(
                              context,
                              emphasized: true,
                            ),
                          ),
                          Text(
                            '${genre.trackCount} 首曲目',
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
              );
            },
          ),
        ),
      ];
    }

    // Folders tab — consistent borderless hairline rows
    final isDark = cs.brightness == Brightness.dark;
    final rowHairline = (isDark ? Colors.white : Colors.black).withValues(
      alpha: 0.05,
    );
    return [
      SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: hPad),
        sliver: SliverList.builder(
          itemCount: folders.length,
          itemBuilder: (context, index) {
            final folder = folders[index];
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                PressSurface(
                  shape: AppShape.sm,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                  onPressed: () {
                    setState(() => _selectedFolderPath = folder.path);
                  },
                  child: Row(
                    children: [
                      SuperellipseBox(
                        color: cs.segmentTrackSurface,
                        corner: AppCorner.sm,
                        padding: const EdgeInsets.all(8),
                        child: GlyphIcon(
                          AppGlyphs.folder,
                          size: 17,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              folder.folderName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyle.subheadline.of(
                                context,
                                emphasized: true,
                              ),
                            ),
                            Text(
                              folder.path,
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
                      const SizedBox(width: 8),
                      Text(
                        '${folder.trackCount} 首',
                        style: AppTextStyle.caption1
                            .of(context, color: cs.onSurfaceVariant)
                            .copyWith(
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                      ),
                      const SizedBox(width: 6),
                      GlyphIcon(
                        AppGlyphs.chevronRight,
                        size: 16,
                        color: cs.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: 1,
                  width: double.infinity,
                  child: ColoredBox(color: rowHairline),
                ),
              ],
            );
          },
        ),
      ),
    ];
  }
}

class _TrackListRow extends StatefulWidget {
  const _TrackListRow({
    required this.track,
    required this.isPlayingTrack,
    required this.isCurrentlyPlayingAudio,
    required this.onTap,
    required this.onToggleFavorite,
    required this.onLookup,
    required this.onMore,
  });

  final TrackModel track;
  final bool isPlayingTrack;
  final bool isCurrentlyPlayingAudio;
  final VoidCallback onTap;
  final VoidCallback onToggleFavorite;
  final VoidCallback onLookup;
  final VoidCallback onMore;

  @override
  State<_TrackListRow> createState() => _TrackListRowState();
}

class _TrackListRowState extends State<_TrackListRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = cs.brightness == Brightness.dark;
    final track = widget.track;

    final Color rowBg = _hovered
        ? (isDark ? Colors.white : Colors.black).withValues(
            alpha: isDark ? 0.055 : 0.04,
          )
        : (widget.isPlayingTrack
              ? (isDark ? Colors.white : Colors.black).withValues(
                  alpha: isDark ? 0.03 : 0.025,
                )
              : const Color(0x00000000));

    final hairlineColor = (isDark ? Colors.white : Colors.black).withValues(
      alpha: 0.05,
    );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onLongPress: widget.onMore,
        onSecondaryTap: widget.onMore,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOutCubic,
              decoration: ShapeDecoration(
                color: rowBg,
                shape: AppShape.sm,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isWideRow = constraints.maxWidth >= 560;
                  final showHeart = track.isFavorite || _hovered;
                  final showHoverActions = _hovered || !isWideRow;

                  return Row(
                    children: [
                      if (widget.isPlayingTrack) ...[
                        DecoratedBox(
                          decoration: ShapeDecoration(
                            color: cs.primary,
                            shape: AppShape.full,
                          ),
                          child: const SizedBox(width: 3, height: 16),
                        ),
                        const SizedBox(width: 8),
                      ],
                      TrackArtworkBox(
                        seedColor: track.seedColor,
                        artworkPath: track.artworkCachePath,
                        size: 38,
                        corner: AppCorner.sm,
                        glassRim: true,
                        isActive: widget.isCurrentlyPlayingAudio,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              track.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyle.subheadline.of(
                                context,
                                emphasized: true,
                                color: cs.onSurface,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              isWideRow
                                  ? '${track.artist} · ${track.album}'
                                  : '${track.artist} · ${track.format}',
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
                      if (isWideRow) ...[
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 136,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: StatusChip(
                              label: track.formatBadge,
                              tone: StatusChipTone.neutral,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 8),
                      SizedBox(
                        width: isWideRow ? 56 : 42,
                        child: Text(
                          track.formattedDuration,
                          textAlign: TextAlign.right,
                          maxLines: 1,
                          style: AppTextStyle.caption2
                              .of(context, color: cs.onSurfaceVariant)
                              .copyWith(
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (isWideRow)
                        SizedBox(
                          width: 96,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              IgnorePointer(
                                ignoring: !showHeart,
                                child: AnimatedOpacity(
                                  opacity: showHeart ? 1.0 : 0.0,
                                  duration: const Duration(milliseconds: 140),
                                  child: PrismIconButton(
                                    glyph: AppGlyphs.heart,
                                    tooltip: track.isFavorite ? '取消收藏' : '加入收藏',
                                    ghost: true,
                                    active: track.isFavorite,
                                    activeForegroundColor: cs.destructive,
                                    size: 28,
                                    onPressed: widget.onToggleFavorite,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              IgnorePointer(
                                ignoring: !showHoverActions,
                                child: AnimatedOpacity(
                                  opacity: showHoverActions ? 1.0 : 0.0,
                                  duration: const Duration(milliseconds: 140),
                                  child: PrismIconButton(
                                    glyph: AppGlyphs.sparkles,
                                    tooltip: '匹配歌词/封面与双语注入',
                                    ghost: true,
                                    size: 28,
                                    onPressed: widget.onLookup,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              IgnorePointer(
                                ignoring: !showHoverActions,
                                child: AnimatedOpacity(
                                  opacity: showHoverActions ? 1.0 : 0.0,
                                  duration: const Duration(milliseconds: 140),
                                  child: PrismIconButton(
                                    glyph: AppGlyphs.plus,
                                    tooltip: '添加到歌单或队列',
                                    ghost: true,
                                    size: 28,
                                    onPressed: widget.onMore,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (track.isFavorite) ...[
                              PrismIconButton(
                                glyph: AppGlyphs.heart,
                                tooltip: '取消收藏',
                                ghost: true,
                                active: true,
                                activeForegroundColor: cs.destructive,
                                size: 32,
                                onPressed: widget.onToggleFavorite,
                              ),
                              const SizedBox(width: 4),
                            ],
                            PrismIconButton(
                              glyph: AppGlyphs.plus,
                              tooltip: '添加到歌单或队列',
                              ghost: true,
                              size: 34,
                              onPressed: widget.onMore,
                            ),
                          ],
                        ),
                    ],
                  );
                },
              ),
            ),
            SizedBox(
              height: 1,
              width: double.infinity,
              child: ColoredBox(color: hairlineColor),
            ),
          ],
        ),
      ),
    );
  }
}
