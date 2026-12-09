import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart' show Colors;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import 'shape.dart';

/// Sleek Apple Music / Linear-style interactive slider:
/// - Rests as a slim `3.0-3.5 dp` track with the thumb tucked away.
/// - Smoothly expands to `6.0 dp` and reveals the circular thumb on hover/drag.
class FluidTrackSlider extends StatefulWidget {
  const FluidTrackSlider({
    super.key,
    required this.value,
    this.min = 0.0,
    this.max = 1.0,
    required this.activeColor,
    required this.inactiveColor,
    required this.thumbColor,
    this.restingTrackHeight = 3.5,
    this.activeTrackHeight = 6.0,
    this.thumbRadius = 6.5,
    this.hitHeight = 24.0,
    this.enableHaptics = false,
    this.onChanged,
    this.onChangeEnd,
    this.semanticLabel,
  });

  final double value;
  final double min;
  final double max;
  final Color activeColor;
  final Color inactiveColor;
  final Color thumbColor;
  final double restingTrackHeight;
  final double activeTrackHeight;
  final double thumbRadius;
  final double hitHeight;
  final bool enableHaptics;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeEnd;
  final String? semanticLabel;

  @override
  State<FluidTrackSlider> createState() => _FluidTrackSliderState();
}

class _FluidTrackSliderState extends State<FluidTrackSlider> {
  bool _hovered = false;
  bool _dragging = false;

  double get _span => math.max(1e-6, widget.max - widget.min);

  double get _fraction =>
      ((widget.value - widget.min) / _span).clamp(0.0, 1.0);

  double _valueFromLocalDx(double dx, double width) {
    if (width <= 0) return widget.value.clamp(widget.min, widget.max);
    final t = (dx / width).clamp(0.0, 1.0);
    return (widget.min + t * _span).clamp(widget.min, widget.max);
  }

  @override
  Widget build(BuildContext context) {
    final active = _hovered || _dragging;
    final thumbDiameter = widget.thumbRadius * 2;
    final fraction = _fraction;

    return Semantics(
      slider: true,
      label: widget.semanticLabel,
      child: MouseRegion(
        cursor: widget.onChanged != null || widget.onChangeEnd != null
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : 200.0;
            final thumbCenterX = (fraction * width).clamp(
              widget.thumbRadius,
              math.max(widget.thumbRadius, width - widget.thumbRadius),
            );

            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (details) {
                if (widget.onChanged == null && widget.onChangeEnd == null) {
                  return;
                }
                if (widget.enableHaptics) {
                  HapticFeedback.selectionClick();
                }
                final next = _valueFromLocalDx(details.localPosition.dx, width);
                setState(() => _dragging = true);
                widget.onChanged?.call(next);
              },
              onTapUp: (details) {
                if (!_dragging) return;
                final next = _valueFromLocalDx(details.localPosition.dx, width);
                setState(() => _dragging = false);
                widget.onChangeEnd?.call(next);
              },
              onTapCancel: () {
                if (_dragging) {
                  setState(() => _dragging = false);
                  widget.onChangeEnd?.call(
                    widget.value.clamp(widget.min, widget.max),
                  );
                }
              },
              onHorizontalDragStart: (details) {
                if (widget.onChanged == null && widget.onChangeEnd == null) {
                  return;
                }
                if (widget.enableHaptics) {
                  HapticFeedback.selectionClick();
                }
                final next = _valueFromLocalDx(details.localPosition.dx, width);
                setState(() => _dragging = true);
                widget.onChanged?.call(next);
              },
              onHorizontalDragUpdate: (details) {
                if (widget.onChanged == null) return;
                final next = _valueFromLocalDx(details.localPosition.dx, width);
                widget.onChanged?.call(next);
              },
              onHorizontalDragEnd: (details) {
                final next = _valueFromLocalDx(details.localPosition.dx, width);
                setState(() => _dragging = false);
                widget.onChangeEnd?.call(next);
              },
              onHorizontalDragCancel: () {
                if (_dragging) {
                  setState(() => _dragging = false);
                  widget.onChangeEnd?.call(
                    widget.value.clamp(widget.min, widget.max),
                  );
                }
              },
              child: SizedBox(
                height: widget.hitHeight,
                width: double.infinity,
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: active ? 1.0 : 0.0),
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  builder: (context, t, _) {
                    final trackHeight = lerpDouble(
                      widget.restingTrackHeight,
                      widget.activeTrackHeight,
                      t,
                    )!;
                    final thumbScale = lerpDouble(0.0, 1.0, t)!;

                    return Stack(
                      alignment: Alignment.centerLeft,
                      clipBehavior: Clip.none,
                      children: [
                        SizedBox(
                          height: trackHeight,
                          width: double.infinity,
                          child: DecoratedBox(
                            decoration: ShapeDecoration(
                              color: widget.inactiveColor,
                              shape: AppShape.full,
                            ),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: FractionallySizedBox(
                                widthFactor: fraction,
                                heightFactor: 1.0,
                                child: DecoratedBox(
                                  decoration: ShapeDecoration(
                                    color: widget.activeColor,
                                    shape: AppShape.full,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (thumbScale > 0.02)
                          Positioned(
                            left: thumbCenterX - widget.thumbRadius,
                            child: Transform.scale(
                              scale: thumbScale,
                              child: Opacity(
                                opacity: t.clamp(0.0, 1.0),
                                child: SizedBox.square(
                                  dimension: thumbDiameter,
                                  child: DecoratedBox(
                                    decoration: ShapeDecoration(
                                      color: widget.thumbColor,
                                      shape: AppShape.full,
                                      shadows: [
                                        BoxShadow(
                                          color: Colors.black.withValues(
                                            alpha: 0.28,
                                          ),
                                          blurRadius: 6,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
