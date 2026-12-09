import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart' show Colors, Theme, Tooltip;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../core/window/desktop_window_controller.dart';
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
    this.artworkCachePath,
    this.isFavorite = false,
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
  final String? artworkCachePath;
  final bool isFavorite;
  final bool isPlaying;
  final double progress;
  final String positionLabel;
  final String durationLabel;
  final String originalLyric;
  final String translatedLyric;
}

abstract final class AppLayout {
  static const double desktopScrollBottomPadding = 136.0; // >= pb-28 (112dp)
  static const double mobileScrollBottomPadding = 184.0;

  static double pageHorizontalPadding(BuildContext context) {
    return MediaQuery.sizeOf(context).width <
            LiquidNavigationShell.desktopBreakpoint
        ? 16.0
        : 24.0;
  }

  static double scrollBottomPadding(BuildContext context) {
    final mediaPad = MediaQuery.paddingOf(context);
    final isMobile = MediaQuery.sizeOf(context).width <
        LiquidNavigationShell.desktopBreakpoint;
    return isMobile
        ? mediaPad.bottom + mobileScrollBottomPadding
        : desktopScrollBottomPadding;
  }
}

/// Adaptive navigation shell modeled after FlClash:
/// - Desktop (`>= 680 dp`): Collapsible sidebar rail (`chromeSurface` with
///   14% `onSurface` hairline divider) + integrated frameless Windows chrome
///   bar + floating Liquid Glass mini-player dock.
/// - Mobile (`< 680 dp`): Floating Liquid Glass capsule navigation dock +
///   floating Liquid Glass mini-player stacked inside one [LiquidGlassGroup].
class LiquidNavigationShell extends StatelessWidget {
  const LiquidNavigationShell({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelectDestination,
    this.miniPlayer,
    this.miniPlayerData,
    this.onTogglePlay,
    this.onNextTrack,
    this.onPreviousTrack,
    this.onToggleFavorite,
    this.onSeekFraction,
    this.onOpenNowPlaying,
    this.sidebarTranslucent = false,
    this.sidebarExpanded = true,
    this.onToggleSidebar,
    this.alwaysOnTop = false,
    this.onToggleAlwaysOnTop,
    this.onCloseWindow,
    this.hideMiniPlayer = false,
    this.hideWindowControls = false,
    required this.body,
  }) : assert(
         miniPlayer != null ||
             (miniPlayerData != null &&
                 onTogglePlay != null &&
                 onNextTrack != null &&
                 onOpenNowPlaying != null),
       );

  final List<NavigationDestinationSpec> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelectDestination;
  final Widget? miniPlayer;
  final MiniPlayerPreviewData? miniPlayerData;
  final VoidCallback? onTogglePlay;
  final VoidCallback? onNextTrack;
  final VoidCallback? onPreviousTrack;
  final VoidCallback? onToggleFavorite;
  final ValueChanged<double>? onSeekFraction;
  final VoidCallback? onOpenNowPlaying;
  final bool sidebarTranslucent;
  final bool sidebarExpanded;
  final VoidCallback? onToggleSidebar;
  final bool alwaysOnTop;
  final VoidCallback? onToggleAlwaysOnTop;
  final VoidCallback? onCloseWindow;
  final bool hideMiniPlayer;
  final bool hideWindowControls;
  final Widget body;

  static const double desktopBreakpoint = 680.0;

  Widget _resolveMiniPlayer() {
    final player =
        miniPlayer ??
        FloatingMiniPlayer(
          data: miniPlayerData!,
          onTogglePlay: onTogglePlay!,
          onNextTrack: onNextTrack!,
          onPreviousTrack: onPreviousTrack,
          onToggleFavorite: onToggleFavorite,
          onSeekFraction: onSeekFraction,
          onTap: onOpenNowPlaying!,
        );
    return IgnorePointer(
      ignoring: hideMiniPlayer,
      child: AnimatedSlide(
        offset: hideMiniPlayer ? const Offset(0, 0.35) : Offset.zero,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        child: AnimatedOpacity(
          opacity: hideMiniPlayer ? 0.0 : 1.0,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          child: player,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final pageColor = SurfaceLevel.page.colorOf(colorScheme);
    final resolvedMiniPlayer = _resolveMiniPlayer();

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
                      expanded: sidebarExpanded,
                      onToggleExpanded: onToggleSidebar,
                    ),
                  ),
                  const HairlineDivider(vertical: true),
                  Expanded(
                    child: Column(
                      children: [
                        if (Platform.isWindows)
                          DesktopWindowTitleStrip(
                            height: DesktopWindowTitleStrip.defaultHeight,
                            alwaysOnTop: alwaysOnTop,
                            onToggleAlwaysOnTop: onToggleAlwaysOnTop,
                            onCloseWindow: onCloseWindow,
                            showWindowControls: !hideWindowControls,
                          ),
                        Expanded(
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: RepaintBoundary(child: body),
                              ),
                              Positioned(
                                left: 24,
                                right: 24,
                                bottom: 16,
                                child: RepaintBoundary(
                                  child: Center(
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 780,
                                      ),
                                      child: resolvedMiniPlayer,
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
                ],
              ),
            ),
          );
        }

        final bottomInset = MediaQuery.paddingOf(context).bottom;
        return ColoredBox(
          color: pageColor,
          child: SurfaceScope(
            level: SurfaceLevel.page,
            child: Stack(
              children: [
                Positioned.fill(
                  child: RepaintBoundary(child: body),
                ),
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: math.max(10.0, bottomInset + 4.0),
                  child: RepaintBoundary(
                    child: LiquidGlassGroup(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          resolvedMiniPlayer,
                          const SizedBox(height: 8),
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

class DesktopWindowTitleStrip extends StatefulWidget {
  static const double defaultHeight = 40.0;

  const DesktopWindowTitleStrip({
    super.key,
    required this.alwaysOnTop,
    this.onToggleAlwaysOnTop,
    this.onCloseWindow,
    this.leading,
    this.height = defaultHeight,
    this.backgroundColor = const Color(0x00000000),
    this.showWindowControls = true,
    this.forceLightForeground = false,
  });

  final bool alwaysOnTop;
  final VoidCallback? onToggleAlwaysOnTop;
  final VoidCallback? onCloseWindow;
  final Widget? leading;
  final double height;
  final Color backgroundColor;
  final bool showWindowControls;
  final bool forceLightForeground;

  @override
  State<DesktopWindowTitleStrip> createState() =>
      _DesktopWindowTitleStripState();
}

class _DesktopWindowTitleStripState extends State<DesktopWindowTitleStrip> {
  var _maximized = false;

  @override
  void initState() {
    super.initState();
    if (DesktopWindowController.isSupported) {
      unawaited(
        DesktopWindowController.isMaximized().then((value) {
          if (mounted && value != _maximized) {
            setState(() => _maximized = value);
          }
        }),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ColoredBox(
      color: widget.backgroundColor,
      child: SizedBox(
        height: widget.height,
        child: Row(
          children: [
            if (widget.leading != null) ...[
              const SizedBox(width: 16),
              widget.leading!,
              const SizedBox(width: 8),
            ],
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onPanStart: (_) => DesktopWindowController.startDragging(),
                onDoubleTap: () async {
                  final next = await DesktopWindowController.toggleMaximize();
                  if (mounted) setState(() => _maximized = next);
                },
                child: const SizedBox.expand(),
              ),
            ),
            Visibility(
              visible: widget.showWindowControls,
              maintainSize: true,
              maintainAnimation: true,
              maintainState: true,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.onToggleAlwaysOnTop != null)
                    _WindowChromeButton(
                      glyph: AppGlyphs.pin,
                      tooltip: widget.alwaysOnTop ? '取消置顶' : '窗口置顶',
                      active: widget.alwaysOnTop,
                      forceLightForeground: widget.forceLightForeground,
                      onPressed: widget.onToggleAlwaysOnTop!,
                    ),
                  _WindowChromeButton(
                    glyph: AppGlyphs.minimize,
                    tooltip: '最小化',
                    forceLightForeground: widget.forceLightForeground,
                    onPressed: DesktopWindowController.minimize,
                  ),
                  _WindowChromeButton(
                    glyph: _maximized
                        ? AppGlyphs.restore
                        : AppGlyphs.maximize,
                    tooltip: _maximized ? '还原' : '最大化',
                    forceLightForeground: widget.forceLightForeground,
                    onPressed: () async {
                      final next =
                          await DesktopWindowController.toggleMaximize();
                      if (mounted) setState(() => _maximized = next);
                    },
                  ),
                  _WindowChromeButton(
                    glyph: AppGlyphs.close,
                    tooltip: '关闭',
                    destructive: true,
                    colorOnHover: cs.destructive,
                    forceLightForeground: widget.forceLightForeground,
                    onPressed:
                        widget.onCloseWindow ?? DesktopWindowController.close,
                  ),
                  const SizedBox(width: 6),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WindowChromeButton extends StatefulWidget {
  const _WindowChromeButton({
    required this.glyph,
    required this.tooltip,
    required this.onPressed,
    this.active = false,
    this.destructive = false,
    this.colorOnHover,
    this.forceLightForeground = false,
  });

  final Glyph glyph;
  final String tooltip;
  final VoidCallback onPressed;
  final bool active;
  final bool destructive;
  final Color? colorOnHover;
  final bool forceLightForeground;

  @override
  State<_WindowChromeButton> createState() => _WindowChromeButtonState();
}

class _WindowChromeButtonState extends State<_WindowChromeButton> {
  var _hovered = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final Color bg;
    final BorderSide borderSide;
    final Color fg;

    if (widget.forceLightForeground) {
      bg = widget.active
          ? Colors.white.withValues(alpha: 0.14)
          : (_hovered
                ? (widget.destructive
                      ? (widget.colorOnHover ?? cs.destructive)
                          .withValues(alpha: 0.22)
                      : Colors.white.withValues(alpha: 0.12))
                : const Color(0x00000000));
      borderSide = widget.active
          ? BorderSide(color: Colors.white.withValues(alpha: 0.12), width: 1.0)
          : BorderSide.none;
      fg = widget.active
          ? Colors.white
          : (_hovered && widget.destructive
                ? (widget.colorOnHover ?? cs.destructive)
                : (_hovered
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.78)));
    } else {
      bg = widget.active
          ? cs.neutralSelectedSurface
          : (_hovered
                ? (widget.destructive
                      ? (widget.colorOnHover ?? cs.destructive)
                          .withValues(alpha: 0.14)
                      : cs.onSurface.opacity08)
                : const Color(0x00000000));
      borderSide = widget.active
          ? BorderSide(color: cs.neutralSelectedBorder, width: 1.0)
          : BorderSide.none;
      fg = widget.active
          ? cs.neutralSelectedForeground
          : (_hovered && widget.destructive
                ? (widget.colorOnHover ?? cs.destructive)
                : cs.onSurfaceVariant);
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: Tooltip(
          message: widget.tooltip,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: 32,
              height: 26,
              decoration: ShapeDecoration(
                color: bg,
                shape: AppShape.all(7, side: borderSide),
              ),
              child: Center(
                child: GlyphIcon(
                  widget.glyph,
                  size: 14,
                  color: fg,
                  fill: widget.active ? 1.0 : 0.0,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DesktopChromeSidebar extends StatelessWidget {
  const _DesktopChromeSidebar({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelectDestination,
    required this.translucent,
    required this.expanded,
    this.onToggleExpanded,
  });

  final List<NavigationDestinationSpec> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelectDestination;
  final bool translucent;
  final bool expanded;
  final VoidCallback? onToggleExpanded;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final chromeColor = translucent
        ? colorScheme.chromeSurface.withValues(alpha: 0.72)
        : colorScheme.chromeSurface;
    final width = expanded ? 208.0 : 66.0;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      width: width,
      color: chromeColor,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top drag + collapse toggle strip (FlClash style)
              GestureDetector(
                behavior: HitTestBehavior.translucent,
                onPanStart: (_) => DesktopWindowController.startDragging(),
                child: SizedBox(
                  height: 36,
                  child: Row(
                    children: [
                      if (onToggleExpanded != null)
                        Tooltip(
                          message: expanded ? '收起侧边栏' : '展开侧边栏',
                          child: PressSurface(
                            shape: AppShape.all(10),
                            padding: const EdgeInsets.all(8),
                            onPressed: onToggleExpanded,
                            child: GlyphIcon(
                              AppGlyphs.sidebar,
                              size: 18,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      if (expanded) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Liquid Player',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyle.headline.of(
                              context,
                              color: colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              for (var i = 0; i < destinations.length; i++) ...[
                _SidebarDestinationTile(
                  destination: destinations[i],
                  selected: i == selectedIndex,
                  expanded: expanded,
                  onTap: () => onSelectDestination(i),
                ),
                const SizedBox(height: 4),
              ],
              const Spacer(),
            ],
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
    required this.expanded,
    required this.onTap,
  });

  final NavigationDestinationSpec destination;
  final bool selected;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final selectedFill = colorScheme.onSurface.opacity08;

    return Tooltip(
      message: expanded ? '' : destination.label,
      child: PressSurface(
        fill: selected ? selectedFill : const Color(0x00000000),
        shape: AppShape.all(10),
        padding: EdgeInsets.symmetric(
          horizontal: expanded ? 10 : 0,
          vertical: 9,
        ),
        selected: selected,
        onPressed: onTap,
        child: expanded
            ? Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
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
                    size: 19,
                    color: selected
                        ? colorScheme.onSurface
                        : colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      destination.label,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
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
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    width: 3,
                    height: selected ? 16 : 0,
                    decoration: ShapeDecoration(
                      color: colorScheme.primary,
                      shape: AppShape.full,
                    ),
                  ),
                  SizedBox(width: selected ? 6 : 0),
                  AnimatedGlyph(
                    destination.glyph,
                    filled: selected,
                    size: 20,
                    color: selected
                        ? colorScheme.onSurface
                        : colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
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
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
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
    final platterColor = selected
        ? colorScheme.neutralSelectedSurface
        : const Color(0x00000000);
    final platterShape = selected
        ? AppShape.all(
            AppCorner.full,
            side: BorderSide(
              color: colorScheme.neutralSelectedBorder,
              width: 1.0,
            ),
          )
        : AppShape.full;

    return PressSurface(
      fill: platterColor,
      shape: platterShape,
      look: PressLook.elastic,
      padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 3),
      selected: selected,
      onPressed: () {
        if (!selected) {
          unawaited(HapticFeedback.selectionClick());
        }
        onTap();
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedGlyph(
            destination.glyph,
            filled: selected,
            size: 19,
            color: selected
                ? colorScheme.neutralSelectedForeground
                : colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 2),
          Text(
            destination.label,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.caption2.of(
              context,
              emphasized: selected,
              color: selected
                  ? colorScheme.neutralSelectedForeground
                  : colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            width: selected ? 14 : 0,
            height: 2.0,
            decoration: ShapeDecoration(
              color: colorScheme.primary,
              shape: AppShape.full,
            ),
          ),
        ],
      ),
    );
  }
}

/// Floating Liquid Glass Mini-Player bar with real album artwork thumbnail,
/// bilingual lyric ticker, transport controls, and isolated progress track.
class FloatingMiniPlayer extends StatelessWidget {
  const FloatingMiniPlayer({
    super.key,
    required this.data,
    required this.onTogglePlay,
    required this.onNextTrack,
    this.onPreviousTrack,
    this.onToggleFavorite,
    this.onSeekFraction,
    required this.onTap,
  });

  final MiniPlayerPreviewData data;
  final VoidCallback onTogglePlay;
  final VoidCallback onNextTrack;
  final VoidCallback? onPreviousTrack;
  final VoidCallback? onToggleFavorite;
  final ValueChanged<double>? onSeekFraction;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return LiquidGlassPane(
      style: LiquidGlassStyle.pill(colorScheme),
      corner: AppCorner.card,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragEnd: (details) {
          final v = details.primaryVelocity ?? 0;
          if (v < -260) {
            unawaited(HapticFeedback.selectionClick());
            onNextTrack();
          } else if (v > 260 && onPreviousTrack != null) {
            unawaited(HapticFeedback.selectionClick());
            onPreviousTrack!();
          }
        },
        child: PressSurface(
          shape: AppShape.card,
          look: PressLook.ink,
          onPressed: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LayoutBuilder(
                builder: (context, barConstraints) {
                  final compactBar = barConstraints.maxWidth < 520;
                  return Padding(
                    padding: compactBar
                        ? const EdgeInsets.fromLTRB(10, 8, 10, 6)
                        : const EdgeInsets.fromLTRB(12, 10, 12, 8),
                    child: Row(
                      children: [
                        TrackArtworkBox(
                          seedColor: data.accentColor,
                          artworkPath: data.artworkCachePath,
                          size: compactBar ? 40 : 44,
                          corner: AppCorner.sm,
                          isActive: data.isPlaying,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, titleConstraints) {
                              final showFormatChip =
                                  titleConstraints.maxWidth >= 220;
                              return Column(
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
                                          style: AppTextStyle.callout.of(
                                            context,
                                            emphasized: true,
                                          ),
                                        ),
                                      ),
                                      if (showFormatChip) ...[
                                        const SizedBox(width: 6),
                                        Flexible(
                                          flex: 0,
                                          child: ConstrainedBox(
                                            constraints: const BoxConstraints(
                                              maxWidth: 148,
                                            ),
                                            child: StatusChip(
                                              label: data.formatBadge,
                                              tone: StatusChipTone.neutral,
                                            ),
                                          ),
                                        ),
                                      ],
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
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (!compactBar && onToggleFavorite != null) ...[
                          PrismIconButton(
                            glyph: AppGlyphs.heart,
                            tooltip: data.isFavorite ? '取消收藏' : '加入收藏',
                            active: data.isFavorite,
                            size: 32,
                            onPressed: onToggleFavorite,
                          ),
                          const SizedBox(width: 4),
                        ],
                        if (!compactBar && onPreviousTrack != null) ...[
                          PrismIconButton(
                            glyph: AppGlyphs.skipPrevious,
                            tooltip: '上一首',
                            size: 34,
                            onPressed: onPreviousTrack,
                          ),
                          const SizedBox(width: 4),
                        ],
                        PrismIconButton(
                          glyph: data.isPlaying ? AppGlyphs.pause : AppGlyphs.play,
                          tooltip: data.isPlaying ? '暂停' : '播放',
                          filled: true,
                          size: 38,
                          onPressed: onTogglePlay,
                        ),
                        const SizedBox(width: 4),
                        PrismIconButton(
                          glyph: AppGlyphs.skipNext,
                          tooltip: '下一首',
                          size: 34,
                          onPressed: onNextTrack,
                        ),
                      ],
                    ),
                  );
                },
              ),
              RepaintBoundary(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                  child: _SuperellipseProgressBar(
                    progress: data.progress,
                    color: colorScheme.primary,
                    trackColor: colorScheme.onSurface.opacity12,
                    onSeekFraction: onSeekFraction,
                  ),
                ),
              ),
            ],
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
    this.onSeekFraction,
  });

  final double progress;
  final Color color;
  final Color trackColor;
  final ValueChanged<double>? onSeekFraction;

  @override
  Widget build(BuildContext context) {
    final clamped = progress.clamp(0.0, 1.0);
    return LayoutBuilder(
      builder: (context, constraints) {
        final bar = SizedBox(
          height: 4,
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
        if (onSeekFraction == null) {
          return bar;
        }
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) {
            if (constraints.maxWidth > 0) {
              onSeekFraction!(
                (details.localPosition.dx / constraints.maxWidth).clamp(0.0, 1.0),
              );
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: bar,
          ),
        );
      },
    );
  }
}
