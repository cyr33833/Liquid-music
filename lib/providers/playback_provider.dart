import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/audio/audio_engine.dart';
import '../models/track.dart';
import 'library_provider.dart';
import 'theme_provider.dart';

enum RepeatMode {
  off,
  all,
  one;

  String get label => switch (this) {
    off => '顺序播放',
    all => '列表循环',
    one => '单曲循环',
  };
}

@immutable
class PlaybackState {
  const PlaybackState({
    this.queue = const [],
    this.currentIndex = 0,
    this.isPlaying = false,
    this.positionMs = 0,
    this.durationMs = 0,
    this.volume = 1.0,
    this.speed = 1.0,
    this.repeatMode = RepeatMode.all,
    this.isShuffle = false,
    this.backendName = 'Rust Symphonia / WASAPI',
    this.lastError,
  });

  final List<TrackModel> queue;
  final int currentIndex;
  final bool isPlaying;
  final int positionMs;
  final int durationMs;
  final double volume;
  final double speed;
  final RepeatMode repeatMode;
  final bool isShuffle;
  final String backendName;
  final String? lastError;

  TrackModel? get currentTrack {
    if (queue.isEmpty) return null;
    final idx = currentIndex.clamp(0, queue.length - 1);
    return queue[idx];
  }

  double get progress {
    final total = durationMs > 0
        ? durationMs
        : (currentTrack?.durationMs ?? 0);
    if (total <= 0) return 0.0;
    return (positionMs / total).clamp(0.0, 1.0);
  }

  String get positionLabel => TrackModel.formatMilliseconds(positionMs);

  String get durationLabel {
    final total = durationMs > 0
        ? durationMs
        : (currentTrack?.durationMs ?? 0);
    return TrackModel.formatMilliseconds(total);
  }

  /// Parses the current active bilingual lyric pair `(original, translation)`
  /// for the current playback position `[positionMs]`.
  ({String original, String translation}) get currentLyricPair {
    final track = currentTrack;
    if (track == null) {
      return (
        original: '选择或扫描本地无损曲目开始播放',
        translation: 'Liquid Glass Audio Engine Ready',
      );
    }
    final raw = track.embeddedLyrics;
    if (raw == null || raw.trim().isEmpty) {
      return (
        original: '${track.title} — ${track.artist}',
        translation: '${track.album} · ${track.formatBadge}',
      );
    }
    final lines = raw
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) {
      return (
        original: track.title,
        translation: track.artist,
      );
    }
    if (lines.length == 1) {
      return (original: lines.first, translation: track.album);
    }
    return (original: lines[0], translation: lines[1]);
  }

  PlaybackState copyWith({
    List<TrackModel>? queue,
    int? currentIndex,
    bool? isPlaying,
    int? positionMs,
    int? durationMs,
    double? volume,
    double? speed,
    RepeatMode? repeatMode,
    bool? isShuffle,
    String? backendName,
    String? lastError,
    bool clearError = false,
  }) {
    return PlaybackState(
      queue: queue ?? this.queue,
      currentIndex: currentIndex ?? this.currentIndex,
      isPlaying: isPlaying ?? this.isPlaying,
      positionMs: positionMs ?? this.positionMs,
      durationMs: durationMs ?? this.durationMs,
      volume: volume ?? this.volume,
      speed: speed ?? this.speed,
      repeatMode: repeatMode ?? this.repeatMode,
      isShuffle: isShuffle ?? this.isShuffle,
      backendName: backendName ?? this.backendName,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}

final audioPlaybackEngineProvider = Provider<AudioPlaybackEngine>((ref) {
  final engine = HybridAudioPlaybackEngine();
  ref.onDispose(engine.dispose);
  return engine;
});

class PlaybackNotifier extends Notifier<PlaybackState> {
  Timer? _pollTimer;

  AudioPlaybackEngine get _engine => ref.read(audioPlaybackEngineProvider);

  @override
  PlaybackState build() {
    ref.onDispose(_stopPollTimer);
    final initialTracks = ref.read(libraryProvider).tracks;
    final firstTrack = initialTracks.firstOrNull;
    return PlaybackState(
      queue: initialTracks,
      currentIndex: 0,
      isPlaying: false,
      positionMs: 0,
      durationMs: firstTrack?.durationMs ?? 0,
      backendName: _engine.backendName,
    );
  }

  void _startPollTimer() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => unawaited(refreshSnapshot()),
    );
  }

  void _stopPollTimer() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void syncQueueFromLibrary(List<TrackModel> tracks) {
    if (tracks.isEmpty) return;
    final currentId = state.currentTrack?.id;
    final matchIndex = currentId == null
        ? 0
        : tracks.indexWhere((t) => t.id == currentId);
    final nextIndex = matchIndex >= 0 ? matchIndex : 0;
    final nextTrack = tracks[nextIndex];

    state = state.copyWith(
      queue: tracks,
      currentIndex: nextIndex,
      durationMs: nextTrack.durationMs,
    );
    ref.read(appUiProvider.notifier).setCustomSeedColor(nextTrack.seedColor);
  }

  Future<void> playTrack(
    TrackModel track, {
    List<TrackModel>? newQueue,
    bool enablePolling = true,
  }) async {
    final queue = newQueue ?? state.queue;
    var index = queue.indexWhere((t) => t.id == track.id);
    final effectiveQueue = index >= 0 ? queue : <TrackModel>[track, ...queue];
    if (index < 0) index = 0;

    // Dynamically update global theme seed color from the track's album cover seed!
    ref.read(appUiProvider.notifier).setCustomSeedColor(track.seedColor);
    ref.read(libraryDatabaseProvider).recordPlayback(track.id);

    try {
      final snap = await _engine.loadAndPlay(track);
      state = state.copyWith(
        queue: effectiveQueue,
        currentIndex: index,
        isPlaying: snap.isPlaying,
        positionMs: snap.positionMs,
        durationMs: snap.durationMs > 0 ? snap.durationMs : track.durationMs,
        backendName: snap.backendName,
        clearError: true,
      );
      if (snap.isPlaying && enablePolling) {
        _startPollTimer();
      }
    } catch (e) {
      state = state.copyWith(
        queue: effectiveQueue,
        currentIndex: index,
        isPlaying: false,
        lastError: '播放失败: $e',
      );
    }
  }

  Future<void> togglePlayPause({bool enablePolling = true}) async {
    if (state.isPlaying) {
      _stopPollTimer();
      final snap = await _engine.pause();
      state = state.copyWith(
        isPlaying: snap.isPlaying,
        positionMs: snap.positionMs,
        backendName: snap.backendName,
      );
    } else {
      final track = state.currentTrack;
      if (track == null) return;
      final snap = await _engine.getSnapshot();
      if (snap.currentPath == null || snap.currentPath != track.filePath) {
        await playTrack(track, enablePolling: enablePolling);
        return;
      }
      final playSnap = await _engine.play();
      state = state.copyWith(
        isPlaying: playSnap.isPlaying,
        positionMs: playSnap.positionMs,
        backendName: playSnap.backendName,
      );
      if (playSnap.isPlaying && enablePolling) {
        _startPollTimer();
      }
    }
  }

  Future<void> playNext({bool enablePolling = true}) async {
    if (state.queue.isEmpty) return;
    final nextIndex = (state.currentIndex + 1) % state.queue.length;
    await playTrack(
      state.queue[nextIndex],
      enablePolling: enablePolling,
    );
  }

  Future<void> playPrevious({bool enablePolling = true}) async {
    if (state.queue.isEmpty) return;
    if (state.positionMs > 3000) {
      await seekTo(0);
      return;
    }
    final prevIndex =
        (state.currentIndex - 1 + state.queue.length) % state.queue.length;
    await playTrack(
      state.queue[prevIndex],
      enablePolling: enablePolling,
    );
  }

  Future<void> seekTo(int positionMs) async {
    final snap = await _engine.seek(positionMs);
    state = state.copyWith(
      positionMs: snap.positionMs,
      backendName: snap.backendName,
    );
  }

  Future<void> setVolume(double volume) async {
    final snap = await _engine.setVolume(volume);
    state = state.copyWith(volume: snap.volume);
  }

  Future<void> setSpeed(double speed) async {
    final snap = await _engine.setSpeed(speed);
    state = state.copyWith(speed: snap.speed);
  }

  void cycleRepeatMode() {
    final next =
        RepeatMode.values[(state.repeatMode.index + 1) %
            RepeatMode.values.length];
    state = state.copyWith(repeatMode: next);
  }

  void toggleShuffle() {
    state = state.copyWith(isShuffle: !state.isShuffle);
  }

  Future<void> refreshSnapshot() async {
    final snap = await _engine.getSnapshot();
    if (snap.isCompleted) {
      if (state.repeatMode == RepeatMode.one && state.currentTrack != null) {
        await playTrack(state.currentTrack!);
        return;
      }
      if (state.repeatMode == RepeatMode.all ||
          state.currentIndex + 1 < state.queue.length) {
        await playNext();
        return;
      }
      _stopPollTimer();
    }
    state = state.copyWith(
      isPlaying: snap.isPlaying,
      positionMs: snap.positionMs,
      durationMs: snap.durationMs > 0 ? snap.durationMs : state.durationMs,
      backendName: snap.backendName,
    );
  }
}

final playbackProvider = NotifierProvider<PlaybackNotifier, PlaybackState>(
  PlaybackNotifier.new,
);
