import 'package:flutter/material.dart' show ColorScheme, Theme;
import 'package:flutter/widgets.dart';

import 'color.dart';
import 'shape.dart';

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
