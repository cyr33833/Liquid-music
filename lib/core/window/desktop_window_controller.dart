import 'dart:io';

import 'package:flutter/services.dart';

/// Safe native Windows window chrome bridge for integrated borderless caption
/// dragging, minimize, maximize/restore, always-on-top pin, and DWM dark sync.
abstract final class DesktopWindowController {
  static const MethodChannel _channel = MethodChannel(
    'com.liquidplayer.liquid_player/window',
  );

  static bool get isSupported => Platform.isWindows;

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

  static Future<void> close() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('close');
    } catch (_) {}
  }
}
