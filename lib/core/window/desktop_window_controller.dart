import 'dart:io';

import 'package:flutter/services.dart';

/// Safe native Windows window chrome bridge for integrated borderless caption
/// dragging, minimize, maximize/restore, always-on-top pin, DWM Acrylic
/// backdrop, dark theme sync, and system tray minimize-on-close controls.
abstract final class DesktopWindowController {
  static const MethodChannel _channel = MethodChannel(
    'com.liquidplayer.liquid_player/window',
  );

  static VoidCallback? _onTrayTogglePlay;
  static VoidCallback? _onTrayNextTrack;
  static VoidCallback? _onTrayQuit;
  static bool _handlerRegistered = false;

  static bool get isSupported => Platform.isWindows;

  static void setTrayActionHandler({
    VoidCallback? onTogglePlay,
    VoidCallback? onNextTrack,
    VoidCallback? onQuit,
  }) {
    _onTrayTogglePlay = onTogglePlay;
    _onTrayNextTrack = onNextTrack;
    _onTrayQuit = onQuit;
    if (!isSupported) return;
    if (onTogglePlay == null && onNextTrack == null && onQuit == null) {
      if (_handlerRegistered) {
        _channel.setMethodCallHandler(null);
        _handlerRegistered = false;
      }
      return;
    }
    if (!_handlerRegistered) {
      _handlerRegistered = true;
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'trayAction') {
          final args = call.arguments;
          final action = args is Map ? args['action'] as String? : null;
          switch (action) {
            case 'togglePlay':
              _onTrayTogglePlay?.call();
            case 'nextTrack':
              _onTrayNextTrack?.call();
            case 'quit':
              _onTrayQuit?.call();
          }
        }
      });
    }
  }

  static Future<void> startDragging() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('startDragging');
    } catch (_) {}
  }

  static Future<void> minimize() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('minimize');
    } catch (_) {}
  }

  static Future<bool> toggleMaximize() async {
    if (!isSupported) return false;
    try {
      return (await _channel.invokeMethod<bool>('toggleMaximize')) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> isMaximized() async {
    if (!isSupported) return false;
    try {
      return (await _channel.invokeMethod<bool>('isMaximized')) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> setAlwaysOnTop(bool value) async {
    if (!isSupported) return false;
    try {
      return (await _channel.invokeMethod<bool>('setAlwaysOnTop', {
            'value': value,
          })) ??
          value;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setTheme({required bool isDark}) async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('setTheme', {'isDark': isDark});
    } catch (_) {}
  }

  static Future<void> setWindowBackdrop({
    required bool enabled,
    required bool isDark,
  }) async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('setWindowBackdrop', {
        'enabled': enabled,
        'isDark': isDark,
      });
    } catch (_) {}
  }

  static Future<void> close() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('close');
    } catch (_) {}
  }

  static Future<void> hideToTray() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('hideToTray');
    } catch (_) {}
  }

  static Future<void> exitApp() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('exitApp');
    } catch (_) {}
  }

  static Future<bool> setMinimizeToTrayOnClose(bool value) async {
    if (!isSupported) return value;
    try {
      return (await _channel.invokeMethod<bool>('setMinimizeToTrayOnClose', {
            'value': value,
          })) ??
          value;
    } catch (_) {
      return value;
    }
  }
}
