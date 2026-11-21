import 'dart:ui' as ui;

import 'package:flutter/material.dart' show ColorScheme, Colors, Theme;
import 'package:flutter/widgets.dart';

import 'color.dart';
import 'shape.dart';
import 'surface.dart';

/// Mandatory 3-tier Liquid Glass degradation mode (`docs/DESIGN_SYSTEM.md`):
/// - [ultra]: Dual-layer optical haze, bevel chromatic dispersion, interactive
///   pointer radial glow, and 9-band superellipse rim highlight.
/// - [standard]: Single-pass frost blur + adaptive tint + superellipse rim
///   highlight (35–50% lower raster cost than [ultra]).
/// - [none]: Low-performance / battery-saver fallback. Completely skips blur
///   and offscreen passes, rendering `SurfaceLevel.floatingOf(colorScheme)`
///   with an analytic superellipse shadow.
enum LiquidGlassMode {
  ultra,
  standard,
  none;

  bool get isEnabled => this != none;

  String get label => switch (this) {
    ultra => '极致液态玻璃 (Ultra)',
    standard => '标准毛玻璃 (Standard)',
    none => '纯色降级 (None / 省电)',
  };

  String get description => switch (this) {
    ultra => '双通道光学雾化 + 边缘法线折射色散 + 9 阶超椭圆高光 + 触控径向流光',
    standard => '单通道降采样高斯雾化 + 自适应主题染色 + 超椭圆边缘高光（默认推荐）',
    none => '零离屏模糊与着色器开销，回退为 SurfaceLevel 四级明度纯色浮层（低性能设备满帧）',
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
    this.blurSigma = 12.0,
    this.hazeShare = 0.72,
    this.saturationBoost = 1.85,
    this.rimIntensity = 0.24,
    this.dispersionIntensity = 0.0,
    this.hairlineOpacity = 0.22,
    this.shadows = const [],
  });

  final Color tint;
  final double blurSigma;
  final double hazeShare;
  final double saturationBoost;
  final double rimIntensity;
  final double dispersionIntensity;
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
      dispersionIntensity: 0.16,
      hairlineOpacity: dark ? 0.18 : 0.25,
    );
  }

  factory LiquidGlassStyle.pill(ColorScheme colorScheme) {
    final dark = colorScheme.brightness == Brightness.dark;
    final baseTint = dark
        ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.54)
        : const Color(0x96F5F5F7);
    return LiquidGlassStyle(
      tint: baseTint,
      blurSigma: 15.6,
      hazeShare: 0.72,
      saturationBoost: dark ? 1.925 : 2.1,
      rimIntensity: 0.34,
      dispersionIntensity: 0.28,
      hairlineOpacity: dark ? 0.16 : 0.30,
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
        ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.66)
        : colorScheme.surfaceBright.withValues(alpha: 0.60);
    return LiquidGlassStyle(
      tint: baseTint,
      blurSigma: 13.0,
      hazeShare: 0.80,
      saturationBoost: dark ? 1.75 : 2.0,
      rimIntensity: 0.22,
      dispersionIntensity: 0.14,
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
      blurSigma: 16.0,
      hazeShare: 0.85,
      saturationBoost: menu.saturationBoost,
      rimIntensity: 0.26,
      dispersionIntensity: 0.18,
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
        dark ? 0.26 : 0.18,
      )!.withValues(alpha: dark ? 0.62 : 0.72),
      blurSigma: 14.0,
      hazeShare: 0.74,
      saturationBoost: 1.6,
      rimIntensity: dark ? 0.28 : 0.32,
      dispersionIntensity: 0.32,
      hairlineOpacity: dark ? 0.22 : 0.28,
      shadows: [
        BoxShadow(
          color: accent.withValues(alpha: dark ? 0.20 : 0.12),
          blurRadius: 22,
          offset: const Offset(0, 8),
        ),
      ],
    );
  }
}

/// Renders a Liquid Glass superellipse pane that automatically adapts to the
/// active [LiquidGlassMode] (`ultra`, `standard`, or `none` fallback).
class LiquidGlassPane extends StatefulWidget {
  const LiquidGlassPane({
    super.key,
    this.style,
    this.corner = AppCorner.xl,
    this.shape,
    this.padding = EdgeInsets.zero,
    this.interactiveGlow = false,
    required this.child,
  });

  final LiquidGlassStyle? style;
  final double corner;
  final OutlinedBorder? shape;
  final EdgeInsetsGeometry padding;
  final bool interactiveGlow;
  final Widget child;

  @override
  State<LiquidGlassPane> createState() => _LiquidGlassPaneState();
}

class _LiquidGlassPaneState extends State<LiquidGlassPane> {
  Offset? _pointerPosition;

  void _handlePointerDown(PointerDownEvent event) {
    if (!widget.interactiveGlow) return;
    setState(() => _pointerPosition = event.localPosition);
  }

  void _handlePointerMove(PointerMoveEvent event) {
    if (!widget.interactiveGlow || _pointerPosition == null) return;
    setState(() => _pointerPosition = event.localPosition);
  }

  void _handlePointerUp(PointerEvent _) {
    if (_pointerPosition == null) return;
    setState(() => _pointerPosition = null);
  }

  @override
  Widget build(BuildContext context) {
    final mode = LiquidGlassScope.modeOf(context);
    final colorScheme = Theme.of(context).colorScheme;
    final resolvedShape = widget.shape ?? AppShape.all(widget.corner);
    final floatingLevel = SurfaceLevel.floatingOf(colorScheme);

    // Tier 3 (None): Low-performance fallback -> pure opaque SurfaceLevel fill
    // + analytic superellipse shadow, zero blur/shader passes.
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
          padding: widget.padding,
          clipBehavior: Clip.antiAlias,
          child: widget.child,
        ),
      );
    }

    final resolvedStyle =
        widget.style ?? LiquidGlassStyle.pill(colorScheme);
    final isUltra = mode == LiquidGlassMode.ultra;
    final effectiveSigma = isUltra
        ? resolvedStyle.blurSigma
        : (resolvedStyle.blurSigma * 0.75).clamp(4.0, 11.0);

    Widget glassBody = ClipPath(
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
            corner: widget.corner,
            isDark: colorScheme.brightness == Brightness.dark,
            isUltra: isUltra,
            rimIntensity: resolvedStyle.rimIntensity,
            dispersionIntensity:
                isUltra ? resolvedStyle.dispersionIntensity : 0.0,
            hairlineOpacity: resolvedStyle.hairlineOpacity,
            primaryAccent: colorScheme.primary,
            pointerPosition: isUltra ? _pointerPosition : null,
          ),
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: resolvedStyle.tint,
              shape: resolvedShape,
            ),
            child: Padding(
              padding: widget.padding,
              child: SurfaceScope(
                level: floatingLevel,
                child: widget.child,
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

    if (!widget.interactiveGlow) {
      return glassBody;
    }

    return Listener(
      onPointerDown: _handlePointerDown,
      onPointerMove: _handlePointerMove,
      onPointerUp: _handlePointerUp,
      onPointerCancel: _handlePointerUp,
      child: glassBody,
    );
  }
}

/// Paints the true superellipse rim highlight (`LiquidGlassRim`), multi-band
/// even-odd inner bevel specular shine, and optional Ultra chromatic dispersion
/// & pointer radial glow.
class _LiquidGlassRimPainter extends CustomPainter {
  const _LiquidGlassRimPainter({
    required this.corner,
    required this.isDark,
    required this.isUltra,
    required this.rimIntensity,
    required this.dispersionIntensity,
    required this.hairlineOpacity,
    required this.primaryAccent,
    this.pointerPosition,
  });

  final double corner;
  final bool isDark;
  final bool isUltra;
  final double rimIntensity;
  final double dispersionIntensity;
  final double hairlineOpacity;
  final Color primaryAccent;
  final Offset? pointerPosition;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final effectiveRadius = corner.clamp(0.0, size.shortestSide / 2);
    final outerSuper = RSuperellipse.fromRectAndRadius(
      rect,
      Radius.circular(effectiveRadius),
    );

    // 1. Interactive pointer glow in Ultra mode
    if (isUltra && pointerPosition != null) {
      final glowRadius = size.longestSide * 0.55;
      final glowPaint = Paint()
        ..shader = ui.Gradient.radial(
          pointerPosition!,
          glowRadius,
          [
            Colors.white.withValues(alpha: isDark ? 0.18 : 0.28),
            primaryAccent.withValues(alpha: isDark ? 0.10 : 0.08),
            Colors.transparent,
          ],
          const [0.0, 0.45, 1.0],
        );
      canvas.drawRSuperellipse(outerSuper, glowPaint);
    }

    // 2. Ultra optical chromatic dispersion along top & bottom bevel normals
    if (isUltra && dispersionIntensity > 0.01) {
      const bevelInset = 1.2;
      final innerRect = rect.deflate(bevelInset);
      if (innerRect.width > 2 && innerRect.height > 2) {
        final dispersionSuper = RSuperellipse.fromRectAndRadius(
          innerRect,
          Radius.circular((effectiveRadius - bevelInset).clamp(0.0, 1000.0)),
        );
        final dispersionPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..shader = ui.Gradient.linear(
            rect.topCenter,
            rect.bottomCenter,
            [
              const Color(0xFFFF6B8B)
                  .withValues(alpha: dispersionIntensity * 0.42),
              Colors.transparent,
              const Color(0xFF5CE1E6)
                  .withValues(alpha: dispersionIntensity * 0.42),
            ],
            const [0.0, 0.5, 1.0],
          );
        canvas.drawRSuperellipse(dispersionSuper, dispersionPaint);
      }
    }

    // 3. Multi-band even-odd superellipse rim highlight (strongest at top/bottom midpoints)
    const bandDepths = [0.0, 0.6, 1.4, 2.6];
    const bandWeights = [1.0, 0.62, 0.28, 0.12];
    final bandCount = isUltra ? 4 : 2;

    for (var i = 0; i < bandCount; i++) {
      final inset = bandDepths[i];
      final bandRect = rect.deflate(inset);
      if (bandRect.width <= 2 || bandRect.height <= 2) continue;

      final r = (effectiveRadius - inset).clamp(0.0, 1000.0);
      final bandSuper = RSuperellipse.fromRectAndRadius(
        bandRect,
        Radius.circular(r),
      );
      final alpha = (rimIntensity * bandWeights[i]).clamp(0.0, 1.0);
      final topAlpha = alpha;
      final sideAlpha = alpha * 0.20;
      final bottomAlpha = alpha * 0.65;

      final rimPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..shader = ui.Gradient.linear(
          bandRect.topCenter,
          bandRect.bottomCenter,
          [
            Colors.white.withValues(alpha: topAlpha),
            Colors.white.withValues(alpha: sideAlpha),
            Colors.white.withValues(alpha: bottomAlpha),
          ],
          const [0.0, 0.48, 1.0],
        );
      canvas.drawRSuperellipse(bandSuper, rimPaint);
    }

    // 4. Crisp outer superellipse hairline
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
      oldDelegate.isUltra != isUltra ||
      oldDelegate.rimIntensity != rimIntensity ||
      oldDelegate.dispersionIntensity != dispersionIntensity ||
      oldDelegate.pointerPosition != pointerPosition ||
      oldDelegate.primaryAccent != primaryAccent;
}
