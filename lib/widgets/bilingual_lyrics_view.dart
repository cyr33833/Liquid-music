import 'package:flutter/material.dart' show Theme;
import 'package:flutter/widgets.dart';
import 'package:rust_core/rust_core.dart';

import '../providers/theme_provider.dart';
import '../ui/ui.dart';

/// Real-time synchronized bilingual lyrics view (`docs/FEATURE_SPEC.md`):
/// - Renders parsed LRC lines in [LyricsDisplayMode.bilingual],
///   [LyricsDisplayMode.originalOnly], or [LyricsDisplayMode.translationOnly].
/// - Highlights the active timestamped line (`[activeIndex]`) and smoothly
///   scrolls it into focus.
/// - Tapping any line invokes [onSeekToMs] to jump playback to that timestamp.
class BilingualLyricsView extends StatefulWidget {
  const BilingualLyricsView({
    super.key,
    required this.document,
    required this.activeIndex,
    required this.displayMode,
    this.onSeekToMs,
    this.maxHeight = 280,
  });

  final ParsedLyricsDocument document;
  final int activeIndex;
  final LyricsDisplayMode displayMode;
  final ValueChanged<int>? onSeekToMs;
  final double maxHeight;

  @override
  State<BilingualLyricsView> createState() => _BilingualLyricsViewState();
}

class _BilingualLyricsViewState extends State<BilingualLyricsView> {
  final ScrollController _scrollController = ScrollController();
  static const double _estimatedRowExtent = 74.0;

  @override
  void didUpdateWidget(BilingualLyricsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.activeIndex != oldWidget.activeIndex &&
        widget.activeIndex >= 0 &&
        _scrollController.hasClients) {
      final targetOffset =
          (widget.activeIndex * _estimatedRowExtent -
                  widget.maxHeight * 0.32)
              .clamp(0.0, _scrollController.position.maxScrollExtent);
      _scrollController.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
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
      return SizedBox(
        height: 120,
        child: Center(
          child: Text(
            '当前曲目暂无内嵌或本地 .lrc 歌词',
            style: AppTextStyle.subheadline.of(
              context,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: widget.maxHeight),
      child: RepaintBoundary(
        child: ListView.builder(
          controller: _scrollController,
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: lines.length,
          itemBuilder: (context, index) {
            final line = lines[index];
            final isActive = index == widget.activeIndex;
            return _BilingualLyricLineItem(
              line: line,
              isActive: isActive,
              displayMode: widget.displayMode,
              onTap: widget.onSeekToMs == null
                  ? null
                  : () => widget.onSeekToMs!(line.timestampMs.toInt()),
            );
          },
        ),
      ),
    );
  }
}

class _BilingualLyricLineItem extends StatelessWidget {
  const _BilingualLyricLineItem({
    required this.line,
    required this.isActive,
    required this.displayMode,
    this.onTap,
  });

  final ParsedLyricLine line;
  final bool isActive;
  final LyricsDisplayMode displayMode;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final activeFill = SurfaceLevel.block.colorOf(colorScheme);
    final hasTranslation =
        line.translatedText != null && line.translatedText!.trim().isNotEmpty;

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
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        selected: isActive,
        onPressed: onTap,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (line.rawTimestampTag.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  line.rawTimestampTag,
                  style: AppTextStyle.caption2.of(
                    context,
                    emphasized: isActive,
                    color: isActive
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant.opacity50,
                  ),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (displayMode != LyricsDisplayMode.translationOnly ||
                      !hasTranslation)
                    Text(
                      line.originalText,
                      style:
                          (isActive ? AppTextStyle.title3 : AppTextStyle.body)
                              .of(
                                context,
                                emphasized: isActive,
                                color: primaryTextColor,
                              ),
                    ),
                  if (displayMode == LyricsDisplayMode.bilingual &&
                      hasTranslation)
                    const SizedBox(height: 3),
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
                                    displayMode ==
                                        LyricsDisplayMode.translationOnly
                                    ? primaryTextColor
                                    : secondaryTextColor,
                              ),
                    ),
                ],
              ),
            ),
            if (isActive) ...[
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: GlyphIcon(
                  AppGlyphs.equalizer,
                  size: 16,
                  color: colorScheme.primary,
                  fill: 1.0,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
