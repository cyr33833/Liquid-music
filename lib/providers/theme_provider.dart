import 'package:flutter/material.dart' show Brightness, Color, ColorScheme, ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rust_core/rust_core.dart';

import '../core/window/desktop_window_controller.dart';
import '../ui/ui.dart';

enum LyricsDisplayMode {
  bilingual,
  originalOnly,
  translationOnly;

  String get label => switch (this) {
    bilingual => '双语对照',
    originalOnly => '仅原文',
    translationOnly => '仅译文',
  };
}

class DemoTrackSpec {
  const DemoTrackSpec({
    required this.title,
    required this.artist,
    required this.album,
    required this.formatBadge,
    required this.seedColor,
    required this.progress,
    required this.positionLabel,
    required this.durationLabel,
    required this.originalLyric,
    required this.translatedLyric,
  });

  final String title;
  final String artist;
  final String album;
  final String formatBadge;
  final Color seedColor;
  final double progress;
  final String positionLabel;
  final String durationLabel;
  final String originalLyric;
  final String translatedLyric;
}

const List<DemoTrackSpec> kDemoLosslessTracks = [
  DemoTrackSpec(
    title: 'Time (50th Anniversary Remaster)',
    artist: 'Pink Floyd',
    album: 'The Dark Side of the Moon',
    formatBadge: 'FLAC · 24-bit / 96 kHz',
    seedColor: Color(0xFF0A84FF),
    progress: 0.38,
    positionLabel: '02:38',
    durationLabel: '06:53',
    originalLyric: '[02:38.10] Morning light reflects across the quiet river',
    translatedLyric: '[02:38.10] 晨光映照在宁静的河面上',
  ),
  DemoTrackSpec(
    title: 'First Love (2022 Mix)',
    artist: '宇多田ヒカル',
    album: 'First Love [Hi-Res Edition]',
    formatBadge: 'FLAC · 24-bit / 96 kHz',
    seedColor: Color(0xFF8E54E9),
    progress: 0.54,
    positionLabel: '02:16',
    durationLabel: '04:17',
    originalLyric: '[02:16.40] ガラスの海に響くメロディ',
    translatedLyric: '[02:16.40] 玻璃之海中回响的旋律',
  ),
  DemoTrackSpec(
    title: 'Hotel California (Unplugged)',
    artist: 'Eagles',
    album: 'Hell Freezes Over',
    formatBadge: 'FLAC · 24-bit / 192 kHz',
    seedColor: Color(0xFFE66828),
    progress: 0.62,
    positionLabel: '04:25',
    durationLabel: '07:12',
    originalLyric: '[04:25.00] Golden sunset glowing over the canyon road',
    translatedLyric: '[04:25.00] 金色夕阳照亮峡谷公路',
  ),
  DemoTrackSpec(
    title: 'Random Access Memories',
    artist: 'Daft Punk',
    album: 'Random Access Memories',
    formatBadge: 'FLAC · 24-bit / 88.2 kHz',
    seedColor: Color(0xFF1E9E6A),
    progress: 0.29,
    positionLabel: '01:18',
    durationLabel: '04:34',
    originalLyric: '[01:18.50] Pure lossless frequency in full motion',
    translatedLyric: '[01:18.50] 纯净无损频率全速律动',
  ),
];

class AppUiState {
  const AppUiState({
    this.glassMode = LiquidGlassMode.standard,
    this.themeMode = ThemeMode.system,
    this.colorStyle = ColorStyle.vivid,
    this.isPureBlack = false,
    this.sidebarTranslucent = false,
    this.sidebarExpanded = true,
    this.alwaysOnTop = false,
    this.selectedNavIndex = 0,
    this.activeTrackIndex = 0,
    this.isPlaying = false,
    this.lyricsDisplayMode = LyricsDisplayMode.bilingual,
    this.customSeedColorOverride,
  });

  final LiquidGlassMode glassMode;
  final ThemeMode themeMode;
  final ColorStyle colorStyle;
  final bool isPureBlack;
  final bool sidebarTranslucent;
  final bool sidebarExpanded;
  final bool alwaysOnTop;
  final int selectedNavIndex;
  final int activeTrackIndex;
  final bool isPlaying;
  final LyricsDisplayMode lyricsDisplayMode;
  final Color? customSeedColorOverride;

  DemoTrackSpec get activeTrack =>
      kDemoLosslessTracks[activeTrackIndex % kDemoLosslessTracks.length];

  Color get seedColor => customSeedColorOverride ?? activeTrack.seedColor;

  ColorScheme schemeFor(Brightness brightness) => seededColorScheme(
    seedColor: seedColor,
    brightness: brightness,
    style: colorStyle,
    isPureBlack: isPureBlack,
  );

  AppUiState copyWith({
    LiquidGlassMode? glassMode,
    ThemeMode? themeMode,
    ColorStyle? colorStyle,
    bool? isPureBlack,
    bool? sidebarTranslucent,
    bool? sidebarExpanded,
    bool? alwaysOnTop,
    int? selectedNavIndex,
    int? activeTrackIndex,
    bool? isPlaying,
    LyricsDisplayMode? lyricsDisplayMode,
    Color? customSeedColorOverride,
    bool clearCustomSeed = false,
  }) {
    return AppUiState(
      glassMode: glassMode ?? this.glassMode,
      themeMode: themeMode ?? this.themeMode,
      colorStyle: colorStyle ?? this.colorStyle,
      isPureBlack: isPureBlack ?? this.isPureBlack,
      sidebarTranslucent: sidebarTranslucent ?? this.sidebarTranslucent,
      sidebarExpanded: sidebarExpanded ?? this.sidebarExpanded,
      alwaysOnTop: alwaysOnTop ?? this.alwaysOnTop,
      selectedNavIndex: selectedNavIndex ?? this.selectedNavIndex,
      activeTrackIndex: activeTrackIndex ?? this.activeTrackIndex,
      isPlaying: isPlaying ?? this.isPlaying,
      lyricsDisplayMode: lyricsDisplayMode ?? this.lyricsDisplayMode,
      customSeedColorOverride: clearCustomSeed
          ? null
          : (customSeedColorOverride ?? this.customSeedColorOverride),
    );
  }
}

class AppUiNotifier extends Notifier<AppUiState> {
  @override
  AppUiState build() => const AppUiState();

  void setGlassMode(LiquidGlassMode mode) {
    state = state.copyWith(glassMode: mode);
  }

  void setThemeMode(ThemeMode mode) {
    state = state.copyWith(themeMode: mode);
  }

  void setColorStyle(ColorStyle style) {
    state = state.copyWith(colorStyle: style);
  }

  void togglePureBlack(bool value) {
    state = state.copyWith(isPureBlack: value);
  }

  void toggleSidebarTranslucent(bool value) {
    state = state.copyWith(sidebarTranslucent: value);
  }

  void toggleSidebarExpanded() {
    state = state.copyWith(sidebarExpanded: !state.sidebarExpanded);
  }

  Future<void> toggleAlwaysOnTop() async {
    final next = !state.alwaysOnTop;
    state = state.copyWith(alwaysOnTop: next);
    await DesktopWindowController.setAlwaysOnTop(next);
  }

  void selectDestination(int index) {
    state = state.copyWith(selectedNavIndex: index);
  }

  void selectTrack(int index) {
    state = state.copyWith(
      activeTrackIndex: index % kDemoLosslessTracks.length,
      isPlaying: true,
      clearCustomSeed: true,
    );
  }

  void setCustomSeedColor(Color color) {
    state = state.copyWith(customSeedColorOverride: color);
  }

  void nextTrack() {
    state = state.copyWith(
      activeTrackIndex:
          (state.activeTrackIndex + 1) % kDemoLosslessTracks.length,
    );
  }

  void togglePlay() {
    state = state.copyWith(isPlaying: !state.isPlaying);
  }

  void setLyricsDisplayMode(LyricsDisplayMode mode) {
    state = state.copyWith(lyricsDisplayMode: mode);
  }
}

final appUiProvider = NotifierProvider<AppUiNotifier, AppUiState>(
  AppUiNotifier.new,
);

final rustCoreStatusProvider = Provider<RustCoreStatus>((ref) {
  if (isRustCoreInitialized) {
    return getRustCoreStatus();
  }
  return const RustCoreStatus(
    version: '0.1.0 (uninitialized)',
    loftyReady: true,
    supportedFormats: ['FLAC', 'WAV', 'MP3', 'AAC', 'M4A', 'OGG', 'OPUS'],
    targetArch: 'x86_64',
  );
});
