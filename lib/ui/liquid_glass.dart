import 'dart:ui' as ui;

import 'package:flutter/material.dart' show ColorScheme, Colors, Theme;
import 'package:flutter/widgets.dart';

import 'color.dart';
import 'shape.dart';
import 'surface.dart';

/// Two-tier Liquid Glass degradation mode:
/// - [standard]: Single-pass frost blur + adaptive tint + superellipse rim
///   highlight.
/// - [none]: Low-performance / battery-saver fallback. Completely skips blur
///   and offscreen passes, rendering `SurfaceLevel.floatingOf(colorScheme)`
///   with an analytic superellipse shadow.
enum LiquidGlassMode {
  standard,
  none;

  bool get isEnabled => this != none;

  String get label => switch (this) {
    standard => '液态玻璃',
    none => '纯色性能',
  };
}

class LiquidGlassScope extends InheritedWidget {
  const LiquidGlassScope({
    super.key,
    required this.mode,
    required super.child,
  });

  final LiquidGlassMode mode;

  static LiquidGlassMode modeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LiquidGlassScope>()?.mode ??
      LiquidGlassMode.standard;

  static bool isEnabledOf(BuildContext context) => modeOf(context).isEnabled;

  @override
  bool updateShouldNotify(LiquidGlassScope oldWidget) => mode != oldWidget.mode;
}

/// Groups sibling glass panes on the same visual level so glass never samples
/// sibling glass (`docs/DESIGN_SYSTEM.md`).
class LiquidGlassGroup extends InheritedWidget {
  const LiquidGlassGroup({
    super.key,
    this.shared,
    required super.child,
  });

  final Object? shared;

  @override
  bool updateShouldNotify(LiquidGlassGroup oldWidget) =>
      shared != oldWidget.shared;
}

/// Top-level host wrapper for Liquid Glass surfaces.
class LiquidGlassHost extends StatelessWidget {
  const LiquidGlassHost({
    super.key,
    required this.mode,
    required this.child,
  });

  final LiquidGlassMode mode;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LiquidGlassScope(
      mode: mode,
      child: RepaintBoundary(
        child: child,
      ),
    );
  }
}

@immutable
class LiquidGlassStyle {
  const LiquidGlassStyle({
    required this.tint,
    this.blurSigma = 10.0,
    this.hazeShare = 0.72,
    this.saturationBoost = 1.85,
    this.rimIntensity = 0.24,
    this.hairlineOpacity = 0.22,
    this.shadows = const [],
  });

  final Color tint;
  final double blurSigma;
  final double hazeShare;
  final double saturationBoost;
  final double rimIntensity;
  final double hairlineOpacity;
  final List<BoxShadow> shadows;

  factory LiquidGlassStyle.regular(ColorScheme colorScheme) {
    final dark = colorScheme.brightness == Brightness.dark;
    final baseTint = dark
        ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.62)
        : const Color(0x8AFDFDFD);
    return LiquidGlassStyle(
      tint: baseTint,
      blurSigma: 6.0,
      hazeShare: 0.65,
      saturationBoost: dark ? 2.4 : 2.0,
      rimIntensity: 0.28,
      hairlineOpacity: dark ? 0.18 : 0.25,
    );
  }

  factory LiquidGlassStyle.pill(ColorScheme colorScheme) {
    final dark = colorScheme.brightness == Brightness.dark;
    final baseTint = dark
        ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.56)
        : const Color(0x98F5F5F7);
    return LiquidGlassStyle(
      tint: baseTint,
      blurSigma: 10.0,
      hazeShare: 0.72,
      saturationBoost: dark ? 1.925 : 2.1,
      rimIntensity: 0.30,
      hairlineOpacity: dark ? 0.16 : 0.28,
      shadows: [
        BoxShadow(
          color: Colors.black.withValues(alpha: dark ? 0.24 : 0.07),
          blurRadius: 18,
          offset: const Offset(0, 6),
        ),
      ],
    );
  }

  factory LiquidGlassStyle.menu(ColorScheme colorScheme) {
    final dark = colorScheme.brightness == Brightness.dark;
    final baseTint = dark
        ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.68)
        : colorScheme.surfaceBright.withValues(alpha: 0.64);
    return LiquidGlassStyle(
      tint: baseTint,
      blurSigma: 9.5,
      hazeShare: 0.80,
      saturationBoost: dark ? 1.75 : 2.0,
      rimIntensity: 0.22,
      hairlineOpacity: dark ? 0.24 : 0.20,
      shadows: [
        BoxShadow(
          color: Colors.black.withValues(alpha: dark ? 0.30 : 0.12),
          blurRadius: 28,
          offset: const Offset(0, 8),
        ),
      ],
    );
  }

  factory LiquidGlassStyle.alert(ColorScheme colorScheme) {
    final menu = LiquidGlassStyle.menu(colorScheme);
    return LiquidGlassStyle(
      tint: menu.tint,
      blurSigma: 10.0,
      hazeShare: 0.85,
      saturationBoost: menu.saturationBoost,
      rimIntensity: 0.24,
      hairlineOpacity: menu.hairlineOpacity,
      shadows: menu.shadows,
    );
  }

  factory LiquidGlassStyle.tinted(ColorScheme colorScheme, Color accent) {
    final dark = colorScheme.brightness == Brightness.dark;
    return LiquidGlassStyle(
      tint: Color.lerp(
        dark ? colorScheme.surfaceContainerHigh : colorScheme.surfaceBright,
        accent,
        dark ? 0.24 : 0.16,
      )!.withValues(alpha: dark ? 0.64 : 0.74),
      blurSigma: 9.5,
      hazeShare: 0.74,
      saturationBoost: 1.6,
      rimIntensity: dark ? 0.26 : 0.30,
      hairlineOpacity: dark ? 0.22 : 0.28,
      shadows: [
        BoxShadow(
          color: accent.withValues(alpha: dark ? 0.20 : 0.12),
          blurRadius: 20,
          offset: const Offset(0, 8),
        ),
      ],
    );
  }
}

/// Renders a lightweight Liquid Glass superellipse pane that adapts to the
/// active [LiquidGlassMode] (`standard` frost blur or `none` solid fallback).
class LiquidGlassPane extends StatelessWidget {
  const LiquidGlassPane({
    super.key,
    this.style,
    this.corner = AppCorner.xl,
    this.shape,
    this.padding = EdgeInsets.zero,
    required this.child,
  });

  final LiquidGlassStyle? style;
  final double corner;
  final OutlinedBorder? shape;
  final EdgeInsetsGeometry padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final mode = LiquidGlassScope.modeOf(context);
    final colorScheme = Theme.of(context).colorScheme;
    final resolvedShape = shape ?? AppShape.all(corner);
    final floatingLevel = SurfaceLevel.floatingOf(colorScheme);

    // Performance fallback: pure opaque SurfaceLevel fill + analytic shadow.
    if (mode == LiquidGlassMode.none) {
      final fallbackColor = floatingLevel.colorOf(colorScheme);
      final dark = colorScheme.brightness == Brightness.dark;
      return SurfaceScope(
        level: floatingLevel,
        child: SuperellipseBox(
          color: fallbackColor,
          shape: resolvedShape,
          borderSide: BorderSide(
            color: colorScheme.dividerColor,
            width: 1.0,
          ),
          shadows: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.25 : 0.08),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
          padding: padding,
          clipBehavior: Clip.antiAlias,
          child: child,
        ),
      );
    }

    final resolvedStyle = style ?? LiquidGlassStyle.pill(colorScheme);
    final effectiveSigma = resolvedStyle.blurSigma.clamp(4.0, 10.5);

    Widget glassBody = RepaintBoundary(
      child: ClipPath(
        clipper: ShapeBorderClipper(
          shape: resolvedShape,
          textDirection: Directionality.maybeOf(context),
        ),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(
            sigmaX: effectiveSigma,
            sigmaY: effectiveSigma,
          ),
          child: CustomPaint(
            foregroundPainter: _LiquidGlassRimPainter(
              corner: corner,
              isDark: colorScheme.brightness == Brightness.dark,
              rimIntensity: resolvedStyle.rimIntensity,
              hairlineOpacity: resolvedStyle.hairlineOpacity,
            ),
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: resolvedStyle.tint,
                shape: resolvedShape,
              ),
              child: Padding(
                padding: padding,
                child: SurfaceScope(
                  level: floatingLevel,
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (resolvedStyle.shadows.isNotEmpty) {
      glassBody = DecoratedBox(
        decoration: ShapeDecoration(
          shape: resolvedShape,
          shadows: resolvedStyle.shadows,
        ),
        child: glassBody,
      );
    }

    return glassBody;
  }
}

/// Paints the lightweight superellipse rim highlight and crisp outer hairline.
class _LiquidGlassRimPainter extends CustomPainter {
  const _LiquidGlassRimPainter({
    required this.corner,
    required this.isDark,
    required this.rimIntensity,
    required this.hairlineOpacity,
  });

  final double corner;
  final bool isDark;
  final double rimIntensity;
  final double hairlineOpacity;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final effectiveRadius = corner.clamp(0.0, size.shortestSide / 2);
    final outerSuper = RSuperellipse.fromRectAndRadius(
      rect,
      Radius.circular(effectiveRadius),
    );

    const bandDepths = [0.0, 0.65];
    const bandWeights = [1.0, 0.55];

    for (var i = 0; i < bandDepths.length; i++) {
      final inset = bandDepths[i];
      final bandRect = rect.deflate(inset);
      if (bandRect.width <= 2 || bandRect.height <= 2) continue;

      final r = (effectiveRadius - inset).clamp(0.0, 1000.0);
      final bandSuper = RSuperellipse.fromRectAndRadius(
        bandRect,
        Radius.circular(r),
      );
      final alpha = (rimIntensity * bandWeights[i]).clamp(0.0, 1.0);
      final rimPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..shader = ui.Gradient.linear(
          bandRect.topCenter,
          bandRect.bottomCenter,
          [
            Colors.white.withValues(alpha: alpha),
            Colors.white.withValues(alpha: alpha * 0.20),
            Colors.white.withValues(alpha: alpha * 0.65),
          ],
          const [0.0, 0.48, 1.0],
        );
      canvas.drawRSuperellipse(bandSuper, rimPaint);
    }

    if (hairlineOpacity > 0.01) {
      final hairlinePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.75
        ..color = (isDark ? Colors.white : Colors.black)
            .withValues(alpha: hairlineOpacity * 0.45);
      canvas.drawRSuperellipse(outerSuper, hairlinePaint);
    }
  }

  @override
  bool shouldRepaint(_LiquidGlassRimPainter oldDelegate) =>
      oldDelegate.corner != corner ||
      oldDelegate.isDark != isDark ||
      oldDelegate.rimIntensity != rimIntensity ||
      oldDelegate.hairlineOpacity != hairlineOpacity;
}
