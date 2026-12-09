import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/window/desktop_window_controller.dart';
import '../providers/feedback_provider.dart';
import '../providers/library_provider.dart';
import '../providers/playback_provider.dart';
import '../providers/theme_provider.dart';
import '../ui/ui.dart';
import 'library_page.dart';
import 'now_playing_modal.dart';
import 'playlists_queue_page.dart';
import 'settings_page.dart';
import 'stats_page.dart';

const List<NavigationDestinationSpec> kAppDestinations = [
  NavigationDestinationSpec(
    id: 'library',
    label: '音乐库',
    glyph: AppGlyphs.library,
  ),
  NavigationDestinationSpec(
    id: 'playlists',
    label: '队列与歌单',
    glyph: AppGlyphs.playlists,
  ),
  NavigationDestinationSpec(
    id: 'stats',
    label: '听歌统计',
    glyph: AppGlyphs.stats,
  ),
  NavigationDestinationSpec(
    id: 'settings',
    label: '设置',
    glyph: AppGlyphs.settings,
  ),
];

/// Primary adaptive FlClash-styled navigation screen:
/// Switches cleanly between the 4 flagship destinations and hosts the
/// isolated floating Liquid Glass MiniPlayer and top feedback pill banner.
class LiquidShowcaseScreen extends ConsumerWidget {
  const LiquidShowcaseScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shellState = ref.watch(
      appUiProvider.select(
        (s) => (
          s.selectedNavIndex,
          s.sidebarTranslucent,
          s.sidebarExpanded,
          s.alwaysOnTop,
          s.desktopBackdropActive,
          s.isImmersiveOverlayOpen,
        ),
      ),
    );
    final uiNotifier = ref.read(appUiProvider.notifier);

    final pageIndex = shellState.$1.clamp(
      0,
      kAppDestinations.length - 1,
    );
    final desktopBackdropActive = shellState.$5;
    final isImmersiveOverlayOpen = shellState.$6;

    final Widget activePage = switch (pageIndex) {
      0 => const LibraryPage(key: ValueKey('nav_page_0')),
      1 => const PlaylistsAndQueuePage(key: ValueKey('nav_page_1')),
      2 => const ListeningStatsPage(key: ValueKey('nav_page_2')),
      _ => const SettingsPage(key: ValueKey('nav_page_3')),
    };

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: AnimatedOpacity(
            opacity: desktopBackdropActive ? 0.0 : 1.0,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            child: IgnorePointer(
              ignoring: desktopBackdropActive,
              child: LiquidNavigationShell(
                destinations: kAppDestinations,
                selectedIndex: pageIndex,
                onSelectDestination: uiNotifier.selectDestination,
                miniPlayer: const _ConnectedFloatingMiniPlayer(),
                sidebarTranslucent: shellState.$2,
                sidebarExpanded: shellState.$3,
                onToggleSidebar: uiNotifier.toggleSidebarExpanded,
                alwaysOnTop: shellState.$4,
                onToggleAlwaysOnTop: () =>
                    unawaited(uiNotifier.toggleAlwaysOnTop()),
                hideMiniPlayer: isImmersiveOverlayOpen,
                hideWindowControls: isImmersiveOverlayOpen,
                onCloseWindow: () {
                  uiNotifier.persistSettingsNow(sync: true);
                  ref
                      .read(playbackProvider.notifier)
                      .persistCurrentStateNow(sync: true);
                  unawaited(DesktopWindowController.close());
                },
                body: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  child: activePage,
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top:
              MediaQuery.paddingOf(context).top +
              (Platform.isWindows ? 44.0 : 12.0),
          left: AppLayout.pageHorizontalPadding(context),
          right: AppLayout.pageHorizontalPadding(context),
          child: const _FeedbackOverlayBanner(),
        ),
      ],
    );
  }
}

class _ConnectedFloatingMiniPlayer extends ConsumerWidget {
  const _ConnectedFloatingMiniPlayer();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playbackState = ref.watch(playbackProvider);
    final playbackNotifier = ref.read(playbackProvider.notifier);
    final uiNotifier = ref.read(appUiProvider.notifier);
    final demoTrack = ref.watch(appUiProvider.select((s) => s.activeTrack));
    final demoSeedColor = ref.watch(appUiProvider.select((s) => s.seedColor));
    final demoIsPlaying = ref.watch(appUiProvider.select((s) => s.isPlaying));

    final activeTrack = playbackState.currentTrack;
    final isFavorite = activeTrack == null
        ? false
        : ref.watch(
            libraryProvider.select((lib) {
              for (final item in lib.tracks) {
                if (item.id == activeTrack.id) return item.isFavorite;
              }
              return activeTrack.isFavorite;
            }),
          );

    final lyricPair = playbackState.currentLyricPair;
    final miniData = activeTrack != null
        ? MiniPlayerPreviewData(
            title: activeTrack.title,
            artist: activeTrack.artist,
            album: activeTrack.album,
            formatBadge: activeTrack.formatBadge,
            accentColor: activeTrack.seedColor,
            artworkCachePath: activeTrack.artworkCachePath,
            isFavorite: isFavorite,
            isPlaying: playbackState.isPlaying,
            progress: playbackState.progress,
            positionLabel: playbackState.positionLabel,
            durationLabel: playbackState.durationLabel,
            originalLyric: lyricPair.original,
            translatedLyric: lyricPair.translation,
          )
        : MiniPlayerPreviewData(
            title: demoTrack.title,
            artist: demoTrack.artist,
            album: demoTrack.album,
            formatBadge: demoTrack.formatBadge,
            accentColor: demoSeedColor,
            isFavorite: false,
            isPlaying: demoIsPlaying,
            progress: demoTrack.progress,
            positionLabel: demoTrack.positionLabel,
            durationLabel: demoTrack.durationLabel,
            originalLyric: demoTrack.originalLyric,
            translatedLyric: demoTrack.translatedLyric,
          );

    return FloatingMiniPlayer(
      data: miniData,
      onTogglePlay: () {
        if (activeTrack != null) {
          unawaited(playbackNotifier.togglePlayPause());
        } else {
          uiNotifier.togglePlay();
        }
      },
      onNextTrack: () {
        if (playbackState.queue.isNotEmpty) {
          unawaited(playbackNotifier.playNext());
        } else {
          uiNotifier.nextTrack();
        }
      },
      onPreviousTrack: () {
        if (playbackState.queue.isNotEmpty) {
          unawaited(playbackNotifier.playPrevious());
        }
      },
      onToggleFavorite: activeTrack == null
          ? null
          : () {
              ref
                  .read(libraryProvider.notifier)
                  .toggleFavorite(activeTrack.id);
              playbackNotifier.syncQueueFromLibrary(
                ref.read(libraryProvider).tracks,
              );
            },
      onSeekFraction: activeTrack == null
          ? null
          : (fraction) {
              final total = playbackState.durationMs > 0
                  ? playbackState.durationMs
                  : activeTrack.durationMs;
              final safeTotal = math.max(1000, total);
              unawaited(
                playbackNotifier.seekTo((fraction * safeTotal).round()),
              );
            },
      onTap: () {
        unawaited(
          showNowPlayingModal(
            context,
            fallbackOriginalLyric: demoTrack.originalLyric,
            fallbackTranslatedLyric: demoTrack.translatedLyric,
          ),
        );
      },
    );
  }
}

class _FeedbackOverlayBanner extends ConsumerWidget {
  const _FeedbackOverlayBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feedbackBanner = ref.watch(appFeedbackProvider);
    if (feedbackBanner == null) {
      return const SizedBox.shrink();
    }
    return Center(
      child: PressSurface(
        onPressed: () => ref.read(appFeedbackProvider.notifier).dismiss(),
        shape: AppShape.full,
        child: StatusChip(
          label: feedbackBanner.message,
          tone: feedbackBanner.tone,
          glyph: feedbackBanner.glyph,
        ),
      ),
    );
  }
}
