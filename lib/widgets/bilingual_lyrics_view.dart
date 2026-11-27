import 'dart:math' as math;

import 'package:flutter/material.dart' show Colors, Theme;
import 'package:flutter/rendering.dart'
    show RenderAbstractViewport, ScrollDirection;
import 'package:flutter/widgets.dart';
import 'package:rust_core/rust_core.dart';

import '../providers/theme_provider.dart';
import '../ui/ui.dart';

/// Real-time synchronized bilingual lyrics view (`docs/FEATURE_SPEC.md`):
/// - Renders parsed LRC lines cleanly without timestamps or equalizer clutter.
/// - Automatically scrolls and centers the active playing line in the viewport.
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
  static const int _exactLayoutThreshold = 400;
  static const double _estimatedRowExtent = 78.0;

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
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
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

        return NotificationListener<UserScrollNotification>(
          onNotification: (notification) {
            if (notification.direction != ScrollDirection.idle) {
              _manualScrollUntil = DateTime.now().add(
                const Duration(seconds: 4),
              );
            }
            return false;
          },
          child: RepaintBoundary(child: scrollable),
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

class _BilingualLyricLineItem extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final hasTranslation =
        line.translatedText != null && line.translatedText!.trim().isNotEmpty;

    if (immersive) {
      final primaryStyle = AppTextStyle.custom(
        context,
        size: 27,
        leading: 35,
        weight: FontWeight.w700,
        color: Colors.white,
      );
      final translationStyle = AppTextStyle.custom(
        context,
        size: displayMode == LyricsDisplayMode.translationOnly ? 26 : 17,
        leading: displayMode == LyricsDisplayMode.translationOnly ? 34 : 24,
        weight: displayMode == LyricsDisplayMode.translationOnly
            ? FontWeight.w700
            : FontWeight.w500,
        color: Colors.white.withValues(
          alpha: displayMode == LyricsDisplayMode.translationOnly ? 1.0 : 0.80,
        ),
      );

      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: PressSurface(
          fill: const Color(0x00000000),
          shape: AppShape.lg,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          onPressed: onTap,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            opacity: isActive ? 1.0 : 0.36,
            child: AnimatedScale(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              alignment: Alignment.centerLeft,
              scale: isActive ? 1.0 : 0.91,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (displayMode != LyricsDisplayMode.translationOnly ||
                      !hasTranslation)
                    Text(
                      line.originalText,
                      style: primaryStyle,
                    ),
                  if (displayMode == LyricsDisplayMode.bilingual &&
                      hasTranslation)
                    const SizedBox(height: 5),
                  if (displayMode != LyricsDisplayMode.originalOnly &&
                      hasTranslation)
                    Text(
                      line.translatedText!,
                      style: translationStyle,
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final activeFill = SurfaceLevel.block.colorOf(colorScheme);
    final primaryTextColor = isActive
        ? colorScheme.onSurface
        : colorScheme.onSurface.opacity42;
    final secondaryTextColor = isActive
        ? colorScheme.primary
        : colorScheme.onSurfaceVariant.opacity60;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: PressSurface(
        fill: isActive ? activeFill : const Color(0x00000000),
        shape: AppShape.md,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        selected: isActive,
        onPressed: onTap,
        child: AnimatedScale(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: Alignment.centerLeft,
          scale: isActive ? 1.0 : 0.96,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (displayMode != LyricsDisplayMode.translationOnly ||
                  !hasTranslation)
                Text(
                  line.originalText,
                  style:
                      (isActive ? AppTextStyle.title3 : AppTextStyle.body).of(
                        context,
                        emphasized: isActive,
                        color: primaryTextColor,
                      ),
                ),
              if (displayMode == LyricsDisplayMode.bilingual && hasTranslation)
                const SizedBox(height: 4),
              if (displayMode != LyricsDisplayMode.originalOnly &&
                  hasTranslation)
                Text(
                  line.translatedText!,
                  style:
                      (displayMode == LyricsDisplayMode.translationOnly
                              ? (isActive
                                    ? AppTextStyle.title3
                                    : AppTextStyle.body)
                              : AppTextStyle.subheadline)
                          .of(
                            context,
                            emphasized: isActive,
                            color:
                                displayMode == LyricsDisplayMode.translationOnly
                                ? primaryTextColor
                                : secondaryTextColor,
                          ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
