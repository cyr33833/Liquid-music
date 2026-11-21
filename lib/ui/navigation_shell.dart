import 'package:flutter/material.dart' show Theme;
import 'package:flutter/widgets.dart';

import 'color.dart';
import 'glyphs.dart';
import 'liquid_glass.dart';
import 'press_surface.dart';
import 'shape.dart';
import 'surface.dart';
import 'typography.dart';

@immutable
class NavigationDestinationSpec {
  const NavigationDestinationSpec({
    required this.id,
    required this.label,
    required this.glyph,
  });

  final String id;
  final String label;
  final Glyph glyph;
}

@immutable
class MiniPlayerPreviewData {
  const MiniPlayerPreviewData({
    required this.title,
    required this.artist,
    required this.album,
    required this.formatBadge,
    required this.accentColor,
    required this.isPlaying,
    required this.progress,
    required this.positionLabel,
    required this.durationLabel,
    required this.originalLyric,
    required this.translatedLyric,
  });

  final String title;
  final String artist;
  final String album;
  final String formatBadge;
  final Color accentColor;
  final bool isPlaying;
  final double progress;
  final String positionLabel;
  final String durationLabel;
  final String originalLyric;
  final String translatedLyric;
}

/// Adaptive navigation shell implementing FlClash's Rebuild Scopes & Surfaces:
/// - Desktop (`>= 680 dp`): Window chrome sidebar (`colorScheme.chromeSurface`)
///   with a 14% `onSurface` hairline divider + floating bottom player dock.
/// - Mobile (`< 680 dp`): Floating Liquid Glass capsule navigation dock +
///   floating Liquid Glass mini-player stacked in one [LiquidGlassGroup].
class LiquidNavigationShell extends StatelessWidget {
  const LiquidNavigationShell({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelectDestination,
    required this.miniPlayerData,
    required this.onTogglePlay,
    required this.onNextTrack,
    required this.onOpenNowPlaying,
    this.sidebarTranslucent = false,
    required this.body,
  });

  final List<NavigationDestinationSpec> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelectDestination;
  final MiniPlayerPreviewData miniPlayerData;
  final VoidCallback onTogglePlay;
  final VoidCallback onNextTrack;
  final VoidCallback onOpenNowPlaying;
  final bool sidebarTranslucent;
  final Widget body;

  static const double desktopBreakpoint = 680.0;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final pageColor = SurfaceLevel.page.colorOf(colorScheme);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= desktopBreakpoint;

        if (isDesktop) {
          return ColoredBox(
            color: pageColor,
            child: SurfaceScope(
              level: SurfaceLevel.page,
              child: Row(
                children: [
                  RepaintBoundary(
                    child: _DesktopChromeSidebar(
                      destinations: destinations,
                      selectedIndex: selectedIndex,
                      onSelectDestination: onSelectDestination,
                      translucent: sidebarTranslucent,
                    ),
                  ),
                  const HairlineDivider(vertical: true),
                  Expanded(
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: RepaintBoundary(
                            child: body,
                          ),
                        ),
                        Positioned(
                          left: 24,
                          right: 24,
                          bottom: 18,
                          child: RepaintBoundary(
                            child: Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 720,
                                ),
                                child: FloatingMiniPlayer(
                                  data: miniPlayerData,
                                  onTogglePlay: onTogglePlay,
                                  onNextTrack: onNextTrack,
                                  onTap: onOpenNowPlaying,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return ColoredBox(
          color: pageColor,
          child: SurfaceScope(
            level: SurfaceLevel.page,
            child: Stack(
              children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: body,
                  ),
                ),
                Positioned(
                  left: 14,
                  right: 14,
                  bottom: 14,
                  child: RepaintBoundary(
                    child: LiquidGlassGroup(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FloatingMiniPlayer(
                            data: miniPlayerData,
                            onTogglePlay: onTogglePlay,
                            onNextTrack: onNextTrack,
                            onTap: onOpenNowPlaying,
                          ),
                          const SizedBox(height: 10),
                          LiquidNavigationDock(
                            destinations: destinations,
                            selectedIndex: selectedIndex,
                            onSelectDestination: onSelectDestination,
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
    );
  }
}

class _DesktopChromeSidebar extends StatelessWidget {
  const _DesktopChromeSidebar({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelectDestination,
    required this.translucent,
  });

  final List<NavigationDestinationSpec> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelectDestination;
  final bool translucent;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final chromeColor = translucent
        ? colorScheme.chromeSurface.withValues(alpha: 0.72)
        : colorScheme.chromeSurface;

    return SizedBox(
      width: 224,
      child: ColoredBox(
        color: chromeColor,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 18, 12, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      SuperellipseBox(
                        color: colorScheme.primary,
                        corner: AppCorner.sm,
                        padding: const EdgeInsets.all(7),
                        child: GlyphIcon(
                          AppGlyphs.musicNote,
                          size: 16,
                          color: colorScheme.onPrimary,
                          fill: 1.0,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Liquid Player',
                              style: AppTextStyle.headline.of(context),
                            ),
                            Text(
                              'Hi-Res Audio Engine',
                              style: AppTextStyle.caption2.of(
                                context,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                for (var i = 0; i < destinations.length; i++) ...[
                  _SidebarDestinationTile(
                    destination: destinations[i],
                    selected: i == selectedIndex,
                    onTap: () => onSelectDestination(i),
                  ),
                  const SizedBox(height: 4),
                ],
                const Spacer(),
                SuperellipseBox(
                  color: SurfaceLevel.card.colorOf(colorScheme),
                  corner: AppCorner.md,
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      GlyphIcon(
                        AppGlyphs.sparkles,
                        size: 16,
                        color: colorScheme.primary,
                        fill: 1.0,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          LiquidGlassScope.modeOf(context).label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyle.caption1.of(
                            context,
                            emphasized: true,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SidebarDestinationTile extends StatelessWidget {
  const _SidebarDestinationTile({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final NavigationDestinationSpec destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final selectedFill = SurfaceLevel.card.colorOf(colorScheme);

    return PressSurface(
      fill: selected ? selectedFill : const Color(0x00000000),
      shape: AppShape.all(10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      selected: selected,
      onPressed: onTap,
      child: Row(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            width: 3,
            height: selected ? 16 : 0,
            decoration: ShapeDecoration(
              color: colorScheme.primary,
              shape: AppShape.full,
            ),
          ),
          SizedBox(width: selected ? 9 : 12),
          AnimatedGlyph(
            destination.glyph,
            filled: selected,
            size: 20,
            color: selected
                ? colorScheme.primary
                : colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              destination.label,
              style: AppTextStyle.subheadline.of(
                context,
                emphasized: selected,
                color: selected
                    ? colorScheme.onSurface
                    : colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Floating Liquid Glass navigation dock for mobile widths (`< 680 dp`).
class LiquidNavigationDock extends StatelessWidget {
  const LiquidNavigationDock({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelectDestination,
  });

  final List<NavigationDestinationSpec> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelectDestination;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return LiquidGlassPane(
      style: LiquidGlassStyle.pill(colorScheme),
      corner: AppCorner.full,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      interactiveGlow: true,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (var i = 0; i < destinations.length; i++)
            Expanded(
              child: _DockDestinationItem(
                destination: destinations[i],
                selected: i == selectedIndex,
                onTap: () => onSelectDestination(i),
              ),
            ),
        ],
      ),
    );
  }
}

class _DockDestinationItem extends StatelessWidget {
  const _DockDestinationItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final NavigationDestinationSpec destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final dark = colorScheme.brightness == Brightness.dark;
    final platterColor = selected
        ? (dark
              ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.85)
              : colorScheme.surfaceBright.withValues(alpha: 0.92))
        : const Color(0x00000000);

    return PressSurface(
      fill: platterColor,
      shape: AppShape.full,
      look: PressLook.elastic,
      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
      selected: selected,
      onPressed: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedGlyph(
            destination.glyph,
            filled: true,
            size: 20,
            color: selected
                ? colorScheme.primary
                : colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 3),
          Text(
            destination.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.caption2.of(
              context,
              emphasized: selected,
              color: selected
                  ? colorScheme.primary
                  : colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// Floating Liquid Glass Mini-Player bar with dynamic album-art tint,
/// superellipse cover thumbnail, bilingual lyric ticker, and isolated progress bar.
class FloatingMiniPlayer extends StatelessWidget {
  const FloatingMiniPlayer({
    super.key,
    required this.data,
    required this.onTogglePlay,
    required this.onNextTrack,
    required this.onTap,
  });

  final MiniPlayerPreviewData data;
  final VoidCallback onTogglePlay;
  final VoidCallback onNextTrack;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return LiquidGlassPane(
      style: LiquidGlassStyle.tinted(colorScheme, data.accentColor),
      corner: AppCorner.xl,
      interactiveGlow: true,
      child: PressSurface(
        shape: AppShape.xl,
        look: PressLook.ink,
        onPressed: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
              child: Row(
                children: [
                  _MiniArtworkThumbnail(
                    accentColor: data.accentColor,
                    isPlaying: data.isPlaying,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                data.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyle.subheadline.of(
                                  context,
                                  emphasized: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: StatusChip(
                                label: data.formatBadge,
                                tone: StatusChipTone.primary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${data.artist} · ${data.translatedLyric}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyle.caption1.of(
                            context,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  PrismIconButton(
                    glyph: data.isPlaying ? AppGlyphs.pause : AppGlyphs.play,
                    tooltip: data.isPlaying ? '暂停' : '播放',
                    filled: true,
                    size: 38,
                    onPressed: onTogglePlay,
                  ),
                  const SizedBox(width: 6),
                  PrismIconButton(
                    glyph: AppGlyphs.skipNext,
                    tooltip: '下一首',
                    glass: true,
                    size: 36,
                    onPressed: onNextTrack,
                  ),
                ],
              ),
            ),
            // Isolated RepaintBoundary for high-frequency progress updates
            RepaintBoundary(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                child: _SuperellipseProgressBar(
                  progress: data.progress,
                  color: colorScheme.primary,
                  trackColor: colorScheme.onSurface.opacity12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniArtworkThumbnail extends StatelessWidget {
  const _MiniArtworkThumbnail({
    required this.accentColor,
    required this.isPlaying,
  });

  final Color accentColor;
  final bool isPlaying;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: 44,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: AppShape.md,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              accentColor,
              accentColor.shiftTone(-18),
            ],
          ),
        ),
        child: Center(
          child: GlyphIcon(
            isPlaying ? AppGlyphs.equalizer : AppGlyphs.album,
            size: 20,
            color: colorScheme.onPrimary,
            fill: 1.0,
          ),
        ),
      ),
    );
  }
}

class _SuperellipseProgressBar extends StatelessWidget {
  const _SuperellipseProgressBar({
    required this.progress,
    required this.color,
    required this.trackColor,
  });

  final double progress;
  final Color color;
  final Color trackColor;

  @override
  Widget build(BuildContext context) {
    final clamped = progress.clamp(0.0, 1.0);
    return SizedBox(
      height: 3.5,
      width: double.infinity,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: trackColor,
          shape: AppShape.full,
        ),
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: clamped,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: color,
              shape: AppShape.full,
            ),
          ),
        ),
      ),
    );
  }
}
