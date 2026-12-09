import 'dart:math' as math;

import 'package:flutter/material.dart' show Colors, Theme;
import 'package:flutter/rendering.dart'
    show RenderAbstractViewport, ScrollDirection;
import 'package:flutter/widgets.dart';
import 'package:rust_core/rust_core.dart';

import '../providers/theme_provider.dart';
import '../ui/ui.dart';

/// Real-time synchronized bilingual lyrics view (`docs/FEATURE_SPEC.md`):
/// - Pure typographic hierarchy with zero card boxes behind active lines.
/// - Top/bottom edge gradient dissolution mask and hover/scroll-only thin scrollbar.
/// - Left-center scale origin (`Alignment.centerLeft`) with damped spring easing.
/// - Tapping any line invokes [onSeekToMs] to jump playback to that timestamp.
class BilingualLyricsView extends StatefulWidget {
  const BilingualLyricsView({
    super.key,
    required this.document,
    required this.activeIndex,
    required this.displayMode,
    this.onSeekToMs,
    this.maxHeight = 280,
    this.immersive = false,
  });

  final ParsedLyricsDocument document;
  final int activeIndex;
  final LyricsDisplayMode displayMode;
  final ValueChanged<int>? onSeekToMs;
  final double maxHeight;
  final bool immersive;

  @override
  State<BilingualLyricsView> createState() => _BilingualLyricsViewState();
}

class _BilingualLyricsViewState extends State<BilingualLyricsView> {
  final ScrollController _scrollController = ScrollController();
  List<GlobalKey> _lineKeys = const <GlobalKey>[];
  DateTime? _manualScrollUntil;
  double _lastViewportHeight = 320.0;
  bool _containerHovered = false;

  static const int _exactLayoutThreshold = 400;
  static const double _estimatedRowExtent = 78.0;
  static const Curve _fluidScrollCurve = Cubic(0.22, 1.0, 0.36, 1.0);

  @override
  void initState() {
    super.initState();
    _syncLineKeys(widget.document.lines.length);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _scrollToActiveLine(animate: false);
      }
    });
  }

  void _syncLineKeys(int count) {
    if (_lineKeys.length == count) return;
    _lineKeys = List<GlobalKey>.generate(count, (_) => GlobalKey());
  }

  @override
  void didUpdateWidget(BilingualLyricsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final lineCount = widget.document.lines.length;
    if (lineCount != _lineKeys.length) {
      _syncLineKeys(lineCount);
    }
    final shouldResync =
        widget.activeIndex != oldWidget.activeIndex ||
        widget.displayMode != oldWidget.displayMode ||
        widget.document != oldWidget.document;
    if (shouldResync && widget.activeIndex >= 0) {
      final manualLock = _manualScrollUntil;
      if (manualLock == null || DateTime.now().isAfter(manualLock)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _scrollToActiveLine(animate: true);
          }
        });
      }
    }
  }

  void _scrollToActiveLine({required bool animate}) {
    final idx = widget.activeIndex;
    final lineCount = widget.document.lines.length;
    if (idx < 0 || idx >= lineCount || !_scrollController.hasClients) {
      return;
    }

    final position = _scrollController.position;
    double? targetOffset;

    if (idx < _lineKeys.length && lineCount <= _exactLayoutThreshold) {
      final ro = _lineKeys[idx].currentContext?.findRenderObject();
      if (ro != null && ro.attached) {
        try {
          final viewport = RenderAbstractViewport.of(ro);
          targetOffset = viewport.getOffsetToReveal(ro, 0.5).offset;
        } catch (_) {
          targetOffset = null;
        }
      }
    }

    targetOffset ??=
        (idx * _estimatedRowExtent - _lastViewportHeight * 0.42);
    final clampedOffset = targetOffset.clamp(0.0, position.maxScrollExtent);

    if ((clampedOffset - position.pixels).abs() < 1.0) {
      return;
    }
    if (animate) {
      _scrollController.animateTo(
        clampedOffset,
        duration: const Duration(milliseconds: 460),
        curve: _fluidScrollCurve,
      );
    } else {
      _scrollController.jumpTo(clampedOffset);
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;
    final lines = widget.document.lines;

    if (lines.isEmpty) {
      final emptyColor = widget.immersive
          ? Colors.white.withValues(alpha: 0.65)
          : colorScheme.onSurfaceVariant;
      return SizedBox(
        height: 160,
        child: Center(
          child: Text(
            '当前曲目暂无内嵌或本地 .lrc 歌词',
            textAlign: TextAlign.center,
            style: AppTextStyle.callout.of(
              context,
              color: emptyColor,
            ),
          ),
        ),
      );
    }

    Widget buildLineItem(int index) {
      final line = lines[index];
      final isActive = index == widget.activeIndex;
      return KeyedSubtree(
        key: index < _lineKeys.length ? _lineKeys[index] : null,
        child: _BilingualLyricLineItem(
          line: line,
          isActive: isActive,
          displayMode: widget.displayMode,
          immersive: widget.immersive,
          onTap: widget.onSeekToMs == null
              ? null
              : () {
                  _manualScrollUntil = null;
                  widget.onSeekToMs!(line.timestampMs.toInt());
                },
        ),
      );
    }

    final thumbColor = (widget.immersive || isDark
            ? Colors.white
            : colorScheme.onSurface)
        .withValues(alpha: 0.22);

    final content = LayoutBuilder(
      builder: (context, constraints) {
        final fallbackHeight = widget.maxHeight.isFinite
            ? widget.maxHeight
            : 460.0;
        final viewportHeight = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : fallbackHeight;
        _lastViewportHeight = viewportHeight;
        final verticalPadding = widget.immersive
            ? math.max(96.0, viewportHeight * 0.42)
            : (viewportHeight * 0.36).clamp(16.0, 220.0);

        final Widget scrollable;
        if (lines.length <= _exactLayoutThreshold) {
          scrollable = SingleChildScrollView(
            controller: _scrollController,
            padding: EdgeInsets.symmetric(vertical: verticalPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < lines.length; i++) buildLineItem(i),
              ],
            ),
          );
        } else {
          scrollable = ListView.builder(
            controller: _scrollController,
            padding: EdgeInsets.symmetric(vertical: verticalPadding),
            itemCount: lines.length,
            itemBuilder: (_, index) => buildLineItem(index),
          );
        }

        final hiddenDefaultBar = ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
          child: scrollable,
        );

        final thinHoverScrollbar = RawScrollbar(
          controller: _scrollController,
          thumbVisibility: _containerHovered,
          thickness: 3.0,
          radius: const Radius.circular(999),
          crossAxisMargin: 2.0,
          mainAxisMargin: 28.0,
          fadeDuration: const Duration(milliseconds: 220),
          timeToFade: const Duration(milliseconds: 700),
          thumbColor: thumbColor,
          child: hiddenDefaultBar,
        );

        final maskedLyrics = ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (bounds) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0x00000000),
              Color(0xFF000000),
              Color(0xFF000000),
              Color(0x00000000),
            ],
            stops: [0.0, 0.12, 0.88, 1.0],
          ).createShader(bounds),
          child: thinHoverScrollbar,
        );

        return MouseRegion(
          onEnter: (_) => setState(() => _containerHovered = true),
          onExit: (_) => setState(() => _containerHovered = false),
          child: NotificationListener<UserScrollNotification>(
            onNotification: (notification) {
              if (notification.direction != ScrollDirection.idle) {
                _manualScrollUntil = DateTime.now().add(
                  const Duration(seconds: 4),
                );
              }
              return false;
            },
            child: RepaintBoundary(child: maskedLyrics),
          ),
        );
      },
    );

    if (widget.maxHeight.isFinite) {
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: widget.maxHeight),
        child: content,
      );
    }
    return content;
  }
}

class _BilingualLyricLineItem extends StatefulWidget {
  const _BilingualLyricLineItem({
    required this.line,
    required this.isActive,
    required this.displayMode,
    required this.immersive,
    this.onTap,
  });

  final ParsedLyricLine line;
  final bool isActive;
  final LyricsDisplayMode displayMode;
  final bool immersive;
  final VoidCallback? onTap;

  @override
  State<_BilingualLyricLineItem> createState() =>
      _BilingualLyricLineItemState();
}

class _BilingualLyricLineItemState extends State<_BilingualLyricLineItem> {
  static const Curve _fluidCurve = Cubic(0.22, 1.0, 0.36, 1.0);
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;
    final hasTranslation =
        widget.line.translatedText != null &&
        widget.line.translatedText!.trim().isNotEmpty;

    final Color primaryColor = (widget.immersive || isDark)
        ? Colors.white
        : colorScheme.onSurface;
    final List<Shadow>? activeGlow = widget.isActive
        ? [
            Shadow(
              color: (widget.immersive || isDark
                      ? Colors.white
                      : colorScheme.primary)
                  .withValues(alpha: (widget.immersive || isDark) ? 0.24 : 0.12),
              blurRadius: widget.immersive ? 16 : 14,
            ),
          ]
        : null;

    final TextStyle primaryStyle = widget.immersive
        ? AppTextStyle.custom(
            context,
            size: 30,
            leading: 38,
            weight: FontWeight.w700,
            color: primaryColor,
          ).copyWith(shadows: activeGlow)
        : AppTextStyle.custom(
            context,
            size: 24,
            leading: 32,
            weight: FontWeight.w700,
            color: primaryColor,
          ).copyWith(shadows: activeGlow);

    final bool translationOnly =
        widget.displayMode == LyricsDisplayMode.translationOnly;
    final TextStyle translationStyle = widget.immersive
        ? AppTextStyle.custom(
            context,
            size: translationOnly ? 28 : 18,
            leading: translationOnly ? 36 : 26,
            weight: translationOnly ? FontWeight.w700 : FontWeight.w500,
            color: Colors.white.withValues(alpha: translationOnly ? 1.0 : 0.80),
          ).copyWith(shadows: translationOnly ? activeGlow : null)
        : AppTextStyle.custom(
            context,
            size: translationOnly ? 23 : 15.5,
            leading: translationOnly ? 31 : 22,
            weight: translationOnly ? FontWeight.w700 : FontWeight.w500,
            color: primaryColor.withValues(alpha: translationOnly ? 1.0 : 0.80),
          ).copyWith(shadows: translationOnly ? activeGlow : null);

    final double inactiveOpacity = (widget.immersive || isDark) ? 0.42 : 0.46;
    final double targetOpacity = widget.isActive
        ? 1.0
        : (_hovered ? 0.74 : inactiveOpacity);
    final double targetScale = widget.isActive
        ? 1.0
        : (widget.immersive ? 0.88 : 0.87);

    final Color hoverFill = _pressed
        ? (widget.immersive || isDark ? Colors.white : colorScheme.onSurface)
              .withValues(alpha: 0.08)
        : (_hovered
              ? (widget.immersive || isDark
                        ? Colors.white
                        : colorScheme.onSurface)
                    .withValues(alpha: 0.045)
              : const Color(0x00000000));

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: widget.immersive ? 8 : 2,
        vertical: widget.immersive ? 4 : 2,
      ),
      child: MouseRegion(
        cursor: widget.onTap != null
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: widget.onTap == null
              ? null
              : (_) => setState(() => _pressed = true),
          onTapUp: widget.onTap == null
              ? null
              : (_) => setState(() => _pressed = false),
          onTapCancel: widget.onTap == null
              ? null
              : () => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            decoration: ShapeDecoration(
              color: hoverFill,
              shape: AppShape.control,
            ),
            padding: EdgeInsets.symmetric(
              horizontal: widget.immersive ? 16 : 14,
              vertical: widget.immersive ? 12 : 10,
            ),
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 360),
              curve: _fluidCurve,
              opacity: targetOpacity,
              child: AnimatedScale(
                duration: const Duration(milliseconds: 380),
                curve: _fluidCurve,
                alignment: Alignment.centerLeft,
                scale: targetScale,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.displayMode !=
                            LyricsDisplayMode.translationOnly ||
                        !hasTranslation)
                      Text(
                        widget.line.originalText,
                        style: primaryStyle,
                      ),
                    if (widget.displayMode == LyricsDisplayMode.bilingual &&
                        hasTranslation)
                      SizedBox(height: widget.immersive ? 5 : 4),
                    if (widget.displayMode != LyricsDisplayMode.originalOnly &&
                        hasTranslation)
                      Text(
                        widget.line.translatedText!,
                        style: translationStyle,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
