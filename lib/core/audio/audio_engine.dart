import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:rust_core/rust_core.dart';

import '../../models/track.dart';

@immutable
class PlaybackEngineSnapshot {
  const PlaybackEngineSnapshot({
    this.currentPath,
    this.isPlaying = false,
    this.isCompleted = false,
    this.isPrepared = true,
    this.positionMs = 0,
    this.durationMs = 0,
    this.volume = 1.0,
    this.speed = 1.0,
    this.backendName = 'Idle',
    this.lastError,
  });

  final String? currentPath;
  final bool isPlaying;
  final bool isCompleted;
  final bool isPrepared;
  final int positionMs;
  final int durationMs;
  final double volume;
  final double speed;
  final String backendName;
  final String? lastError;

  double get progress {
    if (durationMs <= 0) return 0.0;
    return (positionMs / durationMs).clamp(0.0, 1.0);
  }
}

/// Abstract audio playback engine (`docs/ARCHITECTURE.md`):
/// - Android: [AndroidMedia3AudioEngine] (Kotlin + AndroidX Media3 ExoPlayer + MediaSession)
/// - Desktop: [RustSymphoniaAudioEngine] (Rust rodio + symphonia FLAC/MP3/WAV/OGG/AAC WASAPI)
/// - Test / Fallback: [SimulatedAudioEngine]
abstract class AudioPlaybackEngine {
  String get backendName;

  Future<PlaybackEngineSnapshot> loadAndPlay(
    TrackModel track, {
    int initialPositionMs = 0,
  });

  Future<PlaybackEngineSnapshot> play();

  Future<PlaybackEngineSnapshot> pause();

  Future<PlaybackEngineSnapshot> stop();

  Future<PlaybackEngineSnapshot> seek(int positionMs);

  Future<PlaybackEngineSnapshot> setVolume(double volume);

  Future<PlaybackEngineSnapshot> setSpeed(double speed);

  Future<PlaybackEngineSnapshot> getSnapshot();

  void setRemoteControlHandlers({
    VoidCallback? onNext,
    VoidCallback? onPrevious,
    ValueChanged<PlaybackEngineSnapshot>? onExternalSnapshot,
  }) {}

  Future<void> dispose();
}

/// Desktop / Cross-platform lossless audio engine backed by Rust `rodio` + `symphonia`.
class RustSymphoniaAudioEngine implements AudioPlaybackEngine {
  @override
  String get backendName => 'Rust Symphonia / WASAPI';

  PlaybackEngineSnapshot _fromNative(NativePlaybackSnapshot snap) {
    return PlaybackEngineSnapshot(
      currentPath: snap.currentPath,
      isPlaying: snap.isPlaying,
      isCompleted: snap.isCompleted,
      positionMs: snap.positionMs.toInt(),
      durationMs: snap.durationMs.toInt(),
      volume: snap.volume,
      speed: snap.speed,
      backendName: snap.backendName,
      lastError: snap.lastError,
    );
  }

  @override
  Future<PlaybackEngineSnapshot> loadAndPlay(
    TrackModel track, {
    int initialPositionMs = 0,
  }) async {
    final snap = nativePlayerLoadAndPlay(
      filePath: track.filePath,
      durationMsHint: BigInt.from(track.durationMs),
    );
    if (initialPositionMs > 0) {
      return seek(initialPositionMs);
    }
    return _fromNative(snap);
  }

  @override
  Future<PlaybackEngineSnapshot> play() async =>
      _fromNative(nativePlayerPlay());

  @override
  Future<PlaybackEngineSnapshot> pause() async =>
      _fromNative(nativePlayerPause());

  @override
  Future<PlaybackEngineSnapshot> stop() async =>
      _fromNative(nativePlayerStop());

  @override
  Future<PlaybackEngineSnapshot> seek(int positionMs) async =>
      _fromNative(nativePlayerSeek(positionMs: BigInt.from(positionMs)));

  @override
  Future<PlaybackEngineSnapshot> setVolume(double volume) async =>
      _fromNative(nativePlayerSetVolume(volume: volume));

  @override
  Future<PlaybackEngineSnapshot> setSpeed(double speed) async =>
      _fromNative(nativePlayerSetSpeed(speed: speed));

  @override
  Future<PlaybackEngineSnapshot> getSnapshot() async =>
      _fromNative(nativePlayerGetSnapshot());

  @override
  void setRemoteControlHandlers({
    VoidCallback? onNext,
    VoidCallback? onPrevious,
    ValueChanged<PlaybackEngineSnapshot>? onExternalSnapshot,
  }) {}

  @override
  Future<void> dispose() async {
    if (isRustCoreInitialized) {
      nativePlayerStop();
    }
  }
}

/// Android native Media3 ExoPlayer + MediaSession engine.
class AndroidMedia3AudioEngine implements AudioPlaybackEngine {
  AndroidMedia3AudioEngine() {
    _channel.setMethodCallHandler(_handleNativeCallback);
  }

  static const MethodChannel _channel = MethodChannel(
    'com.liquidplayer.liquid_player/audio_engine',
  );

  VoidCallback? _onNext;
  VoidCallback? _onPrevious;
  ValueChanged<PlaybackEngineSnapshot>? _onExternalSnapshot;

  @override
  String get backendName => 'AndroidX Media3 ExoPlayer';

  Future<dynamic> _handleNativeCallback(MethodCall call) async {
    switch (call.method) {
      case 'onRemoteAction':
        final args = call.arguments as Map<Object?, Object?>?;
        final action = args?['action'] as String?;
        if (action == 'next') {
          _onNext?.call();
        } else if (action == 'previous') {
          _onPrevious?.call();
        }
      case 'onPlaybackStateChanged':
        final args = call.arguments as Map<Object?, Object?>?;
        _onExternalSnapshot?.call(_fromMap(args));
    }
    return null;
  }

  @override
  void setRemoteControlHandlers({
    VoidCallback? onNext,
    VoidCallback? onPrevious,
    ValueChanged<PlaybackEngineSnapshot>? onExternalSnapshot,
  }) {
    _onNext = onNext;
    _onPrevious = onPrevious;
    _onExternalSnapshot = onExternalSnapshot;
  }

  PlaybackEngineSnapshot _fromMap(Map<Object?, Object?>? map) {
    if (map == null) {
      return const PlaybackEngineSnapshot(
        isPrepared: false,
        backendName: 'AndroidX Media3 ExoPlayer',
      );
    }
    return PlaybackEngineSnapshot(
      currentPath: map['currentPath'] as String?,
      isPlaying: map['isPlaying'] as bool? ?? false,
      isCompleted: map['isCompleted'] as bool? ?? false,
      isPrepared: map['isPrepared'] as bool? ?? true,
      positionMs: (map['positionMs'] as num?)?.toInt() ?? 0,
      durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
      volume: (map['volume'] as num?)?.toDouble() ?? 1.0,
      speed: (map['speed'] as num?)?.toDouble() ?? 1.0,
      backendName:
          map['backendName'] as String? ?? 'AndroidX Media3 ExoPlayer',
      lastError: map['lastError'] as String?,
    );
  }

  @override
  Future<PlaybackEngineSnapshot> loadAndPlay(
    TrackModel track, {
    int initialPositionMs = 0,
  }) async {
    final res = await _channel.invokeMapMethod<Object?, Object?>(
      'loadAndPlay',
      {
        'filePath': track.filePath,
        'title': track.title,
        'artist': track.artist,
        'album': track.album,
        'initialPositionMs': initialPositionMs < 0 ? 0 : initialPositionMs,
        if (track.artworkCachePath != null)
          'artworkPath': track.artworkCachePath,
      },
    );
    return _fromMap(res);
  }

  @override
  Future<PlaybackEngineSnapshot> play() async {
    final res = await _channel.invokeMapMethod<Object?, Object?>('play');
    return _fromMap(res);
  }

  @override
  Future<PlaybackEngineSnapshot> pause() async {
    final res = await _channel.invokeMapMethod<Object?, Object?>('pause');
    return _fromMap(res);
  }

  @override
  Future<PlaybackEngineSnapshot> stop() async {
    final res = await _channel.invokeMapMethod<Object?, Object?>('stop');
    return _fromMap(res);
  }

  @override
  Future<PlaybackEngineSnapshot> seek(int positionMs) async {
    final res = await _channel.invokeMapMethod<Object?, Object?>(
      'seek',
      {'positionMs': positionMs},
    );
    return _fromMap(res);
  }

  @override
  Future<PlaybackEngineSnapshot> setVolume(double volume) async {
    final res = await _channel.invokeMapMethod<Object?, Object?>(
      'setVolume',
      {'volume': volume},
    );
    return _fromMap(res);
  }

  @override
  Future<PlaybackEngineSnapshot> setSpeed(double speed) async {
    final res = await _channel.invokeMapMethod<Object?, Object?>(
      'setSpeed',
      {'speed': speed},
    );
    return _fromMap(res);
  }

  @override
  Future<PlaybackEngineSnapshot> getSnapshot() async {
    final res = await _channel.invokeMapMethod<Object?, Object?>('getSnapshot');
    return _fromMap(res);
  }

  @override
  Future<void> dispose() async {
    _channel.setMethodCallHandler(null);
  }
}

/// Deterministic in-memory audio engine for unit/widget tests or when
/// previewing virtual demo tracks that have no physical file on disk.
class SimulatedAudioEngine implements AudioPlaybackEngine {
  SimulatedAudioEngine();

  String? _currentPath;
  bool _isPlaying = false;
  bool _isCompleted = false;
  int _anchorPositionMs = 0;
  DateTime? _anchorTime;
  int _durationMs = 240000;
  double _volume = 1.0;
  double _speed = 1.0;

  @override
  String get backendName => 'Simulated Virtual Clock';

  int _computePositionMs() {
    if (!_isPlaying || _anchorTime == null) {
      return _anchorPositionMs;
    }
    final elapsed =
        DateTime.now().difference(_anchorTime!).inMilliseconds * _speed;
    final pos = _anchorPositionMs + elapsed.round();
    if (_durationMs > 0 && pos >= _durationMs) {
      return _durationMs;
    }
    return pos;
  }

  PlaybackEngineSnapshot _snapshot() {
    final pos = _computePositionMs();
    if (_isPlaying && _durationMs > 0 && pos >= _durationMs) {
      _isPlaying = false;
      _isCompleted = true;
      _anchorPositionMs = _durationMs;
      _anchorTime = null;
    }
    return PlaybackEngineSnapshot(
      currentPath: _currentPath,
      isPlaying: _isPlaying,
      isCompleted: _isCompleted,
      positionMs: pos,
      durationMs: _durationMs,
      volume: _volume,
      speed: _speed,
      backendName: backendName,
    );
  }

  @override
  Future<PlaybackEngineSnapshot> loadAndPlay(
    TrackModel track, {
    int initialPositionMs = 0,
  }) async {
    _currentPath = track.filePath;
    _durationMs = track.durationMs > 0 ? track.durationMs : 240000;
    _anchorPositionMs =
        _durationMs > 0 ? initialPositionMs.clamp(0, _durationMs) : 0;
    _anchorTime = DateTime.now();
    _isPlaying = true;
    _isCompleted = false;
    return _snapshot();
  }

  @override
  Future<PlaybackEngineSnapshot> play() async {
    if (_currentPath != null && !_isPlaying) {
      if (_isCompleted) {
        _anchorPositionMs = 0;
        _isCompleted = false;
      }
      _isPlaying = true;
      _anchorTime = DateTime.now();
    }
    return _snapshot();
  }

  @override
  Future<PlaybackEngineSnapshot> pause() async {
    if (_isPlaying) {
      _anchorPositionMs = _computePositionMs();
      _isPlaying = false;
      _anchorTime = null;
    }
    return _snapshot();
  }

  @override
  Future<PlaybackEngineSnapshot> stop() async {
    _isPlaying = false;
    _isCompleted = false;
    _anchorPositionMs = 0;
    _anchorTime = null;
    return _snapshot();
  }

  @override
  Future<PlaybackEngineSnapshot> seek(int positionMs) async {
    _anchorPositionMs =
        _durationMs > 0 ? positionMs.clamp(0, _durationMs) : positionMs;
    _isCompleted = false;
    if (_isPlaying) {
      _anchorTime = DateTime.now();
    }
    return _snapshot();
  }

  @override
  Future<PlaybackEngineSnapshot> setVolume(double volume) async {
    _volume = volume.clamp(0.0, 1.5);
    return _snapshot();
  }

  @override
  Future<PlaybackEngineSnapshot> setSpeed(double speed) async {
    _anchorPositionMs = _computePositionMs();
    if (_isPlaying) {
      _anchorTime = DateTime.now();
    }
    _speed = speed.clamp(0.25, 3.0);
    return _snapshot();
  }

  @override
  Future<PlaybackEngineSnapshot> getSnapshot() async => _snapshot();

  @override
  void setRemoteControlHandlers({
    VoidCallback? onNext,
    VoidCallback? onPrevious,
    ValueChanged<PlaybackEngineSnapshot>? onExternalSnapshot,
  }) {}

  @override
  Future<void> dispose() async {
    await stop();
  }
}

/// Composite engine that routes physical files on disk to the native platform
/// audio engine ([AndroidMedia3AudioEngine] or [RustSymphoniaAudioEngine]) and
/// virtual demo tracks to [SimulatedAudioEngine].
class HybridAudioPlaybackEngine implements AudioPlaybackEngine {
  HybridAudioPlaybackEngine({
    AudioPlaybackEngine? primaryEngine,
    SimulatedAudioEngine? fallbackEngine,
  }) : _primary = primaryEngine ?? _createDefaultPrimary(),
       _fallback = fallbackEngine ?? SimulatedAudioEngine();

  final AudioPlaybackEngine _primary;
  final SimulatedAudioEngine _fallback;
  bool _usingFallback = false;

  static AudioPlaybackEngine _createDefaultPrimary() {
    if (!kIsWeb && Platform.isAndroid) {
      return AndroidMedia3AudioEngine();
    }
    if (isRustCoreInitialized) {
      return RustSymphoniaAudioEngine();
    }
    return SimulatedAudioEngine();
  }

  AudioPlaybackEngine get _active => _usingFallback ? _fallback : _primary;

  @override
  String get backendName => _active.backendName;

  @override
  void setRemoteControlHandlers({
    VoidCallback? onNext,
    VoidCallback? onPrevious,
    ValueChanged<PlaybackEngineSnapshot>? onExternalSnapshot,
  }) {
    _primary.setRemoteControlHandlers(
      onNext: onNext,
      onPrevious: onPrevious,
      onExternalSnapshot: onExternalSnapshot,
    );
  }

  @override
  Future<PlaybackEngineSnapshot> loadAndPlay(
    TrackModel track, {
    int initialPositionMs = 0,
  }) async {
    final existsOnDisk =
        track.filePath.isNotEmpty &&
        !track.filePath.startsWith('demo://') &&
        File(track.filePath).existsSync();
    if (existsOnDisk &&
        ((!kIsWeb && Platform.isAndroid) || isRustCoreInitialized)) {
      _usingFallback = false;
      await _fallback.stop();
      return _primary.loadAndPlay(
        track,
        initialPositionMs: initialPositionMs,
      );
    }
    _usingFallback = true;
    return _fallback.loadAndPlay(
      track,
      initialPositionMs: initialPositionMs,
    );
  }

  @override
  Future<PlaybackEngineSnapshot> play() => _active.play();

  @override
  Future<PlaybackEngineSnapshot> pause() => _active.pause();

  @override
  Future<PlaybackEngineSnapshot> stop() => _active.stop();

  @override
  Future<PlaybackEngineSnapshot> seek(int positionMs) =>
      _active.seek(positionMs);

  @override
  Future<PlaybackEngineSnapshot> setVolume(double volume) =>
      _active.setVolume(volume);

  @override
  Future<PlaybackEngineSnapshot> setSpeed(double speed) =>
      _active.setSpeed(speed);

  @override
  Future<PlaybackEngineSnapshot> getSnapshot() => _active.getSnapshot();

  @override
  Future<void> dispose() async {
    await _primary.dispose();
    await _fallback.dispose();
  }
}
