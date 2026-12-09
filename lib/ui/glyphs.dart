import 'dart:math' as math;

import 'package:flutter/material.dart' show Theme;
import 'package:flutter/widgets.dart';

/// Vector glyph rendering engine on a 24x24 dp grid (`docs/DESIGN_SYSTEM.md`).
/// Every icon in `lib/` is a [Glyph] rendered by [GlyphIcon] or [AnimatedGlyph],
/// never a Material icon font (`Icons.*`).
enum GlyphId {
  library,
  playlists,
  stats,
  settings,
  play,
  pause,
  skipNext,
  skipPrevious,
  shuffle,
  repeat,
  repeatOne,
  heart,
  search,
  translate,
  sparkles,
  folder,
  folderSearch,
  album,
  artist,
  sliders,
  check,
  chevronRight,
  chevronDown,
  close,
  warning,
  musicNote,
  equalizer,
  sidebar,
  pin,
  minimize,
  maximize,
  restore,
  expand,
  arrowLeft,
  arrowUp,
  plus,
  trash,
  volume,
  timer,
  refresh,
  lyrics,
}

@immutable
class Glyph {
  const Glyph(this.id, {this.matchTextDirection = false});

  final GlyphId id;
  final bool matchTextDirection;

  static const double defaultSize = 22.0;
  static const double baseStrokeWidth = 1.65;
}

abstract final class AppGlyphs {
  static const Glyph library = Glyph(GlyphId.library);
  static const Glyph playlists = Glyph(GlyphId.playlists);
  static const Glyph stats = Glyph(GlyphId.stats);
  static const Glyph settings = Glyph(GlyphId.settings);
  static const Glyph play = Glyph(GlyphId.play);
  static const Glyph pause = Glyph(GlyphId.pause);
  static const Glyph skipNext = Glyph(GlyphId.skipNext);
  static const Glyph skipPrevious = Glyph(GlyphId.skipPrevious);
  static const Glyph shuffle = Glyph(GlyphId.shuffle);
  static const Glyph repeat = Glyph(GlyphId.repeat);
  static const Glyph repeatOne = Glyph(GlyphId.repeatOne);
  static const Glyph heart = Glyph(GlyphId.heart);
  static const Glyph search = Glyph(GlyphId.search);
  static const Glyph translate = Glyph(GlyphId.translate);
  static const Glyph sparkles = Glyph(GlyphId.sparkles);
  static const Glyph folder = Glyph(GlyphId.folder);
  static const Glyph folderSearch = Glyph(GlyphId.folderSearch);
  static const Glyph album = Glyph(GlyphId.album);
  static const Glyph artist = Glyph(GlyphId.artist);
  static const Glyph sliders = Glyph(GlyphId.sliders);
  static const Glyph check = Glyph(GlyphId.check);
  static const Glyph chevronRight = Glyph(
    GlyphId.chevronRight,
    matchTextDirection: true,
  );
  static const Glyph chevronDown = Glyph(GlyphId.chevronDown);
  static const Glyph close = Glyph(GlyphId.close);
  static const Glyph warning = Glyph(GlyphId.warning);
  static const Glyph musicNote = Glyph(GlyphId.musicNote);
  static const Glyph equalizer = Glyph(GlyphId.equalizer);
  static const Glyph sidebar = Glyph(GlyphId.sidebar);
  static const Glyph pin = Glyph(GlyphId.pin);
  static const Glyph minimize = Glyph(GlyphId.minimize);
  static const Glyph maximize = Glyph(GlyphId.maximize);
  static const Glyph restore = Glyph(GlyphId.restore);
  static const Glyph expand = Glyph(GlyphId.expand);
  static const Glyph arrowLeft = Glyph(
    GlyphId.arrowLeft,
    matchTextDirection: true,
  );
  static const Glyph arrowUp = Glyph(GlyphId.arrowUp);
  static const Glyph plus = Glyph(GlyphId.plus);
  static const Glyph trash = Glyph(GlyphId.trash);
  static const Glyph volume = Glyph(GlyphId.volume);
  static const Glyph timer = Glyph(GlyphId.timer);
  static const Glyph refresh = Glyph(GlyphId.refresh);
  static const Glyph lyrics = Glyph(GlyphId.lyrics);
}

class GlyphIcon extends StatelessWidget {
  const GlyphIcon(
    this.glyph, {
    super.key,
    this.size,
    this.color,
    this.fill = 0.0,
    this.semanticLabel,
  });

  final Glyph glyph;
  final double? size;
  final Color? color;
  final double fill;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final iconTheme = IconTheme.of(context);
    final resolvedSize = size ?? iconTheme.size ?? Glyph.defaultSize;
    final resolvedColor =
        color ?? iconTheme.color ?? Theme.of(context).colorScheme.onSurface;
    final resolvedFill = (iconTheme.fill ?? fill).clamp(0.0, 1.0);

    final Widget icon = CustomPaint(
      size: Size.square(resolvedSize),
      painter: _GlyphPainter(
        glyph: glyph,
        color: resolvedColor,
        fill: resolvedFill,
      ),
    );

    if (semanticLabel == null) {
      return icon;
    }
    return Semantics(
      label: semanticLabel,
      child: icon,
    );
  }
}

class AnimatedGlyph extends StatelessWidget {
  const AnimatedGlyph(
    this.glyph, {
    super.key,
    required this.filled,
    this.size,
    this.color,
    this.duration = const Duration(milliseconds: 220),
  });

  final Glyph glyph;
  final bool filled;
  final double? size;
  final Color? color;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: filled ? 1.0 : 0.0),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, value, _) {
        final scale = 1.0 + 0.08 * math.sin(value * math.pi);
        return Transform.scale(
          scale: scale,
          child: GlyphIcon(
            glyph,
            size: size,
            color: color,
            fill: value,
          ),
        );
      },
    );
  }
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter({
    required this.glyph,
    required this.color,
    required this.fill,
  });

  final Glyph glyph;
  final Color color;
  final double fill;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 24.0;
    canvas.save();
    canvas.scale(scale, scale);

    final strokeWidth = Glyph.baseStrokeWidth + 0.1 * fill;
    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fillPaint = Paint()
      ..color = color.withValues(
        alpha: (color.a * (0.18 + 0.82 * fill)).clamp(0.0, 1.0),
      )
      ..style = PaintingStyle.fill;

    switch (glyph.id) {
      case GlyphId.library:
        final rect1 = RSuperellipse.fromRectAndRadius(
          const Rect.fromLTWH(3.5, 4.5, 7.0, 7.0),
          const Radius.circular(2.4),
        );
        final rect2 = RSuperellipse.fromRectAndRadius(
          const Rect.fromLTWH(13.5, 4.5, 7.0, 7.0),
          const Radius.circular(2.4),
        );
        final rect3 = RSuperellipse.fromRectAndRadius(
          const Rect.fromLTWH(3.5, 13.5, 7.0, 7.0),
          const Radius.circular(2.4),
        );
        final rect4 = RSuperellipse.fromRectAndRadius(
          const Rect.fromLTWH(13.5, 13.5, 7.0, 7.0),
          const Radius.circular(2.4),
        );
        if (fill > 0.05) {
          canvas.drawRSuperellipse(rect1, fillPaint);
          canvas.drawRSuperellipse(rect2, fillPaint);
          canvas.drawRSuperellipse(rect3, fillPaint);
          canvas.drawRSuperellipse(rect4, fillPaint);
        }
        canvas.drawRSuperellipse(rect1, strokePaint);
        canvas.drawRSuperellipse(rect2, strokePaint);
        canvas.drawRSuperellipse(rect3, strokePaint);
        canvas.drawRSuperellipse(rect4, strokePaint);

      case GlyphId.playlists:
        canvas.drawLine(
          const Offset(4, 6.5),
          const Offset(15, 6.5),
          strokePaint,
        );
        canvas.drawLine(
          const Offset(4, 12),
          const Offset(13, 12),
          strokePaint,
        );
        canvas.drawLine(
          const Offset(4, 17.5),
          const Offset(11, 17.5),
          strokePaint,
        );
        canvas.drawCircle(
          const Offset(16.5, 16.5),
          2.6,
          fill > 0.3 ? fillPaint : strokePaint,
        );
        canvas.drawCircle(const Offset(16.5, 16.5), 2.6, strokePaint);
        canvas.drawLine(
          const Offset(19.1, 16.5),
          const Offset(19.1, 8.0),
          strokePaint,
        );
        canvas.drawLine(
          const Offset(19.1, 8.0),
          const Offset(21.2, 9.5),
          strokePaint,
        );

      case GlyphId.stats:
        final bar1 = RSuperellipse.fromRectAndRadius(
          const Rect.fromLTWH(4.0, 12.5, 3.6, 7.5),
          const Radius.circular(1.5),
        );
        final bar2 = RSuperellipse.fromRectAndRadius(
          const Rect.fromLTWH(10.2, 5.5, 3.6, 14.5),
          const Radius.circular(1.5),
        );
        final bar3 = RSuperellipse.fromRectAndRadius(
          const Rect.fromLTWH(16.4, 9.0, 3.6, 11.0),
          const Radius.circular(1.5),
        );
        if (fill > 0.05) {
          canvas.drawRSuperellipse(bar1, fillPaint);
          canvas.drawRSuperellipse(bar2, fillPaint);
          canvas.drawRSuperellipse(bar3, fillPaint);
        }
        canvas.drawRSuperellipse(bar1, strokePaint);
        canvas.drawRSuperellipse(bar2, strokePaint);
        canvas.drawRSuperellipse(bar3, strokePaint);

      case GlyphId.settings:
        canvas.drawCircle(const Offset(12, 12), 3.4, strokePaint);
        if (fill > 0.1) {
          canvas.drawCircle(const Offset(12, 12), 2.2 * fill, fillPaint);
        }
        canvas.drawCircle(const Offset(12, 12), 7.8, strokePaint);
        for (var i = 0; i < 6; i++) {
          final angle = i * math.pi / 3;
          final p1 = Offset(
            12 + 7.8 * math.cos(angle),
            12 + 7.8 * math.sin(angle),
          );
          final p2 = Offset(
            12 + 9.8 * math.cos(angle),
            12 + 9.8 * math.sin(angle),
          );
          canvas.drawLine(p1, p2, strokePaint);
        }

      case GlyphId.play:
        final path = Path()
          ..moveTo(7.5, 5.2)
          ..lineTo(18.8, 12.0)
          ..lineTo(7.5, 18.8)
          ..close();
        if (fill > 0.05) {
          canvas.drawPath(path, fillPaint);
        }
        canvas.drawPath(path, strokePaint);

      case GlyphId.pause:
        final left = RSuperellipse.fromRectAndRadius(
          const Rect.fromLTWH(6.5, 5.2, 3.8, 13.6),
          const Radius.circular(1.6),
        );
        final right = RSuperellipse.fromRectAndRadius(
          const Rect.fromLTWH(13.7, 5.2, 3.8, 13.6),
          const Radius.circular(1.6),
        );
        if (fill > 0.05) {
          canvas.drawRSuperellipse(left, fillPaint);
          canvas.drawRSuperellipse(right, fillPaint);
        }
        canvas.drawRSuperellipse(left, strokePaint);
        canvas.drawRSuperellipse(right, strokePaint);

      case GlyphId.skipNext:
        final path = Path()
          ..moveTo(5.5, 6.0)
          ..lineTo(14.8, 12.0)
          ..lineTo(5.5, 18.0)
          ..close();
        if (fill > 0.05) {
          canvas.drawPath(path, fillPaint);
        }
        canvas.drawPath(path, strokePaint);
        canvas.drawLine(
          const Offset(18.2, 6.2),
          const Offset(18.2, 17.8),
          strokePaint,
        );

      case GlyphId.skipPrevious:
        final path = Path()
          ..moveTo(18.5, 6.0)
          ..lineTo(9.2, 12.0)
          ..lineTo(18.5, 18.0)
          ..close();
        if (fill > 0.05) {
          canvas.drawPath(path, fillPaint);
        }
        canvas.drawPath(path, strokePaint);
        canvas.drawLine(
          const Offset(5.8, 6.2),
          const Offset(5.8, 17.8),
          strokePaint,
        );

      case GlyphId.shuffle:
        final path = Path()
          ..moveTo(4.0, 7.5)
          ..cubicTo(10.0, 7.5, 12.0, 16.5, 19.8, 16.5)
          ..moveTo(4.0, 16.5)
          ..cubicTo(10.0, 16.5, 12.0, 7.5, 19.8, 7.5);
        canvas.drawPath(path, strokePaint);
        final topArrow = Path()
          ..moveTo(17.2, 5.0)
          ..lineTo(19.8, 7.5)
          ..lineTo(17.2, 10.0);
        canvas.drawPath(topArrow, strokePaint);
        final bottomArrow = Path()
          ..moveTo(17.2, 14.0)
          ..lineTo(19.8, 16.5)
          ..lineTo(17.2, 19.0);
        canvas.drawPath(bottomArrow, strokePaint);

      case GlyphId.repeat:
        final topLoop = Path()
          ..moveTo(3.0, 11.0)
          ..lineTo(3.0, 10.0)
          ..arcToPoint(
            const Offset(7.0, 6.0),
            radius: const Radius.circular(4.0),
          )
          ..lineTo(21.0, 6.0);
        canvas.drawPath(topLoop, strokePaint);
        final topChevron = Path()
          ..moveTo(17.0, 2.5)
          ..lineTo(21.0, 6.0)
          ..lineTo(17.0, 9.5);
        canvas.drawPath(topChevron, strokePaint);

        final bottomLoop = Path()
          ..moveTo(21.0, 13.0)
          ..lineTo(21.0, 14.0)
          ..arcToPoint(
            const Offset(17.0, 18.0),
            radius: const Radius.circular(4.0),
          )
          ..lineTo(3.0, 18.0);
        canvas.drawPath(bottomLoop, strokePaint);
        final bottomChevron = Path()
          ..moveTo(7.0, 21.5)
          ..lineTo(3.0, 18.0)
          ..lineTo(7.0, 14.5);
        canvas.drawPath(bottomChevron, strokePaint);

      case GlyphId.repeatOne:
        final topLoop = Path()
          ..moveTo(3.0, 11.0)
          ..lineTo(3.0, 10.0)
          ..arcToPoint(
            const Offset(7.0, 6.0),
            radius: const Radius.circular(4.0),
          )
          ..lineTo(21.0, 6.0);
        canvas.drawPath(topLoop, strokePaint);
        final topChevron = Path()
          ..moveTo(17.0, 2.5)
          ..lineTo(21.0, 6.0)
          ..lineTo(17.0, 9.5);
        canvas.drawPath(topChevron, strokePaint);

        final bottomLoop = Path()
          ..moveTo(21.0, 13.0)
          ..lineTo(21.0, 14.0)
          ..arcToPoint(
            const Offset(17.0, 18.0),
            radius: const Radius.circular(4.0),
          )
          ..lineTo(3.0, 18.0);
        canvas.drawPath(bottomLoop, strokePaint);
        final bottomChevron = Path()
          ..moveTo(7.0, 21.5)
          ..lineTo(3.0, 18.0)
          ..lineTo(7.0, 14.5);
        canvas.drawPath(bottomChevron, strokePaint);

        final oneGlyph = Path()
          ..moveTo(10.8, 10.2)
          ..lineTo(12.2, 9.4)
          ..lineTo(12.2, 14.6)
          ..moveTo(10.8, 14.6)
          ..lineTo(13.6, 14.6);
        canvas.drawPath(oneGlyph, strokePaint);

      case GlyphId.heart:
        final path = Path()
          ..moveTo(12.0, 19.6)
          ..cubicTo(6.0, 15.2, 3.5, 11.5, 3.5, 8.4)
          ..cubicTo(3.5, 5.8, 5.6, 4.2, 8.0, 4.2)
          ..cubicTo(9.7, 4.2, 11.1, 5.1, 12.0, 6.5)
          ..cubicTo(12.9, 5.1, 14.3, 4.2, 16.0, 4.2)
          ..cubicTo(18.4, 4.2, 20.5, 5.8, 20.5, 8.4)
          ..cubicTo(20.5, 11.5, 18.0, 15.2, 12.0, 19.6)
          ..close();
        if (fill > 0.05) {
          canvas.drawPath(path, fillPaint);
        }
        canvas.drawPath(path, strokePaint);

      case GlyphId.search:
        canvas.drawCircle(const Offset(10.8, 10.8), 6.0, strokePaint);
        canvas.drawLine(
          const Offset(15.2, 15.2),
          const Offset(19.8, 19.8),
          strokePaint,
        );

      case GlyphId.translate:
        canvas.drawLine(
          const Offset(3.5, 6.5),
          const Offset(13.5, 6.5),
          strokePaint,
        );
        canvas.drawLine(
          const Offset(8.5, 4.2),
          const Offset(8.5, 6.5),
          strokePaint,
        );
        final path = Path()
          ..moveTo(5.5, 6.5)
          ..cubicTo(5.5, 11.5, 9.0, 14.5, 12.5, 16.0)
          ..moveTo(11.5, 6.5)
          ..cubicTo(10.5, 11.0, 8.0, 14.2, 4.2, 16.0)
          ..moveTo(13.5, 19.5)
          ..lineTo(16.8, 11.0)
          ..lineTo(20.2, 19.5)
          ..moveTo(14.6, 16.8)
          ..lineTo(19.0, 16.8);
        canvas.drawPath(path, strokePaint);

      case GlyphId.sparkles:
        final star = Path()
          ..moveTo(12.0, 3.5)
          ..quadraticBezierTo(12.5, 11.5, 20.5, 12.0)
          ..quadraticBezierTo(12.5, 12.5, 12.0, 20.5)
          ..quadraticBezierTo(11.5, 12.5, 3.5, 12.0)
          ..quadraticBezierTo(11.5, 11.5, 12.0, 3.5)
          ..close();
        if (fill > 0.05) {
          canvas.drawPath(star, fillPaint);
        }
        canvas.drawPath(star, strokePaint);

      case GlyphId.folder:
        final folderPath = Path()
          ..moveTo(2.5, 7.0)
          ..quadraticBezierTo(2.5, 5.0, 4.5, 5.0)
          ..lineTo(8.5, 5.0)
          ..quadraticBezierTo(9.4, 5.0, 10.0, 5.8)
          ..lineTo(11.3, 7.4)
          ..quadraticBezierTo(11.9, 8.0, 12.7, 8.0)
          ..lineTo(19.5, 8.0)
          ..quadraticBezierTo(21.5, 8.0, 21.5, 10.0)
          ..lineTo(21.5, 17.5)
          ..quadraticBezierTo(21.5, 19.5, 19.5, 19.5)
          ..lineTo(4.5, 19.5)
          ..quadraticBezierTo(2.5, 19.5, 2.5, 17.5)
          ..close();
        if (fill > 0.05) {
          canvas.drawPath(folderPath, fillPaint);
        }
        canvas.drawPath(folderPath, strokePaint);

      case GlyphId.folderSearch:
        final openFolder = Path()
          ..moveTo(10.5, 19.5)
          ..lineTo(4.5, 19.5)
          ..quadraticBezierTo(2.5, 19.5, 2.5, 17.5)
          ..lineTo(2.5, 7.0)
          ..quadraticBezierTo(2.5, 5.0, 4.5, 5.0)
          ..lineTo(8.5, 5.0)
          ..quadraticBezierTo(9.4, 5.0, 10.0, 5.8)
          ..lineTo(11.3, 7.4)
          ..quadraticBezierTo(11.9, 8.0, 12.7, 8.0)
          ..lineTo(19.5, 8.0)
          ..quadraticBezierTo(21.5, 8.0, 21.5, 10.0)
          ..lineTo(21.5, 11.2);
        canvas.drawPath(openFolder, strokePaint);
        canvas.drawCircle(const Offset(16.8, 16.0), 3.1, strokePaint);
        canvas.drawLine(
          const Offset(19.1, 18.3),
          const Offset(21.5, 20.7),
          strokePaint,
        );

      case GlyphId.album:
        canvas.drawCircle(const Offset(12, 12), 8.2, strokePaint);
        if (fill > 0.05) {
          canvas.drawCircle(const Offset(12, 12), 8.2, fillPaint);
        }
        canvas.drawCircle(const Offset(12, 12), 2.4, strokePaint);

      case GlyphId.artist:
        canvas.drawCircle(const Offset(12, 8.2), 3.6, strokePaint);
        if (fill > 0.05) {
          canvas.drawCircle(const Offset(12, 8.2), 3.6, fillPaint);
        }
        final shoulders = Path()
          ..moveTo(5.2, 19.2)
          ..cubicTo(5.5, 15.0, 18.5, 15.0, 18.8, 19.2);
        canvas.drawPath(shoulders, strokePaint);

      case GlyphId.sliders:
        // Top track + knob at x = 9
        canvas.drawLine(
          const Offset(4.0, 7.0),
          const Offset(7.0, 7.0),
          strokePaint,
        );
        canvas.drawLine(
          const Offset(11.0, 7.0),
          const Offset(20.0, 7.0),
          strokePaint,
        );
        if (fill > 0.05) {
          canvas.drawCircle(const Offset(9.0, 7.0), 2.0, fillPaint);
        }
        canvas.drawCircle(const Offset(9.0, 7.0), 2.0, strokePaint);
        // Middle track + knob at x = 15
        canvas.drawLine(
          const Offset(4.0, 12.0),
          const Offset(13.0, 12.0),
          strokePaint,
        );
        canvas.drawLine(
          const Offset(17.0, 12.0),
          const Offset(20.0, 12.0),
          strokePaint,
        );
        if (fill > 0.05) {
          canvas.drawCircle(const Offset(15.0, 12.0), 2.0, fillPaint);
        }
        canvas.drawCircle(const Offset(15.0, 12.0), 2.0, strokePaint);
        // Bottom track + knob at x = 11
        canvas.drawLine(
          const Offset(4.0, 17.0),
          const Offset(9.0, 17.0),
          strokePaint,
        );
        canvas.drawLine(
          const Offset(13.0, 17.0),
          const Offset(20.0, 17.0),
          strokePaint,
        );
        if (fill > 0.05) {
          canvas.drawCircle(const Offset(11.0, 17.0), 2.0, fillPaint);
        }
        canvas.drawCircle(const Offset(11.0, 17.0), 2.0, strokePaint);

      case GlyphId.check:
        final path = Path()
          ..moveTo(5.5, 12.5)
          ..lineTo(10.0, 17.0)
          ..lineTo(18.8, 7.5);
        canvas.drawPath(path, strokePaint);

      case GlyphId.chevronRight:
        final path = Path()
          ..moveTo(9.0, 6.0)
          ..lineTo(15.0, 12.0)
          ..lineTo(9.0, 18.0);
        canvas.drawPath(path, strokePaint);

      case GlyphId.chevronDown:
        final path = Path()
          ..moveTo(6.0, 9.0)
          ..lineTo(12.0, 15.0)
          ..lineTo(18.0, 9.0);
        canvas.drawPath(path, strokePaint);

      case GlyphId.close:
        canvas.drawLine(
          const Offset(6.5, 6.5),
          const Offset(17.5, 17.5),
          strokePaint,
        );
        canvas.drawLine(
          const Offset(17.5, 6.5),
          const Offset(6.5, 17.5),
          strokePaint,
        );

      case GlyphId.warning:
        final triangle = Path()
          ..moveTo(12.0, 4.2)
          ..lineTo(20.2, 18.8)
          ..lineTo(3.8, 18.8)
          ..close();
        if (fill > 0.05) {
          canvas.drawPath(triangle, fillPaint);
        }
        canvas.drawPath(triangle, strokePaint);
        canvas.drawLine(
          const Offset(12.0, 9.5),
          const Offset(12.0, 13.8),
          strokePaint,
        );
        canvas.drawCircle(const Offset(12.0, 16.4), 0.9, strokePaint);

      case GlyphId.musicNote:
        canvas.drawCircle(const Offset(8.5, 17.2), 2.8, strokePaint);
        if (fill > 0.05) {
          canvas.drawCircle(const Offset(8.5, 17.2), 2.8, fillPaint);
        }
        final stem = Path()
          ..moveTo(11.3, 17.2)
          ..lineTo(11.3, 5.5)
          ..lineTo(18.2, 7.4)
          ..lineTo(18.2, 11.0)
          ..lineTo(11.3, 9.2);
        canvas.drawPath(stem, strokePaint);

      case GlyphId.equalizer:
        canvas.drawLine(
          const Offset(5.5, 15.5),
          const Offset(5.5, 8.5),
          strokePaint,
        );
        canvas.drawLine(
          const Offset(9.8, 18.5),
          const Offset(9.8, 5.5),
          strokePaint,
        );
        canvas.drawLine(
          const Offset(14.2, 16.5),
          const Offset(14.2, 7.5),
          strokePaint,
        );
        canvas.drawLine(
          const Offset(18.5, 14.5),
          const Offset(18.5, 9.5),
          strokePaint,
        );

      case GlyphId.sidebar:
        final outer = RSuperellipse.fromRectAndRadius(
          const Rect.fromLTWH(3.5, 4.5, 17.0, 15.0),
          const Radius.circular(3.5),
        );
        canvas.drawRSuperellipse(outer, strokePaint);
        canvas.drawLine(
          const Offset(9.5, 4.5),
          const Offset(9.5, 19.5),
          strokePaint,
        );
        canvas.drawLine(
          const Offset(5.8, 8.8),
          const Offset(7.2, 8.8),
          strokePaint,
        );
        canvas.drawLine(
          const Offset(5.8, 12.2),
          const Offset(7.2, 12.2),
          strokePaint,
        );

      case GlyphId.pin:
        final head = RSuperellipse.fromRectAndRadius(
          const Rect.fromLTWH(7.5, 4.2, 9.0, 4.0),
          const Radius.circular(1.5),
        );
        if (fill > 0.05) {
          canvas.drawRSuperellipse(head, fillPaint);
        }
        canvas.drawRSuperellipse(head, strokePaint);
        final body = Path()
          ..moveTo(9.0, 8.2)
          ..lineTo(7.2, 13.8)
          ..lineTo(16.8, 13.8)
          ..lineTo(15.0, 8.2);
        if (fill > 0.05) {
          canvas.drawPath(body, fillPaint);
        }
        canvas.drawPath(body, strokePaint);
        canvas.drawLine(
          const Offset(12.0, 13.8),
          const Offset(12.0, 20.0),
          strokePaint,
        );

      case GlyphId.minimize:
        canvas.drawLine(
          const Offset(6.0, 12.0),
          const Offset(18.0, 12.0),
          strokePaint,
        );

      case GlyphId.maximize:
        final box = RSuperellipse.fromRectAndRadius(
          const Rect.fromLTWH(6.2, 6.2, 11.6, 11.6),
          const Radius.circular(2.4),
        );
        canvas.drawRSuperellipse(box, strokePaint);

      case GlyphId.restore:
        final frontBox = RSuperellipse.fromRectAndRadius(
          const Rect.fromLTWH(5.5, 8.5, 10.0, 10.0),
          const Radius.circular(2.0),
        );
        canvas.drawRSuperellipse(frontBox, strokePaint);
        final backPeek = Path()
          ..moveTo(8.5, 8.5)
          ..lineTo(8.5, 7.2)
          ..quadraticBezierTo(8.5, 5.5, 10.2, 5.5)
          ..lineTo(16.8, 5.5)
          ..quadraticBezierTo(18.5, 5.5, 18.5, 7.2)
          ..lineTo(18.5, 13.8)
          ..quadraticBezierTo(18.5, 15.5, 16.8, 15.5)
          ..lineTo(15.5, 15.5);
        canvas.drawPath(backPeek, strokePaint);

      case GlyphId.expand:
        final topRight = Path()
          ..moveTo(14.5, 3.5)
          ..lineTo(20.5, 3.5)
          ..lineTo(20.5, 9.5);
        canvas.drawPath(topRight, strokePaint);
        canvas.drawLine(
          const Offset(20.5, 3.5),
          const Offset(13.8, 10.2),
          strokePaint,
        );
        final bottomLeft = Path()
          ..moveTo(9.5, 20.5)
          ..lineTo(3.5, 20.5)
          ..lineTo(3.5, 14.5);
        canvas.drawPath(bottomLeft, strokePaint);
        canvas.drawLine(
          const Offset(3.5, 20.5),
          const Offset(10.2, 13.8),
          strokePaint,
        );

      case GlyphId.arrowLeft:
        canvas.drawLine(
          const Offset(18.5, 12.0),
          const Offset(5.8, 12.0),
          strokePaint,
        );
        final tip = Path()
          ..moveTo(10.8, 6.8)
          ..lineTo(5.6, 12.0)
          ..lineTo(10.8, 17.2);
        canvas.drawPath(tip, strokePaint);

      case GlyphId.arrowUp:
        canvas.drawLine(
          const Offset(12.0, 18.5),
          const Offset(12.0, 5.5),
          strokePaint,
        );
        final upTip = Path()
          ..moveTo(6.8, 10.7)
          ..lineTo(12.0, 5.5)
          ..lineTo(17.2, 10.7);
        canvas.drawPath(upTip, strokePaint);

      case GlyphId.plus:
        canvas.drawLine(
          const Offset(12.0, 5.5),
          const Offset(12.0, 18.5),
          strokePaint,
        );
        canvas.drawLine(
          const Offset(5.5, 12.0),
          const Offset(18.5, 12.0),
          strokePaint,
        );

      case GlyphId.trash:
        canvas.drawLine(
          const Offset(4.8, 7.2),
          const Offset(19.2, 7.2),
          strokePaint,
        );
        canvas.drawLine(
          const Offset(9.5, 4.6),
          const Offset(14.5, 4.6),
          strokePaint,
        );
        final bin = RSuperellipse.fromRectAndRadius(
          const Rect.fromLTWH(6.8, 7.2, 10.4, 12.2),
          const Radius.circular(2.4),
        );
        canvas.drawRSuperellipse(bin, strokePaint);
        canvas.drawLine(
          const Offset(10.0, 10.5),
          const Offset(10.0, 16.0),
          strokePaint,
        );
        canvas.drawLine(
          const Offset(14.0, 10.5),
          const Offset(14.0, 16.0),
          strokePaint,
        );

      case GlyphId.volume:
        final cone = Path()
          ..moveTo(4.5, 9.5)
          ..lineTo(8.5, 9.5)
          ..lineTo(13.5, 5.5)
          ..lineTo(13.5, 18.5)
          ..lineTo(8.5, 14.5)
          ..lineTo(4.5, 14.5)
          ..close();
        if (fill > 0.05) {
          canvas.drawPath(cone, fillPaint);
        }
        canvas.drawPath(cone, strokePaint);
        canvas.drawArc(
          const Rect.fromLTWH(13.0, 8.0, 5.0, 8.0),
          -math.pi / 3,
          2 * math.pi / 3,
          false,
          strokePaint,
        );

      case GlyphId.timer:
        canvas.drawCircle(const Offset(12.0, 13.0), 7.2, strokePaint);
        canvas.drawLine(
          const Offset(9.5, 3.8),
          const Offset(14.5, 3.8),
          strokePaint,
        );
        canvas.drawLine(
          const Offset(12.0, 9.2),
          const Offset(12.0, 13.2),
          strokePaint,
        );
        canvas.drawLine(
          const Offset(12.0, 13.2),
          const Offset(15.0, 15.0),
          strokePaint,
        );

      case GlyphId.refresh:
        canvas.drawArc(
          const Rect.fromLTWH(5.0, 5.0, 14.0, 14.0),
          -0.4,
          4.8,
          false,
          strokePaint,
        );
        final head = Path()
          ..moveTo(15.2, 4.4)
          ..lineTo(18.8, 6.2)
          ..lineTo(16.2, 9.6);
        canvas.drawPath(head, strokePaint);

      case GlyphId.lyrics:
        final captionsBox = RSuperellipse.fromRectAndRadius(
          const Rect.fromLTWH(2.5, 5.0, 19.0, 14.0),
          const Radius.circular(2.8),
        );
        if (fill > 0.05) {
          canvas.drawRSuperellipse(captionsBox, fillPaint);
        }
        canvas.drawRSuperellipse(captionsBox, strokePaint);
        canvas.drawLine(
          const Offset(6.5, 11.2),
          const Offset(10.5, 11.2),
          strokePaint,
        );
        canvas.drawLine(
          const Offset(13.5, 11.2),
          const Offset(17.5, 11.2),
          strokePaint,
        );
        canvas.drawLine(
          const Offset(6.5, 14.8),
          const Offset(13.2, 14.8),
          strokePaint,
        );
        canvas.drawLine(
          const Offset(15.8, 14.8),
          const Offset(17.5, 14.8),
          strokePaint,
        );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlyphPainter oldDelegate) =>
      oldDelegate.glyph != glyph ||
      oldDelegate.color != color ||
      oldDelegate.fill != fill;
}
