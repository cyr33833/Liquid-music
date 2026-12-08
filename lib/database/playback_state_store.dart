import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'library_database.dart';

/// Persisted snapshot of the last active track, playback position, and
/// transport modes so relaunching the app resumes right where the user left off.
@immutable
class PlaybackResumeState {
  const PlaybackResumeState({
    this.trackId,
    this.filePath,
    this.positionMs = 0,
    this.repeatModeName,
    this.isShuffle = false,
    this.speed = 1.0,
    this.volume = 1.0,
    this.gaplessEnabled = true,
    this.crossfadeSeconds = 0,
  });

  final String? trackId;
  final String? filePath;
  final int positionMs;
  final String? repeatModeName;
  final bool isShuffle;
  final double speed;
  final double volume;
  final bool gaplessEnabled;
  final int crossfadeSeconds;

  Map<String, dynamic> toJson() {
    return {
      'trackId': trackId,
      'filePath': filePath,
      'positionMs': positionMs < 0 ? 0 : positionMs,
      'repeatMode': repeatModeName,
      'isShuffle': isShuffle,
      'speed': speed.clamp(0.25, 3.0),
      'volume': volume.clamp(0.0, 1.0),
      'gaplessEnabled': gaplessEnabled,
      'crossfadeSeconds': crossfadeSeconds.clamp(0, 12),
    };
  }

  factory PlaybackResumeState.fromJson(Map<String, dynamic> json) {
    final rawPos = (json['positionMs'] as num?)?.toInt() ?? 0;
    final rawSpeed = (json['speed'] as num?)?.toDouble() ?? 1.0;
    final rawVolume = (json['volume'] as num?)?.toDouble() ?? 1.0;
    final rawCrossfade = (json['crossfadeSeconds'] as num?)?.toInt() ?? 0;
    return PlaybackResumeState(
      trackId: json['trackId'] as String?,
      filePath: json['filePath'] as String?,
      positionMs: rawPos < 0 ? 0 : rawPos,
      repeatModeName: json['repeatMode'] as String?,
      isShuffle: json['isShuffle'] as bool? ?? false,
      speed: rawSpeed.clamp(0.25, 3.0).toDouble(),
      volume: rawVolume.clamp(0.0, 1.0).toDouble(),
      gaplessEnabled: json['gaplessEnabled'] as bool? ?? true,
      crossfadeSeconds: rawCrossfade.clamp(0, 12),
    );
  }
}

/// Atomic file store persisting [PlaybackResumeState] to
/// `liquid_playback_state.json`.
class PlaybackStateStore {
  PlaybackStateStore({String? storageDirPath})
    : _storageDirPath = storageDirPath;

  final String? _storageDirPath;
  Future<void> _writeChain = Future<void>.value();
  int _writeEpoch = 0;

  File? _resolveFile() {
    final dirPath =
        _storageDirPath ?? LibraryDatabase.resolveDefaultStorageDir();
    if (dirPath == null || dirPath.trim().isEmpty) {
      return null;
    }
    return File(p.join(dirPath.trim(), 'liquid_playback_state.json'));
  }

  Future<PlaybackResumeState?> load() async {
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
      return PlaybackResumeState.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  Future<void> save(PlaybackResumeState state) {
    final file = _resolveFile();
    if (file == null) return Future<void>.value();
    final epoch = ++_writeEpoch;
    _writeChain = _writeChain.catchError((_) {}).then((_) async {
      if (epoch != _writeEpoch) return;
      try {
        await file.parent.create(recursive: true);
        final tmpFile = File('${file.path}.tmp');
        await tmpFile.writeAsString(jsonEncode(state.toJson()), flush: true);
        if (epoch != _writeEpoch) {
          if (tmpFile.existsSync()) {
            await tmpFile.delete();
          }
          return;
        }
        await tmpFile.rename(file.path);
      } catch (_) {
        // Ignore write errors in read-only test sandboxes.
      }
    });
    return _writeChain;
  }

  void saveSync(PlaybackResumeState state) {
    final file = _resolveFile();
    if (file == null) return;
    _writeEpoch++;
    try {
      file.parent.createSync(recursive: true);
      final tmpFile = File('${file.path}.sync.tmp');
      tmpFile.writeAsStringSync(jsonEncode(state.toJson()), flush: true);
      tmpFile.renameSync(file.path);
    } catch (_) {
      // Ignore write errors in read-only test sandboxes.
    }
  }
}
