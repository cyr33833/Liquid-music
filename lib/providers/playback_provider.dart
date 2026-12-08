import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rust_core/rust_core.dart';

import '../core/audio/audio_engine.dart';
import '../database/playback_state_store.dart';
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

String? _cachedRawLrcInput;
ParsedLyricsDocument? _cachedParsedLyricsDoc;

/// Memoized LRC parser that delegates to Rust `parseLrcDocument` whenever `RustLib`
/// is initialized and caches the parsed document across 200 ms playback ticks
/// to keep frame work well within the 120 Hz (8 ms) budget.
ParsedLyricsDocument parseLyricsSafe(String? rawLrc) {
  final content = rawLrc?.trim() ?? '';
  if (content.isEmpty) {
    return const ParsedLyricsDocument(
      isSynced: false,
      isBilingual: false,
      offsetMs: 0,
      headers: [],
      lines: [],
    );
  }
  if (content == _cachedRawLrcInput && _cachedParsedLyricsDoc != null) {
    return _cachedParsedLyricsDoc!;
  }
  if (isRustCoreInitialized) {
    final doc = parseLrcDocument(rawLrc: content);
    _cachedRawLrcInput = content;
    _cachedParsedLyricsDoc = doc;
    return doc;
  }

  final lineRegex = RegExp(r'^\[(\d{2}):(\d{2})[.:](\d{2,3})\](.*)$');
  final rawEntries = <({int ts, String tag, String text})>[];
  for (final rawLine in content.split('\n')) {
    final trimmed = rawLine.trim();
    final match = lineRegex.firstMatch(trimmed);
    if (match != null) {
      final min = int.tryParse(match.group(1)!) ?? 0;
      final sec = int.tryParse(match.group(2)!) ?? 0;
      final fracStr = match.group(3)!;
      final frac = int.tryParse(fracStr) ?? 0;
      final ms = fracStr.length == 2 ? frac * 10 : frac;
      final ts = min * 60000 + sec * 1000 + ms;
      rawEntries.add((
        ts: ts,
        tag: '[${match.group(1)}:${match.group(2)}.${match.group(3)}]',
        text: match.group(4)!.trim(),
      ));
    }
  }

  if (rawEntries.isEmpty) {
    final plain = content
        .split('\n')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    return ParsedLyricsDocument(
      isSynced: false,
      isBilingual: false,
      offsetMs: 0,
      headers: const [],
      lines: [
        for (var i = 0; i < plain.length; i++)
          ParsedLyricLine(
            timestampMs: BigInt.from(i * 3000),
            rawTimestampTag: '',
            originalText: plain[i],
          ),
      ],
    );
  }

  final merged = <ParsedLyricLine>[];
  var isBilingual = false;
  for (final entry in rawEntries) {
    if (merged.isNotEmpty &&
        merged.last.timestampMs.toInt() == entry.ts &&
        merged.last.translatedText == null &&
        entry.text.isNotEmpty &&
        merged.last.originalText != entry.text) {
      final prev = merged.removeLast();
      merged.add(
        ParsedLyricLine(
          timestampMs: prev.timestampMs,
          rawTimestampTag: prev.rawTimestampTag,
          originalText: prev.originalText,
          translatedText: entry.text,
        ),
      );
      isBilingual = true;
    } else {
      merged.add(
        ParsedLyricLine(
          timestampMs: BigInt.from(entry.ts),
          rawTimestampTag: entry.tag,
          originalText: entry.text,
        ),
      );
    }
  }

  return ParsedLyricsDocument(
    isSynced: true,
    isBilingual: isBilingual,
    offsetMs: 0,
    headers: const [],
    lines: merged,
  );
}

/// O(log N) binary search over already-parsed [ParsedLyricsDocument.lines]
/// avoiding per-tick FFI string vector re-serialization.
int findActiveLyricIndexSafe(
  ParsedLyricsDocument doc,
  int positionMs,
) {
  final lines = doc.lines;
  if (lines.isEmpty) return -1;
  final adjusted = (positionMs + doc.offsetMs).clamp(0, 1 << 30);
  var low = 0;
  var high = lines.length - 1;
  var active = -1;
  while (low <= high) {
    final mid = (low + high) >> 1;
    if (lines[mid].timestampMs.toInt() <= adjusted) {
      active = mid;
      low = mid + 1;
    } else {
      high = mid - 1;
    }
  }
  return active;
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
    this.gaplessEnabled = true,
    this.crossfadeSeconds = 0,
    this.sleepTimerRemainingSeconds,
    this.sleepStopAfterCurrentTrack = false,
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
  final bool gaplessEnabled;
  final int crossfadeSeconds;
  final int? sleepTimerRemainingSeconds;
  final bool sleepStopAfterCurrentTrack;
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

  ParsedLyricsDocument get parsedLyrics =>
      parseLyricsSafe(currentTrack?.embeddedLyrics);

  int get activeLyricIndex =>
      findActiveLyricIndexSafe(parsedLyrics, positionMs);

  ({String original, String translation}) get currentLyricPair {
    final track = currentTrack;
    if (track == null) {
      return (
        original: '选择或扫描本地无损曲目开始播放',
        translation: 'Liquid Glass Audio Engine Ready',
      );
    }
    final doc = parsedLyrics;
    if (doc.lines.isEmpty) {
      return (
        original: '${track.title} — ${track.artist}',
        translation: '${track.album} · ${track.formatBadge}',
      );
    }
    final activeIdx = activeLyricIndex.clamp(0, doc.lines.length - 1);
    final activeLine = doc.lines[activeIdx];
    return (
      original: activeLine.originalText,
      translation: activeLine.translatedText ?? track.album,
    );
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
    bool? gaplessEnabled,
    int? crossfadeSeconds,
    int? sleepTimerRemainingSeconds,
    bool clearSleepTimer = false,
    bool? sleepStopAfterCurrentTrack,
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
      gaplessEnabled: gaplessEnabled ?? this.gaplessEnabled,
      crossfadeSeconds: crossfadeSeconds ?? this.crossfadeSeconds,
      sleepTimerRemainingSeconds: clearSleepTimer
          ? null
          : (sleepTimerRemainingSeconds ?? this.sleepTimerRemainingSeconds),
      sleepStopAfterCurrentTrack:
          sleepStopAfterCurrentTrack ?? this.sleepStopAfterCurrentTrack,
      backendName: backendName ?? this.backendName,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}

final playbackStateStoreProvider = Provider<PlaybackStateStore>((ref) {
  return PlaybackStateStore();
});

final audioPlaybackEngineProvider = Provider<AudioPlaybackEngine>((ref) {
  final engine = HybridAudioPlaybackEngine();
  ref.onDispose(engine.dispose);
  return engine;
});

class PlaybackNotifier extends Notifier<PlaybackState> {
  Timer? _pollTimer;
  Timer? _sleepTimer;
  final List<int> _playHistory = <int>[];
  final math.Random _random = math.Random();
  bool _crossfadeAttenuated = false;
  bool _isHandlingCompletion = false;
  int _playbackGeneration = 0;
  DateTime? _lastPersistedAt;
  late PlaybackStateStore _cachedStore;
  PlaybackResumeState? _latestResumeSnapshot;

  AudioPlaybackEngine get _engine => ref.read(audioPlaybackEngineProvider);
  PlaybackStateStore get _stateStore => ref.read(playbackStateStoreProvider);

  @override
  PlaybackState build() {
    _cachedStore = ref.read(playbackStateStoreProvider);
    ref.onDispose(() {
      final snap = _latestResumeSnapshot;
      if (snap != null) {
        _cachedStore.saveSync(snap);
      }
      _stopPollTimer();
      _stopSleepTimer();
    });
    _engine.setRemoteControlHandlers(
      onNext: () => unawaited(playNext()),
      onPrevious: () => unawaited(playPrevious()),
      onExternalSnapshot: _handleExternalSnapshot,
    );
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

  void _handleExternalSnapshot(PlaybackEngineSnapshot snap) {
    final activePath = state.currentTrack?.filePath;
    if (snap.currentPath != null &&
        activePath != null &&
        snap.currentPath != activePath) {
      return;
    }
    if (snap.isCompleted) {
      unawaited(_handleTrackCompleted(snap));
      return;
    }
    state = state.copyWith(
      isPlaying: snap.isPlaying,
      positionMs: snap.positionMs,
      durationMs: snap.durationMs > 0 ? snap.durationMs : state.durationMs,
      backendName: snap.backendName,
      lastError: snap.lastError,
      clearError: snap.isPlaying && snap.lastError == null,
    );
    if (snap.isPlaying) {
      _startPollTimer();
    } else {
      _stopPollTimer();
    }
    persistCurrentStateNow();
  }

  Future<void> _handleTrackCompleted(PlaybackEngineSnapshot snap) async {
    if (_isHandlingCompletion) return;
    final activePath = state.currentTrack?.filePath;
    if (snap.currentPath != null &&
        activePath != null &&
        snap.currentPath != activePath) {
      return;
    }

    _isHandlingCompletion = true;
    final gen = _playbackGeneration;
    try {
      if (_crossfadeAttenuated) {
        _crossfadeAttenuated = false;
        await _engine.setVolume(state.volume);
        if (gen != _playbackGeneration) return;
      }

      if (state.sleepStopAfterCurrentTrack) {
        _stopPollTimer();
        await _engine.pause();
        state = state.copyWith(
          isPlaying: false,
          positionMs: snap.positionMs,
          durationMs: snap.durationMs > 0 ? snap.durationMs : state.durationMs,
          backendName: snap.backendName,
          sleepStopAfterCurrentTrack: false,
        );
        persistCurrentStateNow();
        return;
      }

      if (state.repeatMode == RepeatMode.one && state.currentTrack != null) {
        await playTrack(state.currentTrack!);
        return;
      }

      final hasMoreInOrder = state.currentIndex + 1 < state.queue.length;
      final canShuffleAdvance = state.isShuffle && state.queue.length > 1;
      if (state.queue.isNotEmpty &&
          (state.repeatMode == RepeatMode.all ||
              hasMoreInOrder ||
              canShuffleAdvance)) {
        await playNext();
        return;
      }

      _stopPollTimer();
      state = state.copyWith(
        isPlaying: false,
        positionMs: snap.positionMs,
        durationMs: snap.durationMs > 0 ? snap.durationMs : state.durationMs,
        backendName: snap.backendName,
      );
      persistCurrentStateNow();
    } finally {
      _isHandlingCompletion = false;
    }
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

  void _stopSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
  }

  void _startSleepTimer() {
    _stopSleepTimer();
    _sleepTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => unawaited(_tickSleepTimer()),
    );
  }

  Future<void> _tickSleepTimer() async {
    final remaining = state.sleepTimerRemainingSeconds;
    if (remaining == null) {
      _stopSleepTimer();
      return;
    }
    if (remaining <= 1) {
      _stopSleepTimer();
      _stopPollTimer();
      await _engine.pause();
      state = state.copyWith(
        isPlaying: false,
        clearSleepTimer: true,
        sleepStopAfterCurrentTrack: false,
      );
      return;
    }
    state = state.copyWith(sleepTimerRemainingSeconds: remaining - 1);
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

  /// Restores the last active track, playback timestamp, and mode preferences
  /// from [PlaybackStateStore] on cold start, falling back to queue sync if
  /// no persisted match exists.
  Future<void> restoreFromLibraryAndSavedState(List<TrackModel> tracks) async {
    final saved = await _stateStore.load();
    if (saved == null) {
      if (tracks.isNotEmpty) {
        syncQueueFromLibrary(tracks);
      }
      return;
    }

    RepeatMode restoredRepeat = state.repeatMode;
    if (saved.repeatModeName != null) {
      for (final mode in RepeatMode.values) {
        if (mode.name == saved.repeatModeName) {
          restoredRepeat = mode;
          break;
        }
      }
    }

    try {
      await _engine.setVolume(saved.volume);
    } catch (_) {}

    if (tracks.isEmpty) {
      state = state.copyWith(
        repeatMode: restoredRepeat,
        isShuffle: saved.isShuffle,
        speed: saved.speed,
        volume: saved.volume,
        gaplessEnabled: saved.gaplessEnabled,
        crossfadeSeconds: saved.crossfadeSeconds,
      );
      return;
    }

    var matchIdx = -1;
    if (saved.trackId != null && saved.trackId!.isNotEmpty) {
      matchIdx = tracks.indexWhere((t) => t.id == saved.trackId);
    }
    if (matchIdx < 0 && saved.filePath != null && saved.filePath!.isNotEmpty) {
      matchIdx = tracks.indexWhere((t) => t.filePath == saved.filePath);
    }

    if (matchIdx < 0) {
      state = state.copyWith(
        repeatMode: restoredRepeat,
        isShuffle: saved.isShuffle,
        speed: saved.speed,
        volume: saved.volume,
        gaplessEnabled: saved.gaplessEnabled,
        crossfadeSeconds: saved.crossfadeSeconds,
      );
      syncQueueFromLibrary(tracks);
      return;
    }

    final restoredTrack = tracks[matchIdx];
    final clampedPos = restoredTrack.durationMs > 2000
        ? saved.positionMs.clamp(0, restoredTrack.durationMs - 1000)
        : 0;

    state = state.copyWith(
      queue: tracks,
      currentIndex: matchIdx,
      isPlaying: false,
      positionMs: clampedPos,
      durationMs: restoredTrack.durationMs,
      repeatMode: restoredRepeat,
      isShuffle: saved.isShuffle,
      speed: saved.speed,
      volume: saved.volume,
      gaplessEnabled: saved.gaplessEnabled,
      crossfadeSeconds: saved.crossfadeSeconds,
    );
    ref.read(appUiProvider.notifier).setCustomSeedColor(restoredTrack.seedColor);
  }

  void persistCurrentStateNow({bool sync = false}) {
    final track = state.currentTrack;
    final isRealTrack =
        track != null && !track.filePath.startsWith('demo://');
    final resume = PlaybackResumeState(
      trackId: isRealTrack ? track.id : null,
      filePath: isRealTrack ? track.filePath : null,
      positionMs: isRealTrack ? state.positionMs : 0,
      repeatModeName: state.repeatMode.name,
      isShuffle: state.isShuffle,
      speed: state.speed,
      volume: state.volume,
      gaplessEnabled: state.gaplessEnabled,
      crossfadeSeconds: state.crossfadeSeconds,
    );
    _latestResumeSnapshot = resume;
    _lastPersistedAt = DateTime.now();
    if (sync) {
      _stateStore.saveSync(resume);
    } else {
      unawaited(_stateStore.save(resume));
    }
  }

  /// Drag-and-drop queue reordering that keeps `currentIndex` tracking the
  /// currently playing song.
  void reorderQueue(int oldIndex, int newIndex) {
    final list = List<TrackModel>.of(state.queue);
    if (oldIndex < 0 || oldIndex >= list.length) return;
    var targetIndex = newIndex;
    if (oldIndex < targetIndex) {
      targetIndex -= 1;
    }
    targetIndex = targetIndex.clamp(0, list.length - 1);
    if (oldIndex == targetIndex) return;

    final currentTrackId = state.currentTrack?.id;
    final moved = list.removeAt(oldIndex);
    list.insert(targetIndex, moved);

    final updatedCurrentIndex = currentTrackId == null
        ? 0
        : list.indexWhere((t) => t.id == currentTrackId).clamp(0, list.length - 1);

    state = state.copyWith(
      queue: list,
      currentIndex: updatedCurrentIndex,
    );
  }

  void insertPlayNext(TrackModel track) {
    final list = List<TrackModel>.of(state.queue);
    if (list.isEmpty) {
      state = state.copyWith(queue: <TrackModel>[track], currentIndex: 0);
      return;
    }
    final insertAt = (state.currentIndex + 1).clamp(0, list.length);
    list.insert(insertAt, track);
    state = state.copyWith(queue: list);
  }

  void addToQueue(TrackModel track) {
    final list = List<TrackModel>.of(state.queue)..add(track);
    state = state.copyWith(queue: list);
  }

  void removeFromQueueAt(int index) {
    final list = List<TrackModel>.of(state.queue);
    if (index < 0 || index >= list.length || list.length <= 1) return;
    final currentId = state.currentTrack?.id;
    list.removeAt(index);
    var nextIndex = currentId == null
        ? 0
        : list.indexWhere((t) => t.id == currentId);
    if (nextIndex < 0) {
      nextIndex = index.clamp(0, list.length - 1);
    }
    state = state.copyWith(
      queue: list,
      currentIndex: nextIndex,
    );
  }

  void setGaplessEnabled(bool enabled) {
    state = state.copyWith(gaplessEnabled: enabled);
    persistCurrentStateNow();
  }

  void setCrossfadeSeconds(int seconds) {
    state = state.copyWith(crossfadeSeconds: seconds.clamp(0, 12));
    persistCurrentStateNow();
  }

  void setSleepTimerMinutes(int? minutes, {bool stopAfterCurrent = false}) {
    if (minutes == null && !stopAfterCurrent) {
      cancelSleepTimer();
      return;
    }
    if (minutes != null && minutes > 0) {
      state = state.copyWith(
        sleepTimerRemainingSeconds: minutes * 60,
        sleepStopAfterCurrentTrack: stopAfterCurrent,
      );
      _startSleepTimer();
    } else {
      _stopSleepTimer();
      state = state.copyWith(
        clearSleepTimer: true,
        sleepStopAfterCurrentTrack: stopAfterCurrent,
      );
    }
  }

  void cancelSleepTimer() {
    _stopSleepTimer();
    state = state.copyWith(
      clearSleepTimer: true,
      sleepStopAfterCurrentTrack: false,
    );
  }

  void clearUpcomingQueue() {
    final current = state.currentTrack;
    if (current == null || state.queue.length <= 1) return;
    _playHistory.clear();
    state = state.copyWith(queue: <TrackModel>[current], currentIndex: 0);
  }

  Future<void> playTrack(
    TrackModel track, {
    List<TrackModel>? newQueue,
    bool enablePolling = true,
    int initialPositionMs = 0,
  }) async {
    _playbackGeneration++;
    final queue = newQueue ?? state.queue;
    var index = queue.indexWhere((t) => t.id == track.id);
    final effectiveQueue = index >= 0 ? queue : <TrackModel>[track, ...queue];
    if (index < 0) index = 0;

    if (newQueue != null) {
      _playHistory.clear();
    } else if (state.queue.isNotEmpty &&
        state.currentIndex >= 0 &&
        state.currentIndex < state.queue.length &&
        state.currentIndex != index) {
      _playHistory.add(state.currentIndex);
      if (_playHistory.length > 50) {
        _playHistory.removeAt(0);
      }
    }

    if (_crossfadeAttenuated) {
      _crossfadeAttenuated = false;
      await _engine.setVolume(state.volume);
    }

    ref.read(appUiProvider.notifier).setCustomSeedColor(track.seedColor);
    ref.read(libraryProvider.notifier).notifyPlaybackRecorded(track.id);

    try {
      var snap = await _engine.loadAndPlay(
        track,
        initialPositionMs: initialPositionMs,
      );
      await _engine.setVolume(state.volume);
      if ((state.speed - 1.0).abs() > 0.01) {
        snap = await _engine.setSpeed(state.speed);
      }
      state = state.copyWith(
        queue: effectiveQueue,
        currentIndex: index,
        isPlaying: snap.isPlaying,
        positionMs: snap.positionMs,
        durationMs: snap.durationMs > 0 ? snap.durationMs : track.durationMs,
        backendName: snap.backendName,
        clearError: true,
      );
      persistCurrentStateNow();
      if (enablePolling) {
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
      _playbackGeneration++;
      _stopPollTimer();
      try {
        final snap = await _engine.pause();
        state = state.copyWith(
          isPlaying: snap.isPlaying,
          positionMs: snap.positionMs,
          backendName: snap.backendName,
          lastError: snap.lastError,
        );
        persistCurrentStateNow();
      } catch (e) {
        state = state.copyWith(
          isPlaying: false,
          lastError: '暂停失败: $e',
        );
      }
      return;
    }

    _playbackGeneration++;
    final track = state.currentTrack;
    if (track == null) return;

    PlaybackEngineSnapshot snap;
    try {
      snap = await _engine.getSnapshot();
    } catch (_) {
      await playTrack(
        track,
        enablePolling: enablePolling,
        initialPositionMs: state.positionMs > 0 ? state.positionMs : 0,
      );
      return;
    }

    final resumeMs = !snap.isCompleted &&
            (snap.positionMs > 0 || state.positionMs > 0)
        ? (snap.positionMs > 0 ? snap.positionMs : state.positionMs)
        : 0;

    if (snap.isCompleted ||
        !snap.isPrepared ||
        snap.lastError != null ||
        snap.currentPath == null ||
        snap.currentPath != track.filePath) {
      await playTrack(
        track,
        enablePolling: enablePolling,
        initialPositionMs: resumeMs,
      );
      return;
    }

    try {
      final playSnap = await _engine.play();
      if (!playSnap.isPlaying) {
        final fallbackMs = !playSnap.isCompleted &&
                (playSnap.positionMs > 0 || resumeMs > 0)
            ? (playSnap.positionMs > 0 ? playSnap.positionMs : resumeMs)
            : 0;
        await playTrack(
          track,
          enablePolling: enablePolling,
          initialPositionMs: fallbackMs,
        );
        return;
      }
      state = state.copyWith(
        isPlaying: playSnap.isPlaying,
        positionMs: playSnap.positionMs,
        durationMs: playSnap.durationMs > 0
            ? playSnap.durationMs
            : state.durationMs,
        backendName: playSnap.backendName,
        clearError: true,
      );
      persistCurrentStateNow();
      if (enablePolling) {
        _startPollTimer();
      }
    } catch (_) {
      await playTrack(
        track,
        enablePolling: enablePolling,
        initialPositionMs: resumeMs,
      );
    }
  }

  Future<void> playAllInOrder(
    List<TrackModel> tracks, {
    bool enablePolling = true,
  }) async {
    if (tracks.isEmpty) return;
    if (state.isShuffle) {
      state = state.copyWith(isShuffle: false);
    }
    await playTrack(
      tracks.first,
      newQueue: tracks,
      enablePolling: enablePolling,
    );
  }

  Future<void> playShuffled(
    List<TrackModel> tracks, {
    bool enablePolling = true,
  }) async {
    if (tracks.isEmpty) return;
    if (!state.isShuffle) {
      state = state.copyWith(isShuffle: true);
    }
    final pickedIndex =
        tracks.length == 1 ? 0 : _random.nextInt(tracks.length);
    await playTrack(
      tracks[pickedIndex],
      newQueue: tracks,
      enablePolling: enablePolling,
    );
  }

  Future<void> playNext({bool enablePolling = true}) async {
    if (state.queue.isEmpty) return;
    int nextIndex;
    if (state.isShuffle && state.queue.length > 1) {
      do {
        nextIndex = _random.nextInt(state.queue.length);
      } while (nextIndex == state.currentIndex);
    } else {
      nextIndex = (state.currentIndex + 1) % state.queue.length;
    }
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
    int prevIndex;
    if (state.isShuffle && _playHistory.isNotEmpty) {
      prevIndex = _playHistory.removeLast().clamp(0, state.queue.length - 1);
    } else {
      prevIndex =
          (state.currentIndex - 1 + state.queue.length) % state.queue.length;
    }
    await playTrack(
      state.queue[prevIndex],
      enablePolling: enablePolling,
    );
  }

  Future<void> seekTo(int positionMs) async {
    _playbackGeneration++;
    final snap = await _engine.seek(positionMs);
    state = state.copyWith(
      positionMs: snap.positionMs,
      backendName: snap.backendName,
    );
    persistCurrentStateNow();
  }

  Future<void> setVolume(double volume) async {
    final snap = await _engine.setVolume(volume);
    state = state.copyWith(volume: snap.volume);
    persistCurrentStateNow();
  }

  Future<void> setSpeed(double speed) async {
    final snap = await _engine.setSpeed(speed);
    state = state.copyWith(speed: snap.speed);
    persistCurrentStateNow();
  }

  void cycleRepeatMode() {
    final next =
        RepeatMode.values[(state.repeatMode.index + 1) %
            RepeatMode.values.length];
    state = state.copyWith(repeatMode: next);
    persistCurrentStateNow();
  }

  void toggleShuffle() {
    state = state.copyWith(isShuffle: !state.isShuffle);
    persistCurrentStateNow();
  }

  /// Refreshes a track inside the active playback queue after atomic FLAC
  /// metadata/cover/bilingual lyrics injection so lyrics and theme seed color
  /// update immediately in the UI.
  void refreshTrackInQueue(TrackModel updatedTrack) {
    if (state.queue.isEmpty) {
      return;
    }
    var changed = false;
    final updatedQueue = state.queue.map((t) {
      if (t.id == updatedTrack.id || t.filePath == updatedTrack.filePath) {
        changed = true;
        return updatedTrack;
      }
      return t;
    }).toList();

    if (!changed) {
      return;
    }
    state = state.copyWith(queue: updatedQueue);
    final active = state.currentTrack;
    if (active != null &&
        (active.id == updatedTrack.id ||
            active.filePath == updatedTrack.filePath)) {
      ref
          .read(appUiProvider.notifier)
          .setCustomSeedColor(updatedTrack.seedColor);
    }
  }

  Future<void> syncOnAppResumed() async {
    await refreshSnapshot();
    if (state.isPlaying) {
      _startPollTimer();
    }
  }

  Future<void> refreshSnapshot() async {
    if (_isHandlingCompletion) return;
    final gen = _playbackGeneration;
    final snap = await _engine.getSnapshot();
    if (gen != _playbackGeneration || _isHandlingCompletion) {
      return;
    }
    if (snap.isCompleted) {
      await _handleTrackCompleted(snap);
      return;
    } else if (!snap.isPlaying) {
      _stopPollTimer();
    } else if (snap.isPlaying &&
        !state.gaplessEnabled &&
        state.crossfadeSeconds > 0 &&
        snap.durationMs > state.crossfadeSeconds * 1000) {
      final remainingMs = snap.durationMs - snap.positionMs;
      final fadeWindowMs = state.crossfadeSeconds * 1000;
      if (remainingMs > 0 && remainingMs <= fadeWindowMs) {
        final factor = (remainingMs / fadeWindowMs).clamp(0.08, 1.0);
        _crossfadeAttenuated = true;
        await _engine.setVolume(state.volume * factor);
      } else if (_crossfadeAttenuated) {
        _crossfadeAttenuated = false;
        await _engine.setVolume(state.volume);
      }
    }
    state = state.copyWith(
      isPlaying: snap.isPlaying,
      positionMs: snap.positionMs,
      durationMs: snap.durationMs > 0 ? snap.durationMs : state.durationMs,
      backendName: snap.backendName,
      lastError: snap.lastError,
      clearError: snap.isPlaying && snap.lastError == null,
    );
    final now = DateTime.now();
    if (_lastPersistedAt == null ||
        now.difference(_lastPersistedAt!) >= const Duration(seconds: 3)) {
      persistCurrentStateNow();
    }
  }
}

final playbackProvider = NotifierProvider<PlaybackNotifier, PlaybackState>(
  PlaybackNotifier.new,
);
