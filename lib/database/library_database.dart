import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:rust_core/rust_core.dart';

import '../models/library_views.dart';
import '../models/track.dart';

/// Crash-safe local library database with atomic temp-file write-back,
/// incremental upsert preserving user favorites/stats, custom playlists,
/// multi-dimensional aggregations (albums, artists, genres, folders),
/// listening statistics, and full-text search.
class LibraryDatabase {
  LibraryDatabase({String? storageDirPath})
      : _storageDirPath = storageDirPath;

  final String? _storageDirPath;
  final Map<String, TrackModel> _tracksById = <String, TrackModel>{};
  final Map<String, PlaylistModel> _playlistsById = <String, PlaylistModel>{};
  final List<String> _scanDirectories = <String>[];

  static String? _configuredStorageDir;
  static String? _configuredArtworkCacheDir;

  /// Configures writable platform-specific storage & cover cache directories
  /// (essential on Android where `HOME` is unset or non-writable).
  static void configureAppPaths({
    String? storageDirPath,
    String? artworkCacheDirPath,
  }) {
    if (storageDirPath != null && storageDirPath.trim().isNotEmpty) {
      _configuredStorageDir = storageDirPath.trim();
    }
    if (artworkCacheDirPath != null &&
        artworkCacheDirPath.trim().isNotEmpty) {
      _configuredArtworkCacheDir = artworkCacheDirPath.trim();
    }
  }

  static String? resolveDefaultStorageDir() {
    if (_configuredStorageDir != null) {
      return _configuredStorageDir;
    }
    try {
      if (Platform.isWindows) {
        final localAppData = Platform.environment['LOCALAPPDATA'];
        if (localAppData != null && localAppData.trim().isNotEmpty) {
          return p.join(localAppData, 'LiquidPlayer');
        }
        final profile = Platform.environment['USERPROFILE'];
        if (profile != null && profile.trim().isNotEmpty) {
          return p.join(profile, '.liquid_player');
        }
      }
      final home = Platform.environment['HOME'];
      if (home != null && home.trim().isNotEmpty) {
        return p.join(home, '.liquid_player');
      }
    } catch (_) {}
    return null;
  }

  static String resolveDefaultArtworkCacheDir() {
    if (_configuredArtworkCacheDir != null) {
      return _configuredArtworkCacheDir!;
    }
    final storage = resolveDefaultStorageDir();
    if (storage != null) {
      return p.join(storage, 'artwork_cache');
    }
    return p.join(Directory.systemTemp.path, 'liquid_player_art_cache');
  }

  List<TrackModel> get allTracks =>
      sortTracks(_tracksById.values.toList(), TrackSortOption.artistAndAlbum);

  List<PlaylistModel> get allPlaylists {
    final list = _playlistsById.values.toList();
    list.sort((a, b) => a.createdAtMs.compareTo(b.createdAtMs));
    return list;
  }

  List<String> get scanDirectories => List<String>.unmodifiable(_scanDirectories);

  TrackModel? getById(String id) => _tracksById[id];

  static List<TrackModel> sortTracks(
    List<TrackModel> input,
    TrackSortOption option,
  ) {
    final list = List<TrackModel>.of(input);
    switch (option) {
      case TrackSortOption.artistAndAlbum:
        list.sort((a, b) {
          final artistCmp =
              a.artist.toLowerCase().compareTo(b.artist.toLowerCase());
          if (artistCmp != 0) return artistCmp;
          final albumCmp =
              a.album.toLowerCase().compareTo(b.album.toLowerCase());
          if (albumCmp != 0) return albumCmp;
          final trackA = a.trackNumber ?? 999;
          final trackB = b.trackNumber ?? 999;
          if (trackA != trackB) return trackA.compareTo(trackB);
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        });
      case TrackSortOption.title:
        list.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
      case TrackSortOption.durationDesc:
        list.sort((a, b) => b.durationMs.compareTo(a.durationMs));
      case TrackSortOption.formatQuality:
        list.sort((a, b) {
          if (a.isLossless != b.isLossless) {
            return a.isLossless ? -1 : 1;
          }
          final srA = a.sampleRate ?? 0;
          final srB = b.sampleRate ?? 0;
          if (srA != srB) return srB.compareTo(srA);
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        });
    }
    return list;
  }

  List<TrackModel> search(
    String query, {
    TrackSortOption sortOption = TrackSortOption.artistAndAlbum,
  }) {
    final normalized = query.trim().toLowerCase();
    final sorted = sortTracks(_tracksById.values.toList(), sortOption);
    if (normalized.isEmpty) return sorted;
    return sorted.where((track) {
      return track.title.toLowerCase().contains(normalized) ||
          track.artist.toLowerCase().contains(normalized) ||
          track.album.toLowerCase().contains(normalized) ||
          (track.genre?.toLowerCase().contains(normalized) ?? false) ||
          track.parentDir.toLowerCase().contains(normalized) ||
          (track.embeddedLyrics?.toLowerCase().contains(normalized) ?? false);
    }).toList();
  }

  List<TrackModel> get favoriteTracks =>
      allTracks.where((t) => t.isFavorite).toList();

  List<TrackModel> get recentlyPlayedTracks {
    final played = _tracksById.values
        .where((t) => t.lastPlayedMs != null && t.lastPlayedMs! > 0)
        .toList();
    played.sort((a, b) => (b.lastPlayedMs ?? 0).compareTo(a.lastPlayedMs ?? 0));
    return played;
  }

  List<AlbumSummary> buildAlbumSummaries() {
    final grouped = <String, List<TrackModel>>{};
    for (final track in allTracks) {
      final key =
          '${track.album.trim().toLowerCase()}::${(track.albumArtist ?? track.artist).trim().toLowerCase()}';
      grouped.putIfAbsent(key, () => <TrackModel>[]).add(track);
    }

    final summaries = <AlbumSummary>[];
    for (final entry in grouped.entries) {
      final tracks = entry.value;
      final first = tracks.first;
      final artTrack = tracks
          .where((t) => t.artworkCachePath != null)
          .firstOrNull;
      summaries.add(
        AlbumSummary(
          id: entry.key,
          title: first.album,
          artist: first.albumArtist ?? first.artist,
          year: first.year,
          tracks: tracks,
          seedColorArgb: (artTrack ?? first).seedColorArgb,
          artworkCachePath: artTrack?.artworkCachePath,
        ),
      );
    }
    summaries.sort(
      (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
    );
    return summaries;
  }

  List<ArtistSummary> buildArtistSummaries() {
    final grouped = <String, List<TrackModel>>{};
    final displayNames = <String, String>{};

    for (final track in allTracks) {
      final artistNames = ArtistSummary.splitArtistNames(track.artist);
      for (final rawName in artistNames) {
        final key = rawName.toLowerCase();
        displayNames.putIfAbsent(key, () => rawName);
        grouped.putIfAbsent(key, () => <TrackModel>[]).add(track);
      }
    }

    final summaries = <ArtistSummary>[];
    for (final entry in grouped.entries) {
      final tracks = entry.value;
      final albums = tracks
          .map((t) => t.album.toLowerCase())
          .toSet()
          .length;
      summaries.add(
        ArtistSummary(
          name: displayNames[entry.key] ?? entry.key,
          tracks: tracks,
          albumCount: albums,
          seedColorArgb: tracks.first.seedColorArgb,
        ),
      );
    }
    summaries.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    return summaries;
  }

  List<GenreSummary> buildGenreSummaries() {
    final grouped = <String, List<TrackModel>>{};
    for (final track in allTracks) {
      final genreName = (track.genre != null && track.genre!.trim().isNotEmpty)
          ? track.genre!.trim()
          : '未分类流派 (Unspecified)';
      grouped.putIfAbsent(genreName, () => <TrackModel>[]).add(track);
    }

    final summaries = grouped.entries.map((e) {
      return GenreSummary(
        name: e.key,
        tracks: e.value,
        seedColorArgb: e.value.first.seedColorArgb,
      );
    }).toList();
    summaries.sort((a, b) => b.trackCount.compareTo(a.trackCount));
    return summaries;
  }

  List<FolderSummary> buildFolderSummaries() {
    final grouped = <String, List<TrackModel>>{};
    for (final track in allTracks) {
      final folder = track.parentDir.isEmpty ? 'root' : track.parentDir;
      grouped.putIfAbsent(folder, () => <TrackModel>[]).add(track);
    }

    final summaries = grouped.entries.map((e) {
      return FolderSummary(
        path: e.key,
        folderName: FolderSummary.extractFolderName(e.key),
        tracks: e.value,
      );
    }).toList();
    summaries.sort(
      (a, b) =>
          a.folderName.toLowerCase().compareTo(b.folderName.toLowerCase()),
    );
    return summaries;
  }

  ListeningStatsSummary buildStatsSummary() {
    final tracks = allTracks;
    final totalTracks = tracks.length;
    final losslessTracks = tracks.where((t) => t.isLossless).length;
    var totalPlays = 0;
    var totalDurationMs = 0;

    final artistPlayCounts = <String, ({int plays, int tracks})>{};
    final albumPlayCounts = <String, ({String artist, int plays})>{};

    for (final track in tracks) {
      totalPlays += track.playCount;
      totalDurationMs += track.playCount * track.durationMs;

      for (final artistName in ArtistSummary.splitArtistNames(track.artist)) {
        final prev = artistPlayCounts[artistName] ?? (plays: 0, tracks: 0);
        artistPlayCounts[artistName] = (
          plays: prev.plays + track.playCount,
          tracks: prev.tracks + 1,
        );
      }

      final prevAlbum =
          albumPlayCounts[track.album] ?? (artist: track.artist, plays: 0);
      albumPlayCounts[track.album] = (
        artist: prevAlbum.artist,
        plays: prevAlbum.plays + track.playCount,
      );
    }

    final topTracks = List<TrackModel>.of(tracks)
      ..sort((a, b) {
        final cmp = b.playCount.compareTo(a.playCount);
        if (cmp != 0) return cmp;
        return a.title.compareTo(b.title);
      });

    final topArtists = artistPlayCounts.entries
        .map(
          (e) => (
            artist: e.key,
            playCount: e.value.plays,
            trackCount: e.value.tracks,
          ),
        )
        .toList()
      ..sort((a, b) {
        final cmp = b.playCount.compareTo(a.playCount);
        if (cmp != 0) return cmp;
        return b.trackCount.compareTo(a.trackCount);
      });

    final topAlbums = albumPlayCounts.entries
        .map(
          (e) => (
            album: e.key,
            artist: e.value.artist,
            playCount: e.value.plays,
          ),
        )
        .toList()
      ..sort((a, b) => b.playCount.compareTo(a.playCount));

    return ListeningStatsSummary(
      totalTracks: totalTracks,
      losslessTracks: losslessTracks,
      totalPlays: totalPlays,
      totalListeningDurationMs: totalDurationMs,
      topTracks: topTracks.take(8).toList(),
      topArtists: topArtists.take(6).toList(),
      topAlbums: topAlbums.take(6).toList(),
    );
  }

  PlaylistModel createPlaylist(String name, {String description = ''}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final id = 'pl_${now}_${_playlistsById.length}';
    final playlist = PlaylistModel(
      id: id,
      name: name.trim().isEmpty ? '新歌单' : name.trim(),
      description: description.trim(),
      trackIds: const [],
      createdAtMs: now,
      updatedAtMs: now,
    );
    _playlistsById[id] = playlist;
    return playlist;
  }

  void deletePlaylist(String playlistId) {
    _playlistsById.remove(playlistId);
  }

  PlaylistModel? renamePlaylist(
    String playlistId,
    String newName, {
    String? description,
  }) {
    final existing = _playlistsById[playlistId];
    if (existing == null) return null;
    final updated = existing.copyWith(
      name: newName.trim().isEmpty ? existing.name : newName.trim(),
      description: description?.trim() ?? existing.description,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    _playlistsById[playlistId] = updated;
    return updated;
  }

  PlaylistModel? addTrackToPlaylist(String playlistId, String trackId) {
    final existing = _playlistsById[playlistId];
    if (existing == null) return null;
    if (existing.trackIds.contains(trackId)) return existing;
    final updated = existing.copyWith(
      trackIds: <String>[...existing.trackIds, trackId],
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    _playlistsById[playlistId] = updated;
    return updated;
  }

  PlaylistModel? removeTrackFromPlaylist(String playlistId, String trackId) {
    final existing = _playlistsById[playlistId];
    if (existing == null) return null;
    final updatedIds = existing.trackIds.where((id) => id != trackId).toList();
    final updated = existing.copyWith(
      trackIds: updatedIds,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    _playlistsById[playlistId] = updated;
    return updated;
  }

  PlaylistModel? reorderPlaylistTracks(
    String playlistId,
    int oldIndex,
    int newIndex,
  ) {
    final existing = _playlistsById[playlistId];
    if (existing == null) return null;
    final ids = List<String>.of(existing.trackIds);
    if (oldIndex < 0 || oldIndex >= ids.length) return existing;
    var targetIndex = newIndex;
    if (oldIndex < targetIndex) {
      targetIndex -= 1;
    }
    targetIndex = targetIndex.clamp(0, ids.length - 1);
    final moved = ids.removeAt(oldIndex);
    ids.insert(targetIndex, moved);
    final updated = existing.copyWith(
      trackIds: ids,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    _playlistsById[playlistId] = updated;
    return updated;
  }

  List<TrackModel> resolvePlaylistTracks(String playlistId) {
    final pl = _playlistsById[playlistId];
    if (pl == null) return const [];
    return pl.trackIds
        .map((id) => _tracksById[id])
        .whereType<TrackModel>()
        .toList();
  }

  static String _normalizeBoundaryPath(String input, {bool? windowsStyle}) {
    final isWin = windowsStyle ?? Platform.isWindows;
    var norm = input.trim().replaceAll('\\', '/');
    while (norm.length > 1 && norm.endsWith('/')) {
      norm = norm.substring(0, norm.length - 1);
    }
    return isWin ? norm.toLowerCase() : norm;
  }

  /// Blocks broad Android top-level storage roots so a SAF root selection or
  /// legacy config never crawls every folder on the phone.
  static bool isBlockedAndroidStorageRoot(String dirPath) {
    final norm = _normalizeBoundaryPath(dirPath, windowsStyle: false)
        .toLowerCase();
    return norm == '/' ||
        norm == '/storage' ||
        norm == '/storage/emulated' ||
        norm == '/storage/emulated/0' ||
        norm == '/sdcard' ||
        norm == '/storage/self/primary';
  }

  /// Blocks scanning an entire Windows drive root such as `C:\` or `D:/`.
  static bool isBlockedWindowsDriveRoot(String dirPath) {
    final trimmed = dirPath.trim();
    return RegExp(r'^[A-Za-z]:[\\/]*$').hasMatch(trimmed);
  }

  /// Strictly checks whether [filePath] resides inside [dirPath], preventing
  /// sibling prefix collisions (e.g. `/Music2/a.flac` matching `/Music`).
  static bool isPathWithinDirectory(String filePath, String dirPath) {
    final isWin = Platform.isWindows ||
        RegExp(r'^[A-Za-z]:[\\/]').hasMatch(dirPath) ||
        RegExp(r'^[A-Za-z]:[\\/]').hasMatch(filePath);
    final normFile = _normalizeBoundaryPath(filePath, windowsStyle: isWin);
    final normDir = _normalizeBoundaryPath(dirPath, windowsStyle: isWin);
    if (normFile.isEmpty || normDir.isEmpty) return false;
    if (normDir == '/') return normFile.startsWith('/');
    return normFile == normDir || normFile.startsWith('$normDir/');
  }

  void addScanDirectory(String dirPath) {
    final normalized = p.normalize(dirPath);
    if (!_scanDirectories.contains(normalized)) {
      _scanDirectories.add(normalized);
    }
  }

  void setSingleScanDirectory(String dirPath) {
    final normalized = p.normalize(dirPath);
    _scanDirectories
      ..clear()
      ..add(normalized);
    pruneTracksOutsideScanDirectories();
  }

  void removeScanDirectory(String dirPath) {
    final targetNorm = _normalizeBoundaryPath(dirPath);
    _scanDirectories.removeWhere(
      (d) => _normalizeBoundaryPath(d) == targetNorm,
    );
    pruneTracksOutsideScanDirectories();
  }

  /// Drops non-demo tracks whose files do not reside inside any active
  /// registered directory in [_scanDirectories].
  void pruneTracksOutsideScanDirectories() {
    if (_scanDirectories.isEmpty) {
      _tracksById.removeWhere((_, t) => !t.filePath.startsWith('demo://'));
      return;
    }
    _tracksById.removeWhere((_, t) {
      if (t.filePath.startsWith('demo://')) return false;
      return !_scanDirectories.any(
        (dir) => isPathWithinDirectory(t.filePath, dir),
      );
    });
  }

  /// Replaces the indexed tracks belonging to [dirPath] with [scannedList],
  /// filtering strictly to files within [dirPath] while preserving user state
  /// (`isFavorite`, `playCount`, `lastPlayedMs`).
  int replaceScannedTracksForDirectory(
    String dirPath,
    List<ScannedTrack> scannedList,
  ) {
    final filtered = scannedList
        .where((s) => isPathWithinDirectory(s.filePath, dirPath))
        .toList();
    final scannedIds = filtered.map((s) => s.id).toSet();

    _tracksById.removeWhere((_, existing) {
      if (existing.filePath.startsWith('demo://')) return false;
      return isPathWithinDirectory(existing.filePath, dirPath) &&
          !scannedIds.contains(existing.id);
    });

    return upsertScannedTracks(filtered);
  }

  /// Upserts scanned tracks while preserving existing user state (`isFavorite`,
  /// `playCount`, `lastPlayedMs`). Removes virtual `demo://` placeholder entries
  /// once real local audio files are indexed.
  int upsertScannedTracks(List<ScannedTrack> scannedList) {
    if (scannedList.isNotEmpty) {
      _tracksById.removeWhere((_, t) => t.filePath.startsWith('demo://'));
    }
    for (final scanned in scannedList) {
      final existing = _tracksById[scanned.id];
      _tracksById[scanned.id] = TrackModel.fromScanned(
        scanned,
        isFavorite: existing?.isFavorite ?? false,
        playCount: existing?.playCount ?? 0,
        lastPlayedMs: existing?.lastPlayedMs,
      );
    }
    return scannedList.length;
  }

  void upsertTrackModels(List<TrackModel> models) {
    for (final model in models) {
      _tracksById[model.id] = model;
    }
  }

  TrackModel? toggleFavorite(String trackId) {
    final existing = _tracksById[trackId];
    if (existing == null) return null;
    final updated = existing.copyWith(isFavorite: !existing.isFavorite);
    _tracksById[trackId] = updated;
    return updated;
  }

  TrackModel? recordPlayback(String trackId) {
    final existing = _tracksById[trackId];
    if (existing == null) return null;
    final updated = existing.copyWith(
      playCount: existing.playCount + 1,
      lastPlayedMs: DateTime.now().millisecondsSinceEpoch,
    );
    _tracksById[trackId] = updated;
    return updated;
  }

  Future<void> loadFromDisk() async {
    final dbFile = _resolveDbFile();
    if (dbFile == null || !dbFile.existsSync()) return;
    try {
      final raw = await dbFile.readAsString();
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final dirs = (decoded['scanDirectories'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .where((d) => !Platform.isAndroid || !isBlockedAndroidStorageRoot(d));
      _scanDirectories
        ..clear()
        ..addAll(dirs);

      final tracksJson = decoded['tracks'] as List<dynamic>? ?? const [];
      _tracksById.clear();
      for (final item in tracksJson) {
        if (item is Map<String, dynamic>) {
          final track = TrackModel.fromJson(item);
          // Skip stale non-demo file entries if the backing file no longer exists
          if (!track.filePath.startsWith('demo://') &&
              !File(track.filePath).existsSync()) {
            continue;
          }
          _tracksById[track.id] = track;
        }
      }
      if (Platform.isAndroid || _scanDirectories.isNotEmpty) {
        pruneTracksOutsideScanDirectories();
      }

      final playlistsJson = decoded['playlists'] as List<dynamic>? ?? const [];
      _playlistsById.clear();
      for (final item in playlistsJson) {
        if (item is Map<String, dynamic>) {
          final pl = PlaylistModel.fromJson(item);
          _playlistsById[pl.id] = pl;
        }
      }
    } catch (_) {
      // Salvage strategy: corrupted cache file does not crash startup.
    }
  }

  Future<void> saveToDisk() async {
    final dbFile = _resolveDbFile();
    if (dbFile == null) return;
    try {
      await dbFile.parent.create(recursive: true);
      final tmpFile = File('${dbFile.path}.tmp');
      final payload = jsonEncode({
        'version': 2,
        'scanDirectories': _scanDirectories,
        'tracks': allTracks.map((t) => t.toJson()).toList(),
        'playlists': allPlaylists.map((pl) => pl.toJson()).toList(),
      });
      await tmpFile.writeAsString(payload, flush: true);
      if (dbFile.existsSync()) {
        await dbFile.delete();
      }
      await tmpFile.rename(dbFile.path);
    } catch (_) {
      // Ignore write failures in read-only test sandboxes.
    }
  }

  File? _resolveDbFile() {
    final dirPath = _storageDirPath;
    if (dirPath == null || dirPath.isEmpty) return null;
    return File(p.join(dirPath, 'liquid_library_db.json'));
  }
}
