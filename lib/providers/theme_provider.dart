import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart' show Brightness, Color, ColorScheme, ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rust_core/rust_core.dart';

import '../core/window/desktop_window_controller.dart';
import '../database/ui_settings_store.dart';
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
    this.sidebarTranslucent = false,
    this.sidebarExpanded = true,
    this.alwaysOnTop = false,
    this.minimizeToTrayOnClose = true,
    this.selectedNavIndex = 0,
    this.activeTrackIndex = 0,
    this.isPlaying = false,
    this.lyricsDisplayMode = LyricsDisplayMode.bilingual,
    this.customSeedColorOverride,
    this.desktopBackdropActive = false,
    this.immersiveOverlayCount = 0,
    this.fullscreenLyricsOpen = false,
  });

  final LiquidGlassMode glassMode;
  final ThemeMode themeMode;
  final ColorStyle colorStyle;
  final bool sidebarTranslucent;
  final bool sidebarExpanded;
  final bool alwaysOnTop;
  final bool minimizeToTrayOnClose;
  final int selectedNavIndex;
  final int activeTrackIndex;
  final bool isPlaying;
  final LyricsDisplayMode lyricsDisplayMode;
  final Color? customSeedColorOverride;
  final bool desktopBackdropActive;
  final int immersiveOverlayCount;
  final bool fullscreenLyricsOpen;

  bool get isImmersiveOverlayOpen => immersiveOverlayCount > 0;

  DemoTrackSpec get activeTrack =>
      kDemoLosslessTracks[activeTrackIndex % kDemoLosslessTracks.length];

  Color get seedColor => customSeedColorOverride ?? activeTrack.seedColor;

  ColorScheme schemeFor(Brightness brightness) => seededColorScheme(
    seedColor: seedColor,
    brightness: brightness,
    style: colorStyle,
  );

  AppUiState copyWith({
    LiquidGlassMode? glassMode,
    ThemeMode? themeMode,
    ColorStyle? colorStyle,
    bool? sidebarTranslucent,
    bool? sidebarExpanded,
    bool? alwaysOnTop,
    bool? minimizeToTrayOnClose,
    int? selectedNavIndex,
    int? activeTrackIndex,
    bool? isPlaying,
    LyricsDisplayMode? lyricsDisplayMode,
    Color? customSeedColorOverride,
    bool clearCustomSeed = false,
    bool? desktopBackdropActive,
    int? immersiveOverlayCount,
    bool? fullscreenLyricsOpen,
  }) {
    return AppUiState(
      glassMode: glassMode ?? this.glassMode,
      themeMode: themeMode ?? this.themeMode,
      colorStyle: colorStyle ?? this.colorStyle,
      sidebarTranslucent: sidebarTranslucent ?? this.sidebarTranslucent,
      sidebarExpanded: sidebarExpanded ?? this.sidebarExpanded,
      alwaysOnTop: alwaysOnTop ?? this.alwaysOnTop,
      minimizeToTrayOnClose:
          minimizeToTrayOnClose ?? this.minimizeToTrayOnClose,
      selectedNavIndex: selectedNavIndex ?? this.selectedNavIndex,
      activeTrackIndex: activeTrackIndex ?? this.activeTrackIndex,
      isPlaying: isPlaying ?? this.isPlaying,
      lyricsDisplayMode: lyricsDisplayMode ?? this.lyricsDisplayMode,
      customSeedColorOverride: clearCustomSeed
          ? null
          : (customSeedColorOverride ?? this.customSeedColorOverride),
      desktopBackdropActive:
          desktopBackdropActive ?? this.desktopBackdropActive,
      immersiveOverlayCount:
          immersiveOverlayCount ?? this.immersiveOverlayCount,
      fullscreenLyricsOpen:
          fullscreenLyricsOpen ?? this.fullscreenLyricsOpen,
    );
  }
}

final uiSettingsStoreProvider = Provider<UiSettingsStore>((ref) {
  final isFlutterTest = Platform.environment.containsKey('FLUTTER_TEST');
  return UiSettingsStore(enabled: !isFlutterTest);
});

class AppUiNotifier extends Notifier<AppUiState> {
  late UiSettingsStore _cachedStore;
  PersistedUiSettings? _latestPersistedSettings;

  static T _parseEnum<T extends Enum>(
    List<T> values,
    String? name,
    T fallback,
  ) {
    if (name == null || name.isEmpty) return fallback;
    for (final value in values) {
      if (value.name == name) return value;
    }
    return fallback;
  }

  PersistedUiSettings _snapshotFromState(AppUiState value) {
    return PersistedUiSettings(
      themeModeName: value.themeMode.name,
      glassModeName: value.glassMode.name,
      colorStyleName: value.colorStyle.name,
      sidebarTranslucent: value.sidebarTranslucent,
      sidebarExpanded: value.sidebarExpanded,
      alwaysOnTop: value.alwaysOnTop,
      minimizeToTrayOnClose: value.minimizeToTrayOnClose,
      lyricsDisplayModeName: value.lyricsDisplayMode.name,
    );
  }

  @override
  AppUiState build() {
    _cachedStore = ref.read(uiSettingsStoreProvider);
    ref.onDispose(() {
      final snap = _latestPersistedSettings;
      if (snap != null) {
        _cachedStore.saveSync(snap);
      }
    });

    final saved = _cachedStore.loadSync();
    if (saved == null) {
      const initial = AppUiState();
      _latestPersistedSettings = _snapshotFromState(initial);
      return initial;
    }

    final initial = AppUiState(
      themeMode: _parseEnum(
        ThemeMode.values,
        saved.themeModeName,
        ThemeMode.system,
      ),
      glassMode: _parseEnum(
        LiquidGlassMode.values,
        saved.glassModeName,
        LiquidGlassMode.standard,
      ),
      colorStyle: _parseEnum(
        ColorStyle.values,
        saved.colorStyleName,
        ColorStyle.vivid,
      ),
      sidebarTranslucent: saved.sidebarTranslucent ?? false,
      sidebarExpanded: saved.sidebarExpanded ?? true,
      alwaysOnTop: saved.alwaysOnTop ?? false,
      minimizeToTrayOnClose: saved.minimizeToTrayOnClose ?? true,
      lyricsDisplayMode: _parseEnum(
        LyricsDisplayMode.values,
        saved.lyricsDisplayModeName,
        LyricsDisplayMode.bilingual,
      ),
    );
    _latestPersistedSettings = _snapshotFromState(initial);
    return initial;
  }

  void persistSettingsNow({bool sync = false}) {
    final snap = _snapshotFromState(state);
    _latestPersistedSettings = snap;
    if (sync) {
      _cachedStore.saveSync(snap);
    } else {
      unawaited(_cachedStore.save(snap));
    }
  }

  void setDesktopBackdropActive(bool active) {
    if (state.desktopBackdropActive == active) return;
    state = state.copyWith(desktopBackdropActive: active);
  }

  void pushImmersiveOverlay({bool isFullscreenLyrics = false}) {
    state = state.copyWith(
      immersiveOverlayCount: state.immersiveOverlayCount + 1,
      fullscreenLyricsOpen:
          isFullscreenLyrics ? true : state.fullscreenLyricsOpen,
    );
  }

  void popImmersiveOverlay({bool isFullscreenLyrics = false}) {
    final nextCount = (state.immersiveOverlayCount - 1).clamp(0, 99);
    state = state.copyWith(
      immersiveOverlayCount: nextCount,
      fullscreenLyricsOpen: (isFullscreenLyrics || nextCount == 0)
          ? false
          : state.fullscreenLyricsOpen,
    );
  }

  void setGlassMode(LiquidGlassMode mode) {
    state = state.copyWith(glassMode: mode);
    persistSettingsNow();
  }

  void setThemeMode(ThemeMode mode) {
    state = state.copyWith(themeMode: mode);
    persistSettingsNow();
  }

  void setColorStyle(ColorStyle style) {
    state = state.copyWith(colorStyle: style);
    persistSettingsNow();
  }

  void toggleSidebarTranslucent(bool value) {
    state = state.copyWith(sidebarTranslucent: value);
    persistSettingsNow();
  }

  void toggleSidebarExpanded() {
    state = state.copyWith(sidebarExpanded: !state.sidebarExpanded);
    persistSettingsNow();
  }

  Future<void> toggleAlwaysOnTop() async {
    final next = !state.alwaysOnTop;
    state = state.copyWith(alwaysOnTop: next);
    persistSettingsNow();
    await DesktopWindowController.setAlwaysOnTop(next);
  }

  Future<void> toggleMinimizeToTrayOnClose(bool value) async {
    state = state.copyWith(minimizeToTrayOnClose: value);
    persistSettingsNow();
    await DesktopWindowController.setMinimizeToTrayOnClose(value);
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
    persistSettingsNow();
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
