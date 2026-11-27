import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

@immutable
class AndroidAppPaths {
  const AndroidAppPaths({
    required this.filesDir,
    required this.artworkCacheDir,
    required this.defaultMusicDir,
  });

  final String filesDir;
  final String artworkCacheDir;
  final String defaultMusicDir;
}

@immutable
class AndroidDirectoryPickResult {
  const AndroidDirectoryPickResult({
    this.path,
    this.errorMessage,
  });

  final String? path;
  final String? errorMessage;

  bool get isCancelled => path == null && errorMessage == null;
}

/// Platform channel bridge to Android native paths, MediaStore/audio storage
/// runtime permissions, and native SAF directory picker.
abstract final class AndroidPlatformBridge {
  static const MethodChannel _channel = MethodChannel(
    'com.liquidplayer.liquid_player/system',
  );

  static String? cachedDefaultMusicDir;

  static Future<AndroidAppPaths?> getAppPaths() async {
    if (kIsWeb || !Platform.isAndroid) return null;
    try {
      final map = await _channel.invokeMapMethod<Object?, Object?>(
        'getAppPaths',
      );
      if (map == null) return null;
      final filesDir = map['filesDir'] as String? ?? '';
      final cacheDir = map['artworkCacheDir'] as String? ?? '';
      final musicDir = map['defaultMusicDir'] as String? ?? '';
      if (musicDir.isNotEmpty) {
        cachedDefaultMusicDir = musicDir;
      }
      return AndroidAppPaths(
        filesDir: filesDir,
        artworkCacheDir: cacheDir,
        defaultMusicDir: musicDir,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<bool> hasAudioPermission() async {
    if (kIsWeb || !Platform.isAndroid) return true;
    try {
      return (await _channel.invokeMethod<bool>('hasAudioPermission')) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> requestAudioPermission() async {
    if (kIsWeb || !Platform.isAndroid) return true;
    try {
      return (await _channel.invokeMethod<bool>('requestAudioPermission')) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<AndroidDirectoryPickResult> pickDirectoryWithResult() async {
    if (kIsWeb || !Platform.isAndroid) {
      return const AndroidDirectoryPickResult();
    }
    try {
      final path = await _channel.invokeMethod<String>('pickDirectory');
      if (path != null && path.trim().isNotEmpty) {
        return AndroidDirectoryPickResult(path: path.trim());
      }
      return const AndroidDirectoryPickResult();
    } on PlatformException catch (e) {
      final msg = e.message?.trim();
      return AndroidDirectoryPickResult(
        errorMessage: (msg != null && msg.isNotEmpty)
            ? msg
            : '无法选择该目录，请重新选择具体的音乐子文件夹',
      );
    } catch (_) {
      return const AndroidDirectoryPickResult(
        errorMessage: '打开系统目录选择器失败，请重试',
      );
    }
  }

  static Future<String?> pickDirectory() async {
    final res = await pickDirectoryWithResult();
    return res.path;
  }
}
