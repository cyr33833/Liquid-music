import 'package:flutter/material.dart'
    show Colors, InputDecoration, Switch, TextField, Theme;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/library_views.dart';
import '../models/track.dart';
import '../providers/library_provider.dart';
import '../providers/playback_provider.dart';
import '../ui/ui.dart';

/// Multi-dimensional library explorer (`docs/FEATURE_SPEC.md`):
/// Supports full-text search, sorting, and browsing by Songs, Albums, Artists,
/// Genres, Folders, Favorites, and Recently Played.
class LibraryExplorerSection extends ConsumerStatefulWidget {
  const LibraryExplorerSection({super.key});

  @override
  ConsumerState<LibraryExplorerSection> createState() =>
      _LibraryExplorerSectionState();
}

class _LibraryExplorerSectionState
    extends ConsumerState<LibraryExplorerSection> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final libState = ref.watch(libraryProvider);
    final libNotifier = ref.read(libraryProvider.notifier);
    final playbackState = ref.watch(playbackProvider);
    final playbackNotifier = ref.read(playbackProvider.notifier);
    final colorScheme = Theme.of(context).colorScheme;

    return PrismSection(
      title: '多维曲库浏览与全文检索 (Songs / Albums / Artists / Folders)',
      trailing: ConnectedSegmentBar<TrackSortOption>(
        values: TrackSortOption.values,
        selected: libState.sortOption,
        labelBuilder: (opt) => opt.label,
        onChanged: libNotifier.setSortOption,
      ),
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
                      controller: _searchController,
                      autocorrect: false,
                      onChanged: libNotifier.setSearchQuery,
                      style: AppTextStyle.subheadline.of(context),
                      decoration: const InputDecoration(
                        hintText: '全文检索歌名、歌手、专辑、流派、文件夹或双语歌词...',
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
                  if (libState.searchQuery.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    PrismIconButton(
                      glyph: AppGlyphs.close,
                      tooltip: '清空检索',
                      size: 36,
                      onPressed: () {
                        _searchController.clear();
                        libNotifier.setSearchQuery('');
                      },
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              ConnectedSegmentBar<LibraryBrowseTab>(
                values: LibraryBrowseTab.values,
                selected: libState.browseTab,
                labelBuilder: (tab) => tab.label,
                onChanged: libNotifier.setBrowseTab,
              ),
            ],
          ),
        ),
        ..._buildActiveTabRows(
          context,
          libState: libState,
          libNotifier: libNotifier,
          playbackState: playbackState,
          playbackNotifier: playbackNotifier,
          colorScheme: colorScheme,
        ),
      ],
    );
  }

  List<Widget> _buildActiveTabRows(
    BuildContext context, {
    required LibraryState libState,
    required LibraryNotifier libNotifier,
    required PlaybackState playbackState,
    required PlaybackNotifier playbackNotifier,
    required dynamic colorScheme,
  }) {
    switch (libState.browseTab) {
      case LibraryBrowseTab.songs:
        final tracks = libState.filteredTracks;
        return _buildTrackRows(
          context,
          tracks: tracks,
          libNotifier: libNotifier,
          playbackState: playbackState,
          playbackNotifier: playbackNotifier,
          colorScheme: colorScheme,
        );

      case LibraryBrowseTab.favorites:
        final favs = libState.favoriteTracks;
        if (favs.isEmpty) {
          return [_emptyRow(context, '暂无收藏曲目，点击曲目右侧红心即可加入收藏')];
        }
        return _buildTrackRows(
          context,
          tracks: favs,
          libNotifier: libNotifier,
          playbackState: playbackState,
          playbackNotifier: playbackNotifier,
          colorScheme: colorScheme,
        );

      case LibraryBrowseTab.recent:
        final recents = libState.recentlyPlayedTracks;
        if (recents.isEmpty) {
          return [_emptyRow(context, '暂无最近播放记录')];
        }
        return _buildTrackRows(
          context,
          tracks: recents,
          libNotifier: libNotifier,
          playbackState: playbackState,
          playbackNotifier: playbackNotifier,
          colorScheme: colorScheme,
        );

      case LibraryBrowseTab.albums:
        final albums = libNotifier.albums;
        return [
          for (final album in albums.take(15))
            PrismListRow(
              leading: _ColorBadgeBox(
                color: album.seedColor,
                glyph: AppGlyphs.album,
              ),
              title: album.title,
              subtitle:
                  '${album.artist} · ${album.trackCount} 首曲目${album.year != null ? ' · ${album.year}' : ''}',
              trailing: PrismButton(
                label: '播放专辑',
                glyph: AppGlyphs.play,
                onPressed: () {
                  if (album.tracks.isNotEmpty) {
                    playbackNotifier.playTrack(
                      album.tracks.first,
                      newQueue: album.tracks,
                    );
                  }
                },
              ),
              onPressed: () {
                if (album.tracks.isNotEmpty) {
                  playbackNotifier.playTrack(
                    album.tracks.first,
                    newQueue: album.tracks,
                  );
                }
              },
            ),
        ];

      case LibraryBrowseTab.artists:
        final artists = libNotifier.artists;
        return [
          for (final artist in artists.take(15))
            PrismListRow(
              leading: _ColorBadgeBox(
                color: artist.seedColor,
                glyph: AppGlyphs.artist,
              ),
              title: artist.name,
              subtitle: '${artist.albumCount} 张专辑 · ${artist.trackCount} 首曲目',
              trailing: PrismButton(
                label: '播放歌手',
                glyph: AppGlyphs.play,
                onPressed: () {
                  if (artist.tracks.isNotEmpty) {
                    playbackNotifier.playTrack(
                      artist.tracks.first,
                      newQueue: artist.tracks,
                    );
                  }
                },
              ),
              onPressed: () {
                if (artist.tracks.isNotEmpty) {
                  playbackNotifier.playTrack(
                    artist.tracks.first,
                    newQueue: artist.tracks,
                  );
                }
              },
            ),
        ];

      case LibraryBrowseTab.genres:
        final genres = libNotifier.genres;
        return [
          for (final genre in genres)
            PrismListRow(
              leading: _ColorBadgeBox(
                color: genre.seedColor,
                glyph: AppGlyphs.sparkles,
              ),
              title: genre.name,
              subtitle: '共 ${genre.trackCount} 首曲目',
              trailing: StatusChip(
                label: '${genre.trackCount} 首',
                tone: StatusChipTone.primary,
              ),
              onPressed: () {
                if (genre.tracks.isNotEmpty) {
                  playbackNotifier.playTrack(
                    genre.tracks.first,
                    newQueue: genre.tracks,
                  );
                }
              },
            ),
        ];

      case LibraryBrowseTab.folders:
        final folders = libNotifier.folders;
        return [
          for (final folder in folders)
            PrismListRow(
              leading: const GlyphIcon(AppGlyphs.folder, size: 18),
              title: folder.folderName,
              subtitle: '${folder.path} · ${folder.trackCount} 首曲目',
              trailing: PrismButton(
                label: '播放目录',
                glyph: AppGlyphs.play,
                onPressed: () {
                  if (folder.tracks.isNotEmpty) {
                    playbackNotifier.playTrack(
                      folder.tracks.first,
                      newQueue: folder.tracks,
                    );
                  }
                },
              ),
              onPressed: () {
                if (folder.tracks.isNotEmpty) {
                  playbackNotifier.playTrack(
                    folder.tracks.first,
                    newQueue: folder.tracks,
                  );
                }
              },
            ),
        ];
    }
  }

  List<Widget> _buildTrackRows(
    BuildContext context, {
    required List<TrackModel> tracks,
    required LibraryNotifier libNotifier,
    required PlaybackState playbackState,
    required PlaybackNotifier playbackNotifier,
    required dynamic colorScheme,
  }) {
    if (tracks.isEmpty) {
      return [_emptyRow(context, '未找到匹配的曲目')];
    }
    return [
      for (final track in tracks.take(16))
        PrismListRow(
          leading: _ColorBadgeBox(
            color: track.seedColor,
            glyph: playbackState.currentTrack?.id == track.id
                ? AppGlyphs.equalizer
                : AppGlyphs.musicNote,
          ),
          title: track.title,
          subtitle:
              '${track.artist} · ${track.album} (${track.formattedDuration})',
          isSelected: playbackState.currentTrack?.id == track.id,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 110),
                child: StatusChip(
                  label: track.formatBadge,
                  tone: track.isLossless
                      ? StatusChipTone.primary
                      : StatusChipTone.neutral,
                ),
              ),
              const SizedBox(width: 6),
              PrismIconButton(
                glyph: AppGlyphs.heart,
                tooltip: track.isFavorite ? '取消收藏' : '加入收藏',
                filled: track.isFavorite,
                size: 32,
                onPressed: () => libNotifier.toggleFavorite(track.id),
              ),
              const SizedBox(width: 4),
              PrismIconButton(
                glyph: AppGlyphs.playlists,
                tooltip: '下一首播放',
                size: 32,
                onPressed: () => playbackNotifier.insertPlayNext(track),
              ),
            ],
          ),
          onPressed: () => playbackNotifier.playTrack(
            track,
            newQueue: tracks,
          ),
        ),
    ];
  }

  Widget _emptyRow(BuildContext context, String message) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Text(
          message,
          style: AppTextStyle.subheadline.of(
            context,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// Playlists CRUD, Queue Drag-and-Drop Reordering, Gapless Playback, Crossfade,
/// and Sleep Timer panel (`docs/FEATURE_SPEC.md`).
class PlaylistsAndQueueSection extends ConsumerStatefulWidget {
  const PlaylistsAndQueueSection({super.key});

  @override
  ConsumerState<PlaylistsAndQueueSection> createState() =>
      _PlaylistsAndQueueSectionState();
}

class _PlaylistsAndQueueSectionState
    extends ConsumerState<PlaylistsAndQueueSection> {
  final TextEditingController _playlistNameController = TextEditingController();

  @override
  void dispose() {
    _playlistNameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final libState = ref.watch(libraryProvider);
    final libNotifier = ref.read(libraryProvider.notifier);
    final playbackState = ref.watch(playbackProvider);
    final playbackNotifier = ref.read(playbackProvider.notifier);
    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PrismSection(
          title: '播放队列排序、无缝播放与睡眠定时器 (Queue & Gapless Controls)',
          trailing: StatusChip(
            label: '队列 ${playbackState.queue.length} 首',
            tone: StatusChipTone.primary,
          ),
          children: [
            PrismListRow(
              leading: GlyphIcon(
                AppGlyphs.sparkles,
                size: 18,
                color: colorScheme.primary,
              ),
              title: '无缝播放 (Gapless Playback)',
              subtitle: '预加载下一首音频缓冲，消除专辑曲目衔接空白',
              trailing: Switch(
                value: playbackState.gaplessEnabled,
                onChanged: playbackNotifier.setGaplessEnabled,
              ),
              onPressed: () => playbackNotifier.setGaplessEnabled(
                !playbackState.gaplessEnabled,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Text(
                    '交叉淡入淡出 (Crossfade): ${playbackState.crossfadeSeconds}s',
                    style: AppTextStyle.subheadline.of(context),
                  ),
                  ConnectedSegmentBar<int>(
                    values: const [0, 3, 6, 12],
                    selected: playbackState.crossfadeSeconds,
                    labelBuilder: (sec) => sec == 0 ? '关闭' : '${sec}s',
                    onChanged: playbackNotifier.setCrossfadeSeconds,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Text(
                    playbackState.sleepStopAfterCurrentTrack
                        ? '睡眠定时器: 播完当前曲目后暂停'
                        : (playbackState.sleepTimerRemainingSeconds != null
                              ? '睡眠定时器: 剩余 ${playbackState.sleepTimerRemainingSeconds! ~/ 60} 分钟'
                              : '睡眠定时器: 未开启'),
                    style: AppTextStyle.subheadline.of(context),
                  ),
                  ConnectedSegmentBar<int>(
                    values: const [0, 15, 30, 60, -1],
                    selected: playbackState.sleepStopAfterCurrentTrack
                        ? -1
                        : (playbackState.sleepTimerRemainingSeconds != null
                              ? playbackState.sleepTimerRemainingSeconds! ~/ 60
                              : 0),
                    labelBuilder: (val) => switch (val) {
                      0 => '关闭',
                      -1 => '播完本曲',
                      _ => '$val分',
                    },
                    onChanged: (val) {
                      if (val == 0) {
                        playbackNotifier.cancelSleepTimer();
                      } else if (val == -1) {
                        playbackNotifier.setSleepTimerMinutes(
                          null,
                          stopAfterCurrent: true,
                        );
                      } else {
                        playbackNotifier.setSleepTimerMinutes(val);
                      }
                    },
                  ),
                ],
              ),
            ),
            for (
              var idx = 0;
              idx < playbackState.queue.length && idx < 10;
              idx++
            )
              _buildQueueRow(
                context,
                track: playbackState.queue[idx],
                index: idx,
                totalCount: playbackState.queue.length,
                isCurrent: idx == playbackState.currentIndex,
                playbackNotifier: playbackNotifier,
              ),
          ],
        ),
        const SizedBox(height: 20),
        PrismSection(
          title: '自建歌单管理 (Custom Playlists)',
          trailing: StatusChip(
            label: '${libState.playlists.length} 个歌单',
            tone: StatusChipTone.primary,
          ),
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _playlistNameController,
                      style: AppTextStyle.subheadline.of(context),
                      decoration: const InputDecoration(
                        hintText: '输入新歌单名称...',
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
                    label: '新建歌单',
                    glyph: AppGlyphs.playlists,
                    filled: true,
                    onPressed: () {
                      final name = _playlistNameController.text.trim();
                      if (name.isEmpty) return;
                      final pl = libNotifier.createPlaylist(name);
                      if (playbackState.currentTrack != null) {
                        libNotifier.addTrackToPlaylist(
                          pl.id,
                          playbackState.currentTrack!.id,
                        );
                      }
                      _playlistNameController.clear();
                    },
                  ),
                ],
              ),
            ),
            for (final pl in libState.playlists)
              PrismListRow(
                leading: const GlyphIcon(AppGlyphs.playlists, size: 18),
                title: pl.name,
                subtitle:
                    '${pl.trackIds.length} 首曲目${pl.description.isNotEmpty ? ' · ${pl.description}' : ''}',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (playbackState.currentTrack != null)
                      PrismButton(
                        label: '加入当前曲目',
                        onPressed: () => libNotifier.addTrackToPlaylist(
                          pl.id,
                          playbackState.currentTrack!.id,
                        ),
                      ),
                    const SizedBox(width: 8),
                    PrismButton(
                      label: '播放',
                      glyph: AppGlyphs.play,
                      filled: true,
                      onPressed: () {
                        final tracks = libNotifier.getPlaylistTracks(pl.id);
                        if (tracks.isNotEmpty) {
                          playbackNotifier.playTrack(
                            tracks.first,
                            newQueue: tracks,
                          );
                        }
                      },
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildQueueRow(
    BuildContext context, {
    required TrackModel track,
    required int index,
    required int totalCount,
    required bool isCurrent,
    required PlaybackNotifier playbackNotifier,
  }) {
    return PrismListRow(
      leading: _ColorBadgeBox(
        color: track.seedColor,
        glyph: isCurrent ? AppGlyphs.equalizer : AppGlyphs.musicNote,
      ),
      title: '${index + 1}. ${track.title}',
      subtitle: '${track.artist} · ${track.formatBadge}',
      isSelected: isCurrent,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (index > 0)
            PrismButton(
              label: '上移',
              onPressed: () => playbackNotifier.reorderQueue(index, index - 1),
            ),
          if (index + 1 < totalCount) ...[
            const SizedBox(width: 4),
            PrismButton(
              label: '下移',
              onPressed: () => playbackNotifier.reorderQueue(index, index + 2),
            ),
          ],
          if (totalCount > 1) ...[
            const SizedBox(width: 4),
            PrismIconButton(
              glyph: AppGlyphs.close,
              tooltip: '从队列移除',
              size: 30,
              onPressed: () => playbackNotifier.removeFromQueueAt(index),
            ),
          ],
        ],
      ),
      onPressed: () => playbackNotifier.playTrack(track),
    );
  }
}

/// Listening statistics and audiophile library recap (`docs/FEATURE_SPEC.md`).
class ListeningStatsSection extends ConsumerWidget {
  const ListeningStatsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(libraryProvider);
    final stats = ref.read(libraryProvider.notifier).statsSummary;
    final playbackNotifier = ref.read(playbackProvider.notifier);

    final losslessPercent = (stats.losslessRatio * 100).toStringAsFixed(0);

    return PrismSection(
      title: '听歌统计与无损曲库画像 (Listening Stats & Recap)',
      trailing: StatusChip(
        label: '无损占比 $losslessPercent%',
        glyph: AppGlyphs.sparkles,
        tone: StatusChipTone.success,
      ),
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _StatMetricCard(
                label: '累计播放次数',
                value: '${stats.totalPlays} 次',
                glyph: AppGlyphs.play,
              ),
              _StatMetricCard(
                label: '累计听歌时长',
                value: stats.formattedListeningDuration,
                glyph: AppGlyphs.stats,
              ),
              _StatMetricCard(
                label: '曲库总规模',
                value: '${stats.totalTracks} 首 (无损 ${stats.losslessTracks} 首)',
                glyph: AppGlyphs.album,
              ),
            ],
          ),
        ),
        for (var i = 0; i < stats.topTracks.length && i < 5; i++)
          PrismListRow(
            leading: _ColorBadgeBox(
              color: stats.topTracks[i].seedColor,
              glyph: AppGlyphs.stats,
            ),
            title: 'Top ${i + 1} · ${stats.topTracks[i].title}',
            subtitle:
                '${stats.topTracks[i].artist} · ${stats.topTracks[i].album}',
            trailing: StatusChip(
              label: '${stats.topTracks[i].playCount} 次播放',
              tone: i == 0 ? StatusChipTone.primary : StatusChipTone.neutral,
            ),
            onPressed: () => playbackNotifier.playTrack(stats.topTracks[i]),
          ),
      ],
    );
  }
}

class _StatMetricCard extends StatelessWidget {
  const _StatMetricCard({
    required this.label,
    required this.value,
    required this.glyph,
  });

  final String label;
  final String value;
  final Glyph glyph;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return PrismCard(
      corner: AppCorner.lg,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GlyphIcon(
            glyph,
            size: 20,
            color: colorScheme.primary,
            fill: 1.0,
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: AppTextStyle.caption1.of(
                  context,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: AppTextStyle.headline.of(
                  context,
                  emphasized: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ColorBadgeBox extends StatelessWidget {
  const _ColorBadgeBox({
    required this.color,
    required this.glyph,
  });

  final Color color;
  final Glyph glyph;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 22,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: color,
          shape: AppShape.xs,
        ),
        child: Center(
          child: GlyphIcon(
            glyph,
            size: 13,
            color: Colors.white,
            fill: 1.0,
          ),
        ),
      ),
    );
  }
}
