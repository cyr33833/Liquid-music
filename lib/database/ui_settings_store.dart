import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'library_database.dart';

/// Persisted snapshot of all appearance, layout, and window preferences so
/// user selections survive cold restarts cleanly.
@immutable
class PersistedUiSettings {
  const PersistedUiSettings({
    this.themeModeName,
    this.glassModeName,
    this.colorStyleName,
    this.sidebarTranslucent,
    this.sidebarExpanded,
    this.alwaysOnTop,
    this.minimizeToTrayOnClose,
    this.lyricsDisplayModeName,
  });

  final String? themeModeName;
  final String? glassModeName;
  final String? colorStyleName;
  final bool? sidebarTranslucent;
  final bool? sidebarExpanded;
  final bool? alwaysOnTop;
  final bool? minimizeToTrayOnClose;
  final String? lyricsDisplayModeName;

  Map<String, dynamic> toJson() {
    return {
      'themeMode': themeModeName,
      'glassMode': glassModeName,
      'colorStyle': colorStyleName,
      'sidebarTranslucent': sidebarTranslucent,
      'sidebarExpanded': sidebarExpanded,
      'alwaysOnTop': alwaysOnTop,
      'minimizeToTrayOnClose': minimizeToTrayOnClose,
      'lyricsDisplayMode': lyricsDisplayModeName,
    };
  }

  factory PersistedUiSettings.fromJson(Map<String, dynamic> json) {
    return PersistedUiSettings(
      themeModeName: json['themeMode'] as String?,
      glassModeName: json['glassMode'] as String?,
      colorStyleName: json['colorStyle'] as String?,
      sidebarTranslucent: json['sidebarTranslucent'] as bool?,
      sidebarExpanded: json['sidebarExpanded'] as bool?,
      alwaysOnTop: json['alwaysOnTop'] as bool?,
      minimizeToTrayOnClose: json['minimizeToTrayOnClose'] as bool?,
      lyricsDisplayModeName: json['lyricsDisplayMode'] as String?,
    );
  }
}

/// Atomic file store persisting [PersistedUiSettings] to
/// `liquid_ui_settings.json`.
class UiSettingsStore {
  UiSettingsStore({String? storageDirPath, this.enabled = true})
    : _storageDirPath = storageDirPath;

  final String? _storageDirPath;
  final bool enabled;
  Future<void> _writeChain = Future<void>.value();
  int _writeEpoch = 0;

  File? _resolveFile() {
    if (!enabled) return null;
    final dirPath =
        _storageDirPath ?? LibraryDatabase.resolveDefaultStorageDir();
    if (dirPath == null || dirPath.trim().isEmpty) {
      return null;
    }
    return File(p.join(dirPath.trim(), 'liquid_ui_settings.json'));
  }

  PersistedUiSettings? loadSync() {
    final file = _resolveFile();
    if (file == null || !file.existsSync()) {
      return null;
    }
    try {
      final raw = file.readAsStringSync();
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      return PersistedUiSettings.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  Future<PersistedUiSettings?> load() async {
    await _writeChain;
    final file = _resolveFile();
    if (file == null || !file.existsSync()) {
      return null;
    }
    try {
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      return PersistedUiSettings.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  Future<void> save(PersistedUiSettings settings) {
    final file = _resolveFile();
    if (file == null) return Future<void>.value();
    final epoch = ++_writeEpoch;
    _writeChain = _writeChain.catchError((_) {}).then((_) async {
      if (epoch != _writeEpoch) return;
      try {
        await file.parent.create(recursive: true);
        final tmpFile = File('${file.path}.tmp');
        await tmpFile.writeAsString(jsonEncode(settings.toJson()), flush: true);
        if (epoch != _writeEpoch) {
          if (tmpFile.existsSync()) {
            await tmpFile.delete();
          }
          return;
        }
        await tmpFile.rename(file.path);
      } catch (_) {
        // Ignore write errors in restricted sandboxes.
      }
    });
    return _writeChain;
  }

  void saveSync(PersistedUiSettings settings) {
    final file = _resolveFile();
    if (file == null) return;
    _writeEpoch++;
    try {
      file.parent.createSync(recursive: true);
      final tmpFile = File('${file.path}.sync.tmp');
      tmpFile.writeAsStringSync(jsonEncode(settings.toJson()), flush: true);
      tmpFile.renameSync(file.path);
    } catch (_) {
      // Ignore write errors in restricted sandboxes.
    }
  }
}
