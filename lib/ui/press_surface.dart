import 'dart:io';

import 'package:flutter/material.dart' show ColorScheme, Colors, Theme;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'color.dart';
import 'glyphs.dart';
import 'liquid_glass.dart';
import 'shape.dart';
import 'surface.dart';
import 'typography.dart';

enum PressLook {
  ink,
  tint,
  elastic,
  none,
}

/// Core interactive surface (`docs/DESIGN_SYSTEM.md`):
/// - [PressLook.ink]: 10% `onSurface` state layer over 200 ms, 4% desktop hover,
///   and keyboard focus ring. Never scales list rows or cards.
/// - [PressLook.tint]: Fades to 75% opacity in light mode and mixes 20% white
///   in dark mode over 250 ms.
/// - [PressLook.elastic]: Swells slightly (1.025x) for glass floating controls.
class PressSurface extends StatefulWidget {
  const PressSurface({
    super.key,
    this.fill,
    this.shape = AppShape.md,
    this.look = PressLook.ink,
    this.shadows = const [],
    this.padding = EdgeInsets.zero,
    this.onPressed,
    this.onLongPress,
    this.selected = false,
    this.inert = false,
    this.semanticLabel,
    required this.child,
  });

  final Color? fill;
  final OutlinedBorder shape;
  final PressLook look;
  final List<BoxShadow> shadows;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final bool selected;
  final bool inert;
  final String? semanticLabel;
  final Widget child;

  @override
  State<PressSurface> createState() => _PressSurfaceState();
}

class _PressSurfaceState extends State<PressSurface> {
  var _pressed = false;
  var _hovered = false;
  var _keyFocused = false;

  bool get _interactive =>
      !widget.inert && (widget.onPressed != null || widget.onLongPress != null);

  void _setPressed(bool value) {
    if (_pressed != value) {
      setState(() => _pressed = value);
    }
  }

  void _setHovered(bool value) {
    if (_hovered != value) {
      setState(() => _hovered = value);
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (!_interactive) return KeyEventResult.ignored;
    if (event is KeyDownEvent &&
        (event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.space)) {
      _setPressed(true);
      widget.onPressed?.call();
      Future<void>.delayed(const Duration(milliseconds: 160), () {
        if (mounted) _setPressed(false);
      });
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final dark = colorScheme.brightness == Brightness.dark;
    final baseFill = widget.fill ?? const Color(0x00000000);

    Color overlayColor = const Color(0x00000000);
    if (_interactive && widget.look == PressLook.ink) {
      if (_pressed) {
        overlayColor = colorScheme.onSurface.opacity10;
      } else if (_hovered) {
        overlayColor = colorScheme.onSurface.opacity04;
      }
    } else if (_interactive && widget.look == PressLook.tint && _pressed && dark) {
      overlayColor = Colors.white.opacity20;
    }

    final resolvedShape = _keyFocused
        ? widget.shape.copyWith(side: focusRingSide(colorScheme))
        : widget.shape;

    Widget content = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      decoration: ShapeDecoration(
        color: baseFill,
        shape: resolvedShape,
        shadows: widget.shadows,
      ),
      foregroundDecoration: ShapeDecoration(
        color: overlayColor,
        shape: resolvedShape,
      ),
      padding: widget.padding,
      child: widget.child,
    );

    if (_interactive && widget.look == PressLook.tint && !dark) {
      content = AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeInOut,
        opacity: _pressed ? 0.75 : 1.0,
        child: content,
      );
    } else if (_interactive && widget.look == PressLook.elastic) {
      final scale = _pressed
          ? 1.03
          : (_hovered ? 1.012 : 1.0);
      content = AnimatedScale(
        scale: scale,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutBack,
        child: content,
      );
    }

    if (!_interactive) {
      return Semantics(
        selected: widget.selected,
        label: widget.semanticLabel,
        child: content,
      );
    }

    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.semanticLabel,
      child: Focus(
        onFocusChange: (focused) {
          final isTraditional =
              FocusManager.instance.highlightMode ==
              FocusHighlightMode.traditional;
          setState(() => _keyFocused = focused && isTraditional);
        },
        onKeyEvent: _handleKeyEvent,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => _setHovered(true),
          onExit: (_) => _setHovered(false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) => _setPressed(true),
            onTapUp: (_) => _setPressed(false),
            onTapCancel: () => _setPressed(false),
            onTap: widget.onPressed,
            onLongPress: widget.onLongPress,
            child: content,
          ),
        ),
      ),
    );
  }
}

/// Surface-level aware card (`docs/DESIGN_SYSTEM.md`):
/// Automatically takes `context.raisedSurfaceLevel`, wraps its child in
/// [SurfaceScope], and never paints structural borders or `primaryContainer` slabs.
class PrismCard extends StatelessWidget {
  const PrismCard({
    super.key,
    this.corner = AppCorner.lg,
    this.shape,
    this.padding = const EdgeInsets.all(16),
    this.onPressed,
    this.onLongPress,
    this.isSelected = false,
    this.fillsSelection = false,
    this.isError = false,
    required this.child,
  });

  final double corner;
  final OutlinedBorder? shape;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final bool isSelected;
  final bool fillsSelection;
  final bool isError;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final level = context.raisedSurfaceLevel;
    final filled = isSelected && fillsSelection;

    final fill = switch ((isError, filled)) {
      (true, _) => colorScheme.errorContainer,
      (_, true) => colorScheme.primary,
      _ => level.colorOf(colorScheme),
    };

    return PressSurface(
      fill: fill,
      shape: shape ?? AppShape.all(corner),
      shadows: level == SurfaceLevel.card ? AppShadows.card(context) : const [],
      padding: padding,
      onPressed: onPressed,
      onLongPress: onLongPress,
      selected: isSelected,
      child: SurfaceScope(
        level: level,
        child: child,
      ),
    );
  }
}

/// Filled primary selection badge for standalone cards and tiles
/// (`.agents/surfaces.md`).
class SelectionBadge extends StatelessWidget {
  const SelectionBadge({
    super.key,
    this.selected = true,
    this.glyph = AppGlyphs.check,
    this.size = 24.0,
  });

  final bool selected;
  final Glyph glyph;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (!selected) {
      return SizedBox.square(dimension: size);
    }
    final colorScheme = Theme.of(context).colorScheme;
    return SuperellipseBox(
      color: colorScheme.primary,
      shape: AppShape.full,
      padding: EdgeInsets.all(size * 0.22),
      child: GlyphIcon(
        glyph,
        size: size * 0.56,
        color: colorScheme.onPrimary,
        fill: 1.0,
      ),
    );
  }
}

/// Grouped section container with header title and superellipse `xl` card body.
class PrismSection extends StatelessWidget {
  const PrismSection({
    super.key,
    this.title,
    this.trailing,
    this.footer,
    required this.children,
  });

  final String? title;
  final Widget? trailing;
  final String? footer;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final cardLevel = context.raisedSurfaceLevel;

    final dividedChildren = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      dividedChildren.add(children[i]);
      if (i < children.length - 1) {
        dividedChildren.add(const HairlineDivider(indent: 56));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: SizedBox(
              width: double.infinity,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    title!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.headline.of(context),
                  ),
                  ?trailing,
                ],
              ),
            ),
          ),
        SuperellipseBox(
          color: cardLevel.colorOf(colorScheme),
          corner: AppCorner.xl,
          shadows: cardLevel == SurfaceLevel.card
              ? AppShadows.card(context)
              : const [],
          clipBehavior: Clip.antiAlias,
          child: SurfaceScope(
            level: cardLevel,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: dividedChildren,
            ),
          ),
        ),
        if (footer != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
            child: Text(
              footer!,
              style: AppTextStyle.footnote.of(
                context,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}

/// Geometry of a list row without needing a `Material` ancestor.
class PrismListRow extends StatelessWidget {
  const PrismListRow({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.isSelected = false,
    this.onPressed,
    this.onLongPress,
  });

  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final bool isSelected;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final wellLevel = context.raisedSurfaceLevel;

    return PressSurface(
      shape: AppShape.none,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      onPressed: onPressed,
      onLongPress: onLongPress,
      selected: isSelected,
      child: Row(
        children: [
          if (leading != null) ...[
            SuperellipseBox(
              color: wellLevel.colorOf(colorScheme),
              corner: AppCorner.sm,
              padding: const EdgeInsets.all(9),
              child: SurfaceScope(
                level: wellLevel,
                child: leading!,
              ),
            ),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.body.of(
                    context,
                    emphasized: isSelected,
                    color: isSelected
                        ? colorScheme.primary
                        : colorScheme.onSurface,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.subheadline.of(
                      context,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 12),
            trailing!,
          ] else if (isSelected) ...[
            const SizedBox(width: 12),
            GlyphIcon(
              AppGlyphs.check,
              size: 18,
              color: colorScheme.primary,
            ),
          ],
        ],
      ),
    );
  }
}

/// Connected choice segment bar where the active segment fills with solid
/// `primary` + `onPrimary` and unselected segments sit at `block` level.
class ConnectedSegmentBar<T> extends StatelessWidget {
  const ConnectedSegmentBar({
    super.key,
    required this.values,
    required this.selected,
    required this.labelBuilder,
    this.glyphBuilder,
    this.scrollable = false,
    required this.onChanged,
  });

  final List<T> values;
  final T selected;
  final String Function(T value) labelBuilder;
  final Glyph? Function(T value)? glyphBuilder;
  final bool scrollable;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final containerLevel = context.raisedSurfaceLevel;

    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < values.length; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          if (scrollable)
            _buildSegment(context, values[i], colorScheme)
          else
            Flexible(
              child: _buildSegment(context, values[i], colorScheme),
            ),
        ],
      ],
    );

    return SuperellipseBox(
      color: containerLevel.colorOf(colorScheme),
      corner: AppCorner.md,
      padding: const EdgeInsets.all(4),
      child: SurfaceScope(
        level: containerLevel,
        child: scrollable
            ? SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: row,
              )
            : row,
      ),
    );
  }

  Widget _buildSegment(
    BuildContext context,
    T item,
    ColorScheme colorScheme,
  ) {
    final isChosen = item == selected;
    final glyph = glyphBuilder?.call(item);
    return PressSurface(
      fill: isChosen ? colorScheme.primary : const Color(0x00000000),
      shape: AppShape.all(AppCorner.concentric(inner: AppCorner.sm, inset: 4)),
      look: isChosen ? PressLook.none : PressLook.ink,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      selected: isChosen,
      onPressed: () => onChanged(item),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (glyph != null) ...[
            AnimatedGlyph(
              glyph,
              filled: isChosen,
              size: 16,
              color: isChosen
                  ? colorScheme.onPrimary
                  : colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
          ],
          if (scrollable)
            Text(
              labelBuilder(item),
              maxLines: 1,
              softWrap: false,
              style: AppTextStyle.subheadline.of(
                context,
                emphasized: isChosen,
                color: isChosen
                    ? colorScheme.onPrimary
                    : colorScheme.onSurface,
              ),
            )
          else
            Flexible(
              child: Text(
                labelBuilder(item),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.subheadline.of(
                  context,
                  emphasized: isChosen,
                  color: isChosen
                      ? colorScheme.onPrimary
                      : colorScheme.onSurface,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Pill or circle glass/tonal button.
class PrismButton extends StatelessWidget {
  const PrismButton({
    super.key,
    required this.label,
    this.glyph,
    this.filled = false,
    this.glass = false,
    this.onPressed,
  });

  final String label;
  final Glyph? glyph;
  final bool filled;
  final bool glass;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final fgColor = filled ? colorScheme.onPrimary : colorScheme.onSurface;
    final fill = filled
        ? colorScheme.primary
        : context.raisedSurfaceLevel.colorOf(colorScheme);

    final inner = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (glyph != null) ...[
          GlyphIcon(
            glyph!,
            size: 18,
            color: fgColor,
            fill: filled ? 1.0 : 0.0,
          ),
          const SizedBox(width: 8),
        ],
        Text(
          label,
          style: AppTextStyle.subheadline.of(
            context,
            emphasized: true,
            color: fgColor,
          ),
        ),
      ],
    );

    if (glass && LiquidGlassScope.isEnabledOf(context) && !filled) {
      return PressSurface(
        shape: AppShape.full,
        look: PressLook.elastic,
        onPressed: onPressed,
        child: LiquidGlassPane(
          style: LiquidGlassStyle.regular(colorScheme),
          corner: AppCorner.full,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: inner,
        ),
      );
    }

    return PressSurface(
      fill: fill,
      shape: AppShape.full,
      look: PressLook.tint,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      onPressed: onPressed,
      child: inner,
    );
  }
}

class PrismIconButton extends StatelessWidget {
  const PrismIconButton({
    super.key,
    required this.glyph,
    required this.tooltip,
    this.filled = false,
    this.glass = false,
    this.size = 40.0,
    this.onPressed,
  });

  final Glyph glyph;
  final String tooltip;
  final bool filled;
  final bool glass;
  final double size;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final fgColor = filled ? colorScheme.onPrimary : colorScheme.onSurface;
    final fill = filled
        ? colorScheme.primary
        : context.raisedSurfaceLevel.colorOf(colorScheme);

    final iconWidget = Center(
      child: GlyphIcon(
        glyph,
        size: size * 0.50,
        color: fgColor,
        fill: filled ? 1.0 : 0.0,
        semanticLabel: tooltip,
      ),
    );

    if (glass && LiquidGlassScope.isEnabledOf(context) && !filled) {
      return PressSurface(
        shape: AppShape.full,
        look: PressLook.elastic,
        semanticLabel: tooltip,
        onPressed: onPressed,
        child: SizedBox.square(
          dimension: size,
          child: LiquidGlassPane(
            style: LiquidGlassStyle.regular(colorScheme),
            corner: AppCorner.full,
            child: iconWidget,
          ),
        ),
      );
    }

    return PressSurface(
      fill: fill,
      shape: AppShape.full,
      look: PressLook.tint,
      semanticLabel: tooltip,
      onPressed: onPressed,
      child: SizedBox.square(
        dimension: size,
        child: iconWidget,
      ),
    );
  }
}

/// Semantic status chip (`success`, `warning`, `error`, or neutral `inset`).
enum StatusChipTone {
  neutral,
  primary,
  success,
  warning,
  error,
}

class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.label,
    this.glyph,
    this.tone = StatusChipTone.neutral,
  });

  final String label;
  final Glyph? glyph;
  final StatusChipTone tone;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (bg, fg) = switch (tone) {
      StatusChipTone.neutral => (
          SurfaceLevel.inset.colorOf(cs),
          cs.onSurfaceVariant,
        ),
      StatusChipTone.primary => (cs.primaryContainer, cs.onPrimaryContainer),
      StatusChipTone.success => (cs.successContainer, cs.onSuccessContainer),
      StatusChipTone.warning => (cs.warningContainer, cs.onWarningContainer),
      StatusChipTone.error => (cs.errorContainer, cs.onErrorContainer),
    };

    return SuperellipseBox(
      color: bg,
      corner: AppCorner.sm,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (glyph != null) ...[
            GlyphIcon(
              glyph!,
              size: 12,
              color: fg,
              fill: 1.0,
            ),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.caption2.of(
                context,
                emphasized: true,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Renders a track's extracted cover image in a true Superellipse container,
/// falling back gracefully to a seed-colored gradient badge when absent.
class TrackArtworkBox extends StatelessWidget {
  const TrackArtworkBox({
    super.key,
    required this.seedColor,
    this.artworkPath,
    this.size = 42.0,
    this.corner,
    this.glyph = AppGlyphs.musicNote,
    this.isActive = false,
  });

  static final Map<String, bool> _existsCache = <String, bool>{};

  static bool _fileExistsCached(String path) {
    final cached = _existsCache[path];
    if (cached != null) return cached;
    if (_existsCache.length >= 2048) {
      _existsCache.clear();
    }
    final exists = File(path).existsSync();
    _existsCache[path] = exists;
    return exists;
  }

  final Color seedColor;
  final String? artworkPath;
  final double size;
  final double? corner;
  final Glyph glyph;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    final resolvedCorner = corner ?? AppCorner.fit(size);
    final shape = AppShape.all(resolvedCorner);
    final path = artworkPath;
    if (path != null && path.isNotEmpty && _fileExistsCached(path)) {
      return SizedBox.square(
        dimension: size,
        child: ClipPath(
          clipper: ShapeBorderClipper(
            shape: shape,
            textDirection: Directionality.maybeOf(context),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.file(
                File(path),
                fit: BoxFit.cover,
                gaplessPlayback: true,
                cacheWidth: (size * 2).round().clamp(64, 600),
                errorBuilder: (_, _, _) {
                  _existsCache[path] = false;
                  return _fallback(shape);
                },
              ),
              if (isActive)
                ColoredBox(
                  color: Colors.black.withValues(alpha: 0.28),
                  child: Center(
                    child: GlyphIcon(
                      AppGlyphs.equalizer,
                      size: size * 0.44,
                      color: Colors.white,
                      fill: 1.0,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    return _fallback(shape);
  }

  Widget _fallback(OutlinedBorder shape) {
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: shape,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              seedColor,
              seedColor.shiftTone(-18),
            ],
          ),
        ),
        child: Center(
          child: GlyphIcon(
            isActive ? AppGlyphs.equalizer : glyph,
            size: size * 0.46,
            color: Colors.white,
            fill: 1.0,
          ),
        ),
      ),
    );
  }
}
