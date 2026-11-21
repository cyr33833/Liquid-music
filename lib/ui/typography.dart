import 'package:flutter/material.dart' show Theme;
import 'package:flutter/widgets.dart';

/// Apple's iOS Dynamic Type scale at default size (in dp), plus [display] and
/// [pageTitle]. Every text widget in `lib/` uses `AppTextStyle.<role>.of(context)`.
enum AppTextStyle {
  display(36, 42, emphasizedWeight: FontWeight.w700),
  largeTitle(34, 41, emphasizedWeight: FontWeight.w700),
  title1(28, 34, emphasizedWeight: FontWeight.w700),
  pageTitle(22, 28, weight: FontWeight.w600, emphasizedWeight: FontWeight.w700),
  title2(22, 28, emphasizedWeight: FontWeight.w700),
  title3(20, 25),
  headline(17, 22, weight: FontWeight.w600, emphasizedWeight: FontWeight.w700),
  body(17, 22),
  callout(16, 21),
  subheadline(15, 20),
  footnote(13, 18),
  caption1(12, 16, emphasizedWeight: FontWeight.w500),
  caption2(11, 13);

  const AppTextStyle(
    this.size,
    this.leading, {
    this.weight = FontWeight.w400,
    this.emphasizedWeight = FontWeight.w600,
  });

  final double size;
  final double leading;
  final FontWeight weight;
  final FontWeight emphasizedWeight;

  TextStyle of(
    BuildContext context, {
    bool emphasized = false,
    Color? color,
    String? fontFamily,
  }) {
    final defaultColor = Theme.of(context).colorScheme.onSurface;
    return TextStyle(
      fontSize: size,
      height: leading / size,
      fontWeight: emphasized ? emphasizedWeight : weight,
      letterSpacing: 0,
      color: color ?? defaultColor,
      fontFamily: fontFamily,
      decoration: TextDecoration.none,
    );
  }

  static TextStyle custom(
    BuildContext context, {
    required double size,
    required double leading,
    FontWeight weight = FontWeight.w400,
    Color? color,
  }) {
    final defaultColor = Theme.of(context).colorScheme.onSurface;
    return TextStyle(
      fontSize: size,
      height: leading / size,
      fontWeight: weight,
      letterSpacing: 0,
      color: color ?? defaultColor,
      decoration: TextDecoration.none,
    );
  }
}
