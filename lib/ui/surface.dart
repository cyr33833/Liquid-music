import 'dart:math' as math;

import 'package:flutter/material.dart' show ColorScheme, Theme;
import 'package:flutter/widgets.dart';

import 'color.dart';
import 'shape.dart';

/// Soft ambient card shadows derived from FlClash (`DashboardShadows`).
abstract final class AppShadows {
  static double _blur(double cssBlur) =>
      cssBlur <= 1 ? 0 : (cssBlur / 2 - 0.5) / 0.57735;

  static BoxShadow _s(int alpha, double y, double cssBlur, [double spread = 0]) =>
      BoxShadow(
        color: Color.fromARGB(alpha, 0, 0, 0),
        offset: Offset(0, y),
        blurRadius: _blur(cssBlur),
        spreadRadius: spread,
      );

  static final List<BoxShadow> _e1Light = [
    _s(0x0B, 0.5, 1),
    _s(0x0A, 2, 6),
    _s(0x14, 10, 26, -6),
  ];

  static final List<BoxShadow> _e1Dark = [
    _s(0x55, 1, 2),
    _s(0x70, 8, 22, -6),
  ];

  static List<BoxShadow> card(BuildContext context) =>
      Theme.of(context).colorScheme.brightness == Brightness.dark
      ? _e1Dark
      : _e1Light;
}

/// Organic scalloped M3-Expressive badge/backdrop shape matching FlClash's
/// `cookie6Sided`, `cookie9Sided`, and `cookie12Sided` controls & hero card.
class ScallopedShapeBadge extends StatelessWidget {
  const ScallopedShapeBadge({
    super.key,
    required this.lobes,
    required this.amplitude,
    required this.color,
    required this.size,
    this.rotation = 0.0,
    this.child,
  });

  final int lobes;
  final double amplitude;
  final Color color;
  final double size;
  final double rotation;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _ScallopedPainter(
        lobes: lobes,
        amplitude: amplitude,
        color: color,
        rotation: rotation,
      ),
      child: SizedBox.square(
        dimension: size,
        child: child == null ? null : Center(child: child),
      ),
    );
  }
}

class _ScallopedPainter extends CustomPainter {
  const _ScallopedPainter({
    required this.lobes,
    required this.amplitude,
    required this.color,
    required this.rotation,
  });

  final int lobes;
  final double amplitude;
  final Color color;
  final double rotation;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final baseRadius = (size.shortestSide / 2) / (1.0 + amplitude);
    const steps = 96;
    final path = Path();
    for (var i = 0; i <= steps; i++) {
      final theta = (i / steps) * 2 * math.pi;
      final r = baseRadius * (1.0 + amplitude * math.cos(lobes * theta));
      final a = theta + rotation;
      final x = center.dx + r * math.cos(a);
      final y = center.dy + r * math.sin(a);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_ScallopedPainter oldDelegate) =>
      oldDelegate.lobes != lobes ||
      oldDelegate.amplitude != amplitude ||
      oldDelegate.color != color ||
      oldDelegate.rotation != rotation;
}

/// Four depth levels from `.agents/surfaces.md` and `docs/DESIGN_SYSTEM.md`.
/// Every nested container reads `context.raisedSurfaceLevel` and wraps its
/// subtree in [SurfaceScope].
enum SurfaceLevel {
  page,
  card,
  block,
  inset;

  static SurfaceLevel floatingOf(ColorScheme colorScheme) =>
      colorScheme.brightness == Brightness.dark ? block : card;

  SurfaceLevel get next => switch (this) {
    page => card,
    card => block,
    block || inset => inset,
  };

  String get label => switch (this) {
    page => 'Page',
    card => 'Card',
    block => 'Block',
    inset => 'Inset',
  };

  Color colorOf(ColorScheme colorScheme) {
    final dark = colorScheme.brightness == Brightness.dark;
    return switch (this) {
      page => dark ? colorScheme.surface : colorScheme.surfaceContainer,
      card => dark ? colorScheme.surfaceContainer : colorScheme.surfaceBright,
      block =>
        dark ? colorScheme.surfaceContainerHigh : colorScheme.surfaceContainer,
      inset => colorScheme.surfaceContainerHighest,
    };
  }
}

class SurfaceScope extends StatelessWidget {
  const SurfaceScope({
    super.key,
    required this.level,
    required this.child,
  });

  final SurfaceLevel level;
  final Widget child;

  static SurfaceLevel of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SurfaceLevelScope>()?.level ??
      SurfaceLevel.page;

  @override
  Widget build(BuildContext context) {
    return _SurfaceLevelScope(
      level: level,
      child: child,
    );
  }
}

class _SurfaceLevelScope extends InheritedWidget {
  const _SurfaceLevelScope({
    required this.level,
    required super.child,
  });

  final SurfaceLevel level;

  @override
  bool updateShouldNotify(_SurfaceLevelScope oldWidget) =>
      level != oldWidget.level;
}

extension SurfaceContext on BuildContext {
  SurfaceLevel get surfaceLevel => SurfaceScope.of(this);

  SurfaceLevel get raisedSurfaceLevel => surfaceLevel.next;

  Color get currentSurfaceColor =>
      surfaceLevel.colorOf(Theme.of(this).colorScheme);

  Color get raisedSurfaceColor =>
      raisedSurfaceLevel.colorOf(Theme.of(this).colorScheme);
}

/// Lifts all [SurfaceLevel] tones by one step in dark mode for bottom sheets
/// and modal panels so they stand clearly above a dark or pure-black page.
class ElevatedSurfaceTheme extends StatelessWidget {
  const ElevatedSurfaceTheme({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(colorScheme: theme.colorScheme.elevated),
      child: SurfaceScope(
        level: SurfaceLevel.page,
        child: child,
      ),
    );
  }
}

const double _focusRingWidth = 2.0;

BorderSide focusRingSide(ColorScheme colorScheme, {Color? overrideColor}) =>
    BorderSide(
      color: overrideColor ?? colorScheme.primary,
      width: _focusRingWidth,
      strokeAlign: BorderSide.strokeAlignInside,
    );

/// Translucent 14% `onSurface` hairline divider (never `outlineVariant`).
class HairlineDivider extends StatelessWidget {
  const HairlineDivider({
    super.key,
    this.indent = 0,
    this.endIndent = 0,
    this.vertical = false,
  });

  final double indent;
  final double endIndent;
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.dividerColor;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final thickness = dpr > 0 ? (1.0 / dpr).clamp(0.5, 1.0) : 1.0;

    if (vertical) {
      return Padding(
        padding: EdgeInsets.only(top: indent, bottom: endIndent),
        child: SizedBox(
          width: thickness,
          child: ColoredBox(color: color),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.only(left: indent, right: endIndent),
      child: SizedBox(
        height: thickness,
        width: double.infinity,
        child: ColoredBox(color: color),
      ),
    );
  }
}

/// Paints an analytic superellipse shadow and fill without circular arcs.
class SuperellipseBox extends StatelessWidget {
  const SuperellipseBox({
    super.key,
    required this.color,
    this.corner = AppCorner.md,
    this.shape,
    this.borderSide = BorderSide.none,
    this.shadows = const [],
    this.padding = EdgeInsets.zero,
    this.clipBehavior = Clip.none,
    required this.child,
  });

  final Color color;
  final double corner;
  final OutlinedBorder? shape;
  final BorderSide borderSide;
  final List<BoxShadow> shadows;
  final EdgeInsetsGeometry padding;
  final Clip clipBehavior;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final resolvedShape =
        (shape ?? AppShape.all(corner)).copyWith(side: borderSide);
    Widget content = Padding(
      padding: padding,
      child: child,
    );
    if (clipBehavior != Clip.none) {
      content = ClipPath(
        clipper: ShapeBorderClipper(
          shape: resolvedShape,
          textDirection: Directionality.maybeOf(context),
        ),
        clipBehavior: clipBehavior,
        child: content,
      );
    }
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: color,
        shape: resolvedShape,
        shadows: shadows,
      ),
      child: content,
    );
  }
}
