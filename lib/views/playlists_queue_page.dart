import 'dart:async';

import 'package:flutter/material.dart'
    show
        ColorScheme,
        DialogRoute,
        InputDecoration,
        Material,
        MaterialType,
        Switch,
        TextField,
        Theme;
import 'package:flutter/widgets.dart' hide RepeatMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/library_views.dart';
import '../models/track.dart';
import '../providers/feedback_provider.dart';
import '../providers/library_provider.dart';
import '../providers/playback_provider.dart';
import '../providers/theme_provider.dart';
import '../ui/ui.dart';

/// Dedicated Playback Queue, Gapless/Crossfade/Sleep-Timer Engine Controls,
/// and Custom Playlist CRUD Page following FlClash Bento aesthetics.
class PlaylistsAndQueuePage extends ConsumerStatefulWidget {
  const PlaylistsAndQueuePage({super.key});

  @override
  ConsumerState<PlaylistsAndQueuePage> createState() =>
      _PlaylistsAndQueuePageState();
}

class _PlaylistsAndQueuePageState
    extends ConsumerState<PlaylistsAndQueuePage> {
  late final TextEditingController _playlistNameController;
  String? _expandedPlaylistId;

  @override
  void initState() {
    super.initState();
    _playlistNameController = TextEditingController();
  }

  @override
  void dispose() {
    _playlistNameController.dispose();
    super.dispose();
  }

  String _formatCountdown(int seconds) {
    final mins = seconds ~/ 60;
    final secs = seconds % 60;
    return '${mins.toString().padLeft(2, '0')}:'
        '${secs.toString().padLeft(2, '0')}';
  }

  Future<void> _showRenamePlaylistDialog(PlaylistModel playlist) async {
    final controller = TextEditingController(text: playlist.name);
    await Navigator.of(context).push(
      DialogRoute<void>(
        context: context,
        barrierDismissible: true,
        barrierColor: Theme.of(context).colorScheme.modalScrim,
        builder: (dialogContext) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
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
                          padding: const EdgeInsets.all(18),
                          child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '重命名歌单',
                              style: AppTextStyle.headline.of(
                                elevatedContext,
                                emphasized: true,
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: controller,
                              style: AppTextStyle.subheadline.of(
                                elevatedContext,
                              ),
                              decoration: InputDecoration(
                                hintText: '输入新的歌单名称',
                                isDense: true,
                                filled: true,
                                fillColor: SurfaceLevel.inset.colorOf(cs),
                                border: AppShape.input,
                                enabledBorder: AppShape.input,
                                focusedBorder: AppShape.input,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                PrismButton(
                                  label: '取消',
                                  onPressed: () =>
                                      Navigator.of(dialogContext).pop(),
                                ),
                                const SizedBox(width: 8),
                                PrismButton(
                                  label: '保存',
                                  filled: true,
                                  onPressed: () {
                                    final nextName = controller.text.trim();
                                    if (nextName.isNotEmpty) {
                                      ref
                                          .read(libraryProvider.notifier)
                                          .renamePlaylist(
                                            playlist.id,
                                            nextName,
                                          );
                                      ref
                                          .read(appFeedbackProvider.notifier)
                                          .show('已重命名歌单为「$nextName」');
                                    }
                                    Navigator.of(dialogContext).pop();
                                  },
                                ),
                              ],
                            ),
                          ],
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
    controller.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final libState = ref.watch(libraryProvider);
    final libNotifier = ref.read(libraryProvider.notifier);
    final playbackState = ref.watch(playbackProvider);
    final playbackNotifier = ref.read(playbackProvider.notifier);
    final uiNotifier = ref.read(appUiProvider.notifier);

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
              Text(
                '播放队列与自建歌单',
                style: AppTextStyle.headline.of(context, emphasized: true),
              ),
              const SizedBox(height: 2),
              Text(
                '管理无缝播放、淡入淡出、实时倒计时睡眠定时、当前播放队列与本地持久歌单',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.caption1.of(
                  context,
                  color: cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 18),

              // Top Bento Row: Engine Modes & Live Sleep Timer
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 760;
                  final engineCard = _buildEngineCard(
                    context,
                    cs: cs,
                    playbackState: playbackState,
                    playbackNotifier: playbackNotifier,
                  );
                  final timerCard = _buildSleepTimerCard(
                    context,
                    cs: cs,
                    playbackState: playbackState,
                    playbackNotifier: playbackNotifier,
                  );
                  if (wide) {
                    return IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(flex: 6, child: engineCard),
                          const SizedBox(width: 14),
                          Expanded(flex: 5, child: timerCard),
                        ],
                      ),
                    );
                  }
                  return Column(
                    children: [
                      engineCard,
                      const SizedBox(height: 14),
                      timerCard,
                    ],
                  );
                },
              ),
              const SizedBox(height: 18),

              // Active Playback Queue Card
              PrismSection(
                title: '当前播放队列 (${playbackState.queue.length})',
                trailing: Wrap(
                  spacing: 8,
                  children: [
                    if (playbackState.queue.length > 1)
                      PrismButton(
                        label: '清空待播',
                        glyph: AppGlyphs.trash,
                        onPressed: () {
                          playbackNotifier.clearUpcomingQueue();
                          ref
                              .read(appFeedbackProvider.notifier)
                              .show('已清空当前曲目之外的待播队列');
                        },
                      ),
                    if (libState.tracks.isNotEmpty)
                      PrismButton(
                        label: '导入全部曲库',
                        glyph: AppGlyphs.musicNote,
                        onPressed: () {
                          final first = libState.tracks.first;
                          unawaited(
                            playbackNotifier.playTrack(
                              first,
                              newQueue: libState.tracks,
                            ),
                          );
                          uiNotifier.setCustomSeedColor(first.seedColor);
                        },
                      ),
                  ],
                ),
                children: [
                  if (playbackState.queue.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Center(
                        child: Text(
                          '播放队列为空，在曲库点击任意歌曲即可加入播放',
                          style: AppTextStyle.subheadline.of(
                            context,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    )
                  else
                    for (var i = 0; i < playbackState.queue.length; i++)
                      _buildQueueRow(
                        context,
                        cs: cs,
                        index: i,
                        total: playbackState.queue.length,
                        track: playbackState.queue[i],
                        isCurrent: i == playbackState.currentIndex,
                        isPlaying:
                            i == playbackState.currentIndex &&
                            playbackState.isPlaying,
                        onPlay: () {
                          final target = playbackState.queue[i];
                          unawaited(playbackNotifier.playTrack(target));
                          uiNotifier.setCustomSeedColor(target.seedColor);
                        },
                        onMoveUp: i > 0
                            ? () => playbackNotifier.reorderQueue(i, i - 1)
                            : null,
                        onRemove: () => playbackNotifier.removeFromQueueAt(i),
                      ),
                ],
              ),
              const SizedBox(height: 18),

              // Custom Playlists Section
              PrismSection(
                title: '我的自建歌单 (${libState.playlists.length})',
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: 260,
                          child: TextField(
                            key: const ValueKey('playlist_name_input'),
                            controller: _playlistNameController,
                            style: AppTextStyle.subheadline.of(context),
                            decoration: InputDecoration(
                              hintText: '输入新歌单名称（例如：深夜 Hi-Fi）',
                              isDense: true,
                              filled: true,
                              fillColor: SurfaceLevel.inset.colorOf(cs),
                              border: AppShape.input,
                              enabledBorder: AppShape.input,
                              focusedBorder: AppShape.input,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                            ),
                          ),
                        ),
                        PrismButton(
                          key: const ValueKey('create_playlist_btn'),
                          label: '新建歌单',
                          glyph: AppGlyphs.plus,
                          filled: true,
                          onPressed: () {
                            final name = _playlistNameController.text.trim();
                            if (name.isEmpty) return;
                            final pl = libNotifier.createPlaylist(name);
                            final active = playbackState.currentTrack;
                            if (active != null) {
                              libNotifier.addTrackToPlaylist(pl.id, active.id);
                            }
                            _playlistNameController.clear();
                            setState(() => _expandedPlaylistId = pl.id);
                            ref
                                .read(appFeedbackProvider.notifier)
                                .show('已创建歌单「${pl.name}」');
                          },
                        ),
                      ],
                    ),
                  ),
                  if (libState.playlists.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Center(
                        child: Text(
                          '尚未创建自建歌单，新建后可从曲库任意曲目加入收藏歌单',
                          style: AppTextStyle.subheadline.of(
                            context,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    )
                  else
                    for (final playlist in libState.playlists)
                      _buildPlaylistBlock(
                        context,
                        cs: cs,
                        playlist: playlist,
                        tracks: libNotifier.getPlaylistTracks(playlist.id),
                        expanded: _expandedPlaylistId == playlist.id,
                        onToggleExpand: () {
                          setState(() {
                            _expandedPlaylistId =
                                _expandedPlaylistId == playlist.id
                                ? null
                                : playlist.id;
                          });
                        },
                        onPlayAll: () {
                          final list = libNotifier.getPlaylistTracks(
                            playlist.id,
                          );
                          if (list.isNotEmpty) {
                            unawaited(
                              playbackNotifier.playTrack(
                                list.first,
                                newQueue: list,
                              ),
                            );
                            uiNotifier.setCustomSeedColor(list.first.seedColor);
                          }
                        },
                        onRename: () => _showRenamePlaylistDialog(playlist),
                        onDelete: () {
                          libNotifier.deletePlaylist(playlist.id);
                          ref
                              .read(appFeedbackProvider.notifier)
                              .show('已删除歌单「${playlist.name}」');
                        },
                        onRemoveTrack: (trackId) {
                          libNotifier.removeTrackFromPlaylist(
                            playlist.id,
                            trackId,
                          );
                        },
                        onPlayTrack: (list, track) {
                          unawaited(
                            playbackNotifier.playTrack(track, newQueue: list),
                          );
                          uiNotifier.setCustomSeedColor(track.seedColor);
                        },
                      ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEngineCard(
    BuildContext context, {
    required ColorScheme cs,
    required PlaybackState playbackState,
    required PlaybackNotifier playbackNotifier,
  }) {
    return PrismCard(
      corner: AppCorner.xl,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '播放引擎策略',
            style: AppTextStyle.subheadline.of(context, emphasized: true),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              PrismButton(
                label: playbackState.repeatMode.label,
                glyph: AppGlyphs.repeat,
                filled: playbackState.repeatMode != RepeatMode.off,
                onPressed: playbackNotifier.cycleRepeatMode,
              ),
              PrismButton(
                label: playbackState.isShuffle ? '随机播放: 开' : '随机播放: 关',
                glyph: AppGlyphs.shuffle,
                filled: playbackState.isShuffle,
                onPressed: playbackNotifier.toggleShuffle,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '无缝衔接播放 (Gapless)',
                      style: AppTextStyle.subheadline.of(context),
                    ),
                    Text(
                      '专辑曲目之间消除静默停顿',
                      style: AppTextStyle.caption2.of(
                        context,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: playbackState.gaplessEnabled,
                onChanged: playbackNotifier.setGaplessEnabled,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '切歌音量淡入淡出 (${playbackState.crossfadeSeconds}s)',
            style: AppTextStyle.caption1.of(
              context,
              color: cs.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          ConnectedSegmentBar<int>(
            values: const [0, 2, 4, 6],
            selected: playbackState.crossfadeSeconds,
            labelBuilder: (sec) => sec == 0 ? '关闭' : '${sec}s',
            onChanged: playbackNotifier.setCrossfadeSeconds,
          ),
        ],
      ),
    );
  }

  Widget _buildSleepTimerCard(
    BuildContext context, {
    required ColorScheme cs,
    required PlaybackState playbackState,
    required PlaybackNotifier playbackNotifier,
  }) {
    final remaining = playbackState.sleepTimerRemainingSeconds;
    final hasTimer = remaining != null && remaining > 0;

    return PrismCard(
      corner: AppCorner.xl,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GlyphIcon(AppGlyphs.timer, size: 18, color: cs.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '睡眠定时器',
                  style: AppTextStyle.subheadline.of(
                    context,
                    emphasized: true,
                  ),
                ),
              ),
              if (hasTimer)
                StatusChip(
                  label: '剩余 ${_formatCountdown(remaining)}',
                  tone: StatusChipTone.primary,
                )
              else
                const StatusChip(
                  label: '未开启',
                  tone: StatusChipTone.neutral,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final mins in const [15, 30, 60])
                PrismButton(
                  label: '$mins 分钟',
                  onPressed: () {
                    playbackNotifier.setSleepTimerMinutes(
                      mins,
                      stopAfterCurrent:
                          playbackState.sleepStopAfterCurrentTrack,
                    );
                    ref
                        .read(appFeedbackProvider.notifier)
                        .show('已开启 $mins 分钟睡眠定时');
                  },
                ),
              if (hasTimer || playbackState.sleepStopAfterCurrentTrack)
                PrismButton(
                  key: const ValueKey('sleep_timer_cancel_btn'),
                  label: '取消定时',
                  glyph: AppGlyphs.close,
                  onPressed: playbackNotifier.cancelSleepTimer,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  '当前歌曲播完后自动暂停',
                  style: AppTextStyle.subheadline.of(context),
                ),
              ),
              Switch(
                value: playbackState.sleepStopAfterCurrentTrack,
                onChanged: (val) {
                  playbackNotifier.setSleepTimerMinutes(
                    hasTimer ? (remaining ~/ 60).clamp(1, 180) : null,
                    stopAfterCurrent: val,
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQueueRow(
    BuildContext context, {
    required ColorScheme cs,
    required int index,
    required int total,
    required TrackModel track,
    required bool isCurrent,
    required bool isPlaying,
    required VoidCallback onPlay,
    required VoidCallback? onMoveUp,
    required VoidCallback onRemove,
  }) {
    return PressSurface(
      shape: AppShape.none,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      selected: isCurrent,
      onPressed: onPlay,
      child: Row(
        children: [
          SizedBox(
            width: 24,
            child: Text(
              '${index + 1}',
              style: AppTextStyle.caption1
                  .of(
                    context,
                    emphasized: isCurrent,
                    color: isCurrent ? cs.primary : cs.onSurfaceVariant,
                  )
                  .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ),
          const SizedBox(width: 8),
          TrackArtworkBox(
            seedColor: track.seedColor,
            artworkPath: track.artworkCachePath,
            size: 38,
            corner: AppCorner.sm,
            isActive: isPlaying,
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
                    color: isCurrent ? cs.primary : cs.onSurface,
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
          const SizedBox(width: 8),
          Text(
            track.formattedDuration,
            style: AppTextStyle.caption2
                .of(context, color: cs.onSurfaceVariant)
                .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
          if (onMoveUp != null) ...[
            const SizedBox(width: 6),
            PrismIconButton(
              glyph: AppGlyphs.arrowUp,
              tooltip: '上移一位',
              size: 28,
              onPressed: onMoveUp,
            ),
          ],
          const SizedBox(width: 4),
          PrismIconButton(
            glyph: AppGlyphs.close,
            tooltip: '移出队列',
            size: 28,
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }

  Widget _buildPlaylistBlock(
    BuildContext context, {
    required ColorScheme cs,
    required PlaylistModel playlist,
    required List<TrackModel> tracks,
    required bool expanded,
    required VoidCallback onToggleExpand,
    required VoidCallback onPlayAll,
    required VoidCallback onRename,
    required VoidCallback onDelete,
    required ValueChanged<String> onRemoveTrack,
    required void Function(List<TrackModel>, TrackModel) onPlayTrack,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        PrismListRow(
          leading: GlyphIcon(
            AppGlyphs.playlists,
            size: 18,
            color: cs.primary,
          ),
          title: playlist.name,
          subtitle: '${tracks.length} 首曲目',
          isSelected: expanded,
          onPressed: onToggleExpand,
          trailing: Wrap(
            spacing: 4,
            children: [
              PrismIconButton(
                glyph: AppGlyphs.play,
                tooltip: '播放歌单',
                size: 30,
                onPressed: onPlayAll,
              ),
              PrismIconButton(
                glyph: AppGlyphs.sliders,
                tooltip: '重命名歌单',
                size: 30,
                onPressed: onRename,
              ),
              PrismIconButton(
                glyph: AppGlyphs.trash,
                tooltip: '删除歌单',
                size: 30,
                onPressed: onDelete,
              ),
            ],
          ),
        ),
        if (expanded)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
            child: SuperellipseBox(
              color: SurfaceLevel.block.colorOf(cs),
              corner: AppCorner.md,
              padding: const EdgeInsets.all(10),
              child: tracks.isEmpty
                  ? Text(
                      '该歌单暂无曲目，可在本地音乐库曲目右侧点击“+”加入',
                      style: AppTextStyle.caption1.of(
                        context,
                        color: cs.onSurfaceVariant,
                      ),
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final t in tracks)
                          PressSurface(
                            shape: AppShape.sm,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            onPressed: () => onPlayTrack(tracks, t),
                            child: Row(
                              children: [
                                TrackArtworkBox(
                                  seedColor: t.seedColor,
                                  artworkPath: t.artworkCachePath,
                                  size: 32,
                                  corner: AppCorner.sm,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    '${t.title} — ${t.artist}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTextStyle.caption1.of(
                                      context,
                                      emphasized: true,
                                    ),
                                  ),
                                ),
                                PrismIconButton(
                                  glyph: AppGlyphs.close,
                                  tooltip: '从歌单移除',
                                  size: 26,
                                  onPressed: () => onRemoveTrack(t.id),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
            ),
          ),
      ],
    );
  }
}
