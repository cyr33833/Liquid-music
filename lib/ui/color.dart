import 'dart:math' as math;

import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/material.dart' show ColorScheme, Colors;
import 'package:flutter/widgets.dart';

enum ColorStyle {
  vivid,
  tinted,
  soft,
  monochrome;

  String get label => switch (this) {
    vivid => '鲜明 (Vivid)',
    tinted => '浸染 (Tinted)',
    soft => '柔和 (Soft)',
    monochrome => '极简黑白 (Mono)',
  };
}

/// Builds the FlClash / Prism UI seeded ColorScheme:
/// - Neutral surfaces stay near gray (chroma capped at 3.0, paper at 1.5),
///   except [ColorStyle.tinted] which washes surfaces with 1/6 seed chroma (cap 10).
/// - Dark mode spreads surface levels (`tones 6 -> 15 -> 21 -> 27`) and lifts
///   `onSurface` to tone 97 for balanced APCA contrast.
ColorScheme seededColorScheme({
  required Color seedColor,
  required Brightness brightness,
  ColorStyle style = ColorStyle.vivid,
}) {
  final dark = brightness == Brightness.dark;
  final hsl = HSLColor.fromColor(seedColor);
  final hue = hsl.hue;
  final seedSat = hsl.saturation;

  final isMono = style == ColorStyle.monochrome || seedSat < 0.03;

  final surfaceSat = isMono
      ? 0.0
      : switch (style) {
          ColorStyle.tinted => math.min(seedSat * 0.18, 0.14),
          ColorStyle.vivid || ColorStyle.soft => math.min(seedSat * 0.04, 0.03),
          ColorStyle.monochrome => 0.0,
        };
  final paperSat = style == ColorStyle.tinted
      ? surfaceSat
      : math.min(surfaceSat, 0.015);

  Color toneColor(double tone, double sat) {
    final l = clampDouble(tone / 100.0, 0.0, 1.0);
    return HSLColor.fromAHSL(1.0, hue, clampDouble(sat, 0.0, 1.0), l).toColor();
  }

  final primarySat = isMono
      ? 0.0
      : switch (style) {
          ColorStyle.vivid ||
          ColorStyle.tinted => clampDouble(seedSat, 0.55, 0.92),
          ColorStyle.soft => clampDouble(seedSat * 0.55, 0.30, 0.52),
          ColorStyle.monochrome => 0.0,
        };

  final seedLightness = hsl.lightness * 100.0;
  final primaryTone = isMono
      ? (dark ? 92.0 : 14.0)
      : (dark
            ? clampDouble(seedLightness + 12.0, 58.0, 75.0)
            : clampDouble(seedLightness, 38.0, 56.0));
  final primaryColor =
      (!isMono &&
          style != ColorStyle.soft &&
          !dark &&
          seedLightness >= 35.0 &&
          seedLightness <= 60.0)
      ? seedColor
      : toneColor(primaryTone, primarySat);
  final onPrimaryColor = primaryTone > 62.0
      ? toneColor(10.0, primarySat * 0.4)
      : Colors.white;

  final containerSat = isMono ? 0.0 : math.min(primarySat, 0.48);
  final primaryContainer = toneColor(dark ? 30.0 : 90.0, containerSat);
  final onPrimaryContainer = toneColor(dark ? 90.0 : 30.0, containerSat);

  final secondarySat = isMono ? 0.0 : primarySat * 0.42;
  final secondary = toneColor(dark ? 74.0 : 42.0, secondarySat);
  final onSecondary = dark ? toneColor(14.0, secondarySat) : Colors.white;
  final secondaryContainer = toneColor(dark ? 26.0 : 90.0, secondarySat);
  final onSecondaryContainer = toneColor(dark ? 90.0 : 22.0, secondarySat);

  final tertiaryHue = (hue + 45.0) % 360.0;
  Color tertiaryTone(double tone, double sat) => HSLColor.fromAHSL(
    1.0,
    tertiaryHue,
    isMono ? 0.0 : sat,
    clampDouble(tone / 100.0, 0.0, 1.0),
  ).toColor();

  final surfaceTone = dark ? 6.0 : 95.5;
  final cardTone = dark ? 15.0 : 99.0;
  final blockTone = dark ? 21.0 : 94.5;
  final insetTone = dark ? 27.0 : 91.0;
  final lowTone = dark ? 10.5 : 96.0;
  final lowestTone = dark ? 4.0 : 100.0;
  final dimTone = dark ? 6.0 : 88.0;

  final baseScheme = ColorScheme(
    brightness: brightness,
    primary: primaryColor,
    onPrimary: onPrimaryColor,
    primaryContainer: primaryContainer,
    onPrimaryContainer: onPrimaryContainer,
    secondary: secondary,
    onSecondary: onSecondary,
    secondaryContainer: secondaryContainer,
    onSecondaryContainer: onSecondaryContainer,
    tertiary: tertiaryTone(dark ? 76.0 : 42.0, primarySat * 0.6),
    onTertiary: dark
        ? tertiaryTone(15.0, primarySat * 0.5)
        : const Color(0xFFFFFFFF),
    tertiaryContainer: tertiaryTone(dark ? 28.0 : 90.0, primarySat * 0.45),
    onTertiaryContainer: tertiaryTone(dark ? 90.0 : 24.0, primarySat * 0.5),
    error: dark ? const Color(0xFFFFB4AB) : const Color(0xFFBA1A1A),
    onError: dark ? const Color(0xFF690005) : Colors.white,
    errorContainer: dark ? const Color(0xFF93000A) : const Color(0xFFFFDAD6),
    onErrorContainer: dark ? const Color(0xFFFFDAD6) : const Color(0xFF410002),
    surface: toneColor(surfaceTone, paperSat),
    onSurface: toneColor(dark ? 97.0 : 10.0, surfaceSat * 0.5),
    onSurfaceVariant: toneColor(dark ? 74.0 : 37.0, surfaceSat * 0.8),
    surfaceBright: toneColor(cardTone, paperSat),
    surfaceDim: toneColor(dimTone, surfaceSat),
    surfaceContainerLowest: toneColor(lowestTone, paperSat),
    surfaceContainerLow: toneColor(lowTone, surfaceSat),
    surfaceContainer: toneColor(dark ? cardTone : 94.5, surfaceSat),
    surfaceContainerHigh: toneColor(blockTone, surfaceSat),
    surfaceContainerHighest: toneColor(insetTone, surfaceSat),
    outline: toneColor(dark ? 54.0 : 52.0, surfaceSat),
    outlineVariant: toneColor(dark ? 29.0 : 82.0, math.min(surfaceSat, 0.04)),
    shadow: Colors.black,
    scrim: Colors.black,
    inverseSurface: toneColor(dark ? 92.0 : 18.0, surfaceSat),
    onInverseSurface: toneColor(dark ? 16.0 : 95.0, surfaceSat),
    inversePrimary: toneColor(dark ? 40.0 : 80.0, primarySat),
    surfaceTint: primaryColor,
  );

  return baseScheme;
}

extension ColorExtension on Color {
  Color get opacity85 => withValues(alpha: 0.85);
  Color get opacity80 => withValues(alpha: 0.80);
  Color get opacity60 => withValues(alpha: 0.60);
  Color get opacity50 => withValues(alpha: 0.50);
  Color get opacity42 => withValues(alpha: 0.42);
  Color get opacity38 => withValues(alpha: 0.38);
  Color get opacity30 => withValues(alpha: 0.30);
  Color get opacity20 => withValues(alpha: 0.20);
  Color get opacity15 => withValues(alpha: 0.15);
  Color get opacity14 => withValues(alpha: 0.14);
  Color get opacity12 => withValues(alpha: 0.12);
  Color get opacity10 => withValues(alpha: 0.10);
  Color get opacity08 => withValues(alpha: 0.08);
  Color get opacity04 => withValues(alpha: 0.04);
  Color get opacity0 => withValues(alpha: 0.0);

  double get tone => HSLColor.fromColor(this).lightness * 100.0;

  Color shiftTone(double delta) {
    final hsl = HSLColor.fromColor(this);
    final nextLightness = clampDouble(hsl.lightness + delta / 100.0, 0.0, 1.0);
    return hsl.withLightness(nextLightness).toColor();
  }

  String get hex {
    final value = toARGB32();
    final red = (value >> 16) & 0xFF;
    final green = (value >> 8) & 0xFF;
    final blue = value & 0xFF;
    return '#${red.toRadixString(16).padLeft(2, '0')}'
            '${green.toRadixString(16).padLeft(2, '0')}'
            '${blue.toRadixString(16).padLeft(2, '0')}'
        .toUpperCase();
  }
}

extension ColorSchemeExtension on ColorScheme {
  Color get modalScrim => alertScrim;

  Color get alertScrim =>
      scrim.withValues(alpha: brightness == Brightness.dark ? 0.48 : 0.20);

  Color get destructive =>
      Color(brightness == Brightness.dark ? 0xFFFF4245 : 0xFFFF383C);

  Color get success =>
      Color(brightness == Brightness.dark ? 0xFF81C784 : 0xFF2E7D32);

  Color get onSuccess =>
      Color(brightness == Brightness.dark ? 0xFF0A2E0F : 0xFFFFFFFF);

  Color get successContainer =>
      Color(brightness == Brightness.dark ? 0xFF1B3B1E : 0xFFDFF2E1);

  Color get onSuccessContainer =>
      Color(brightness == Brightness.dark ? 0xFFB9E4C9 : 0xFF143C18);

  Color get warning =>
      Color(brightness == Brightness.dark ? 0xFFFFB74D : 0xFFEF6C00);

  Color get onWarning =>
      Color(brightness == Brightness.dark ? 0xFF3E1D00 : 0xFFFFFFFF);

  Color get warningContainer =>
      Color(brightness == Brightness.dark ? 0xFF422C12 : 0xFFFFECCF);

  Color get onWarningContainer =>
      Color(brightness == Brightness.dark ? 0xFFFFD8A8 : 0xFF4A2500);

  Color get chromeSurface => brightness == Brightness.dark
      ? surfaceContainerLow
      : surfaceContainerHighest;

  Color get dividerColor => onSurface.opacity14;

  Color get neutralSelectedSurface => brightness == Brightness.dark
      ? Colors.white.withValues(alpha: 0.12)
      : surfaceBright;

  Color get neutralSelectedBorder => brightness == Brightness.dark
      ? Colors.white.withValues(alpha: 0.10)
      : Colors.black.withValues(alpha: 0.08);

  Color get neutralSelectedForeground =>
      brightness == Brightness.dark ? Colors.white : onSurface;

  Color get segmentTrackSurface => brightness == Brightness.dark
      ? Colors.white.withValues(alpha: 0.05)
      : Colors.black.withValues(alpha: 0.05);

  Color get segmentTrackBorder => brightness == Brightness.dark
      ? Colors.white.withValues(alpha: 0.07)
      : Colors.black.withValues(alpha: 0.06);

  Color get inputRestingBorder => brightness == Brightness.dark
      ? Colors.white.withValues(alpha: 0.12)
      : Colors.black.withValues(alpha: 0.12);

  Color get inputFocusedBorder => brightness == Brightness.dark
      ? Colors.white.withValues(alpha: 0.34)
      : Colors.black.withValues(alpha: 0.34);

  ColorScheme get elevated {
    if (brightness != Brightness.dark) {
      return this;
    }
    final step = surfaceContainerHigh.tone - surfaceContainer.tone;
    return copyWith(
      surface: surfaceContainer,
      surfaceContainerLow: surfaceContainer,
      surfaceContainer: surfaceContainerHigh,
      surfaceContainerHigh: surfaceContainerHighest,
      surfaceContainerHighest: surfaceContainerHighest.shiftTone(step),
    );
  }
}
