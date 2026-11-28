import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:rust_core/rust_core.dart';

import '../core/platform/android_platform_bridge.dart';
import '../database/library_database.dart';
import '../models/library_views.dart';
import '../models/track.dart';
import 'theme_provider.dart';

@immutable
class LibraryState {
  const LibraryState({
    this.tracks = const [],
    this.playlists = const [],
    this.scanDirectories = const [],
    this.browseTab = LibraryBrowseTab.songs,
    this.sortOption = TrackSortOption.artistAndAlbum,
    this.searchQuery = '',
    this.isScanning = false,
    this.lastScannedFilesChecked = 0,
    this.lastScanElapsedMs = 0,
    this.lastScanRootDir,
    this.lastScanError,
  });

  final List<TrackModel> tracks;
  final List<PlaylistModel> playlists;
  final List<String> scanDirectories;
  final LibraryBrowseTab browseTab;
  final TrackSortOption sortOption;
  final String searchQuery;
  final bool isScanning;
  final int lastScannedFilesChecked;
  final int lastScanElapsedMs;
  final String? lastScanRootDir;
  final String? lastScanError;

  List<TrackModel> get filteredTracks {
    final sorted = LibraryDatabase.sortTracks(tracks, sortOption);
    final q = searchQuery.trim().toLowerCase();
    if (q.isEmpty) return sorted;
    return sorted.where((t) {
      return t.title.toLowerCase().contains(q) ||
          t.artist.toLowerCase().contains(q) ||
          t.album.toLowerCase().contains(q) ||
          (t.genre?.toLowerCase().contains(q) ?? false) ||
          t.parentDir.toLowerCase().contains(q) ||
          t.format.toLowerCase().contains(q) ||
          (t.embeddedLyrics?.toLowerCase().contains(q) ?? false);
    }).toList();
  }

  List<TrackModel> get favoriteTracks =>
      filteredTracks.where((t) => t.isFavorite).toList();

  List<TrackModel> get recentlyPlayedTracks {
    final list = filteredTracks
        .where((t) => t.lastPlayedMs != null && t.lastPlayedMs! > 0)
        .toList();
    list.sort((a, b) => (b.lastPlayedMs ?? 0).compareTo(a.lastPlayedMs ?? 0));
    return list;
  }

  int get losslessCount => tracks.where((t) => t.isLossless).length;

  LibraryState copyWith({
    List<TrackModel>? tracks,
    List<PlaylistModel>? playlists,
    List<String>? scanDirectories,
    LibraryBrowseTab? browseTab,
    TrackSortOption? sortOption,
    String? searchQuery,
    bool? isScanning,
    int? lastScannedFilesChecked,
    int? lastScanElapsedMs,
    String? lastScanRootDir,
    String? lastScanError,
    bool clearError = false,
  }) {
    return LibraryState(
      tracks: tracks ?? this.tracks,
      playlists: playlists ?? this.playlists,
      scanDirectories: scanDirectories ?? this.scanDirectories,
      browseTab: browseTab ?? this.browseTab,
      sortOption: sortOption ?? this.sortOption,
      searchQuery: searchQuery ?? this.searchQuery,
      isScanning: isScanning ?? this.isScanning,
      lastScannedFilesChecked:
          lastScannedFilesChecked ?? this.lastScannedFilesChecked,
      lastScanElapsedMs: lastScanElapsedMs ?? this.lastScanElapsedMs,
      lastScanRootDir: lastScanRootDir ?? this.lastScanRootDir,
      lastScanError: clearError ? null : (lastScanError ?? this.lastScanError),
    );
  }
}

final libraryDatabaseProvider = Provider<LibraryDatabase>((ref) {
  return LibraryDatabase(
    storageDirPath: LibraryDatabase.resolveDefaultStorageDir(),
  );
});

class LibraryNotifier extends Notifier<LibraryState> {
  LibraryDatabase get _db => ref.read(libraryDatabaseProvider);

  @override
  LibraryState build() {
    if (_db.allTracks.isEmpty) {
      final demoModels = _buildInitialDemoTracks();
      _db.upsertTrackModels(demoModels);
    }
    if (_db.allPlaylists.isEmpty) {
      final pl = _db.createPlaylist(
        '发烧试音精选 (Hi-Res Audiophile)',
        description: '24-bit 无损经典试音曲单',
      );
      for (final track in _db.allTracks.take(3)) {
        _db.addTrackToPlaylist(pl.id, track.id);
      }
    }
    return LibraryState(
      tracks: _db.allTracks,
      playlists: _db.allPlaylists,
      scanDirectories: _db.scanDirectories,
    );
  }

  List<TrackModel> _buildInitialDemoTracks() {
    const genres = ['Progressive Rock', 'J-Pop', 'Classic Rock', 'Electronic'];
    const multiLineLyrics = [
      '''[ti:Time]
[ar:Pink Floyd]
[00:00.00]Morning light reflects across the quiet river
[00:00.00]晨光映照在宁静的河面上
[00:08.50]Crystal waves move gently through the mist
[00:08.50]晶莹的波浪在薄雾中轻轻涌动
[00:17.20]Resonance flows across the open horizon
[00:17.20]共鸣回荡在开阔的地平线上
[02:38.10]Every note shimmers inside the liquid glass
[02:38.10]每一个音符都在液态玻璃中闪烁''',
      '''[ti:First Love]
[ar:宇多田ヒカル]
[00:00.00]静かな夜に星が降る
[00:00.00]寂静的夜里星光洒落
[00:10.00]ガラスの海に響くメロディ
[00:10.00]玻璃之海中回响的旋律
[02:16.40]いつまでも心に輝く光
[02:16.40]永远在心中闪耀的光芒''',
      '''[ti:Hotel California]
[ar:Eagles]
[00:00.00]Golden sunset glowing over the canyon road
[00:00.00]金色夕阳照亮峡谷公路
[00:12.00]Cool evening breeze carries a distant chord
[00:12.00]凉爽的晚风送来远方的和弦
[04:25.00]Acoustic strings echo under the desert stars
[04:25.00]原声琴弦在荒漠星空下回荡''',
      '''[ti:Give Life Back to Music]
[ar:Daft Punk]
[00:00.00]Analog synth waves pulse in stereo space
[00:00.00]模拟合成器声波在立体声空间脉动
[00:10.00]Harmonic rhythm illuminates the night
[00:10.00]谐波律动点亮夜色
[01:18.50]Pure lossless frequency in full motion
[01:18.50]纯净无损频率全速律动''',
    ];

    final list = <TrackModel>[];
    for (var i = 0; i < kDemoLosslessTracks.length; i++) {
      final d = kDemoLosslessTracks[i];
      list.add(
        TrackModel(
          id: 'demo_$i',
          filePath: 'demo://track_$i.flac',
          parentDir: 'demo://library',
          fileName: '${d.artist} - ${d.title}.flac',
          fileSize: 38 * 1024 * 1024,
          modifiedMs: 0,
          title: d.title,
          artist: d.artist,
          album: d.album,
          genre: genres[i % genres.length],
          trackNumber: i + 1,
          year: 2022,
          durationMs: 256000,
          format: 'FLAC',
          sampleRate: 96000,
          bitDepth: 24,
          bitrateKbps: 2850,
          channels: 2,
          embeddedLyrics: multiLineLyrics[i % multiLineLyrics.length],
          seedColorArgb: d.seedColor.toARGB32(),
          isFavorite: i == 0,
          playCount: (4 - i) * 3,
          lastPlayedMs: DateTime.now().millisecondsSinceEpoch - i * 3600000,
        ),
      );
    }
    return list;
  }

  void setBrowseTab(LibraryBrowseTab tab) {
    state = state.copyWith(browseTab: tab);
  }

  void setSortOption(TrackSortOption option) {
    state = state.copyWith(sortOption: option);
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void toggleFavorite(String trackId) {
    _db.toggleFavorite(trackId);
    _refreshFromDb();
    unawaited(_db.saveToDisk());
  }

  void upsertCustomTracks(List<TrackModel> models) {
    _db.upsertTrackModels(models);
    _refreshFromDb();
  }

  Future<void> applyTrackMetadataUpdate(TrackModel updatedTrack) async {
    _db.upsertTrackModels([updatedTrack]);
    await _db.saveToDisk();
    _refreshFromDb();
  }

  void notifyPlaybackRecorded(String trackId) {
    _db.recordPlayback(trackId);
    _refreshFromDb();
    unawaited(_db.saveToDisk());
  }

  PlaylistModel createPlaylist(String name, {String description = ''}) {
    final pl = _db.createPlaylist(name, description: description);
    _refreshFromDb();
    unawaited(_db.saveToDisk());
    return pl;
  }

  void renamePlaylist(
    String playlistId,
    String newName, {
    String? description,
  }) {
    _db.renamePlaylist(playlistId, newName, description: description);
    _refreshFromDb();
    unawaited(_db.saveToDisk());
  }

  void deletePlaylist(String playlistId) {
    _db.deletePlaylist(playlistId);
    _refreshFromDb();
    unawaited(_db.saveToDisk());
  }

  void addTrackToPlaylist(String playlistId, String trackId) {
    _db.addTrackToPlaylist(playlistId, trackId);
    _refreshFromDb();
    unawaited(_db.saveToDisk());
  }

  void removeTrackFromPlaylist(String playlistId, String trackId) {
    _db.removeTrackFromPlaylist(playlistId, trackId);
    _refreshFromDb();
    unawaited(_db.saveToDisk());
  }

  void reorderPlaylistTracks(String playlistId, int oldIndex, int newIndex) {
    _db.reorderPlaylistTracks(playlistId, oldIndex, newIndex);
    _refreshFromDb();
    unawaited(_db.saveToDisk());
  }

  void removeScanDirectory(String dirPath) {
    _db.removeScanDirectory(dirPath);
    _refreshFromDb();
    unawaited(_db.saveToDisk());
  }

  List<TrackModel> getPlaylistTracks(String playlistId) =>
      _db.resolvePlaylistTracks(playlistId);

  List<AlbumSummary> get albums {
    final query = state.searchQuery.trim().toLowerCase();
    final list = _db.buildAlbumSummaries();
    if (query.isEmpty) return list;
    return list
        .where(
          (a) =>
              a.title.toLowerCase().contains(query) ||
              a.artist.toLowerCase().contains(query),
        )
        .toList();
  }

  List<ArtistSummary> get artists {
    final query = state.searchQuery.trim().toLowerCase();
    final list = _db.buildArtistSummaries();
    if (query.isEmpty) return list;
    return list
        .where((a) => a.name.toLowerCase().contains(query))
        .toList();
  }

  List<GenreSummary> get genres {
    final query = state.searchQuery.trim().toLowerCase();
    final list = _db.buildGenreSummaries();
    if (query.isEmpty) return list;
    return list
        .where((g) => g.name.toLowerCase().contains(query))
        .toList();
  }

  List<FolderSummary> get folders {
    final query = state.searchQuery.trim().toLowerCase();
    final list = _db.buildFolderSummaries();
    if (query.isEmpty) return list;
    return list
        .where(
          (f) =>
              f.folderName.toLowerCase().contains(query) ||
              f.path.toLowerCase().contains(query),
        )
        .toList();
  }

  ListeningStatsSummary get statsSummary => _db.buildStatsSummary();

  void _refreshFromDb() {
    final allTracks = _db.allTracks;
    final realTracks = allTracks
        .where((t) => !t.filePath.startsWith('demo://'))
        .toList();
    final effectiveTracks = realTracks.isNotEmpty ? realTracks : allTracks;
    state = state.copyWith(
      tracks: effectiveTracks,
      playlists: _db.allPlaylists,
      scanDirectories: _db.scanDirectories,
    );
  }

  String? detectDefaultMusicDirectory() {
    try {
      if (Platform.isAndroid) {
        final candidates = <String>[
          if (AndroidPlatformBridge.cachedDefaultMusicDir != null)
            AndroidPlatformBridge.cachedDefaultMusicDir!,
          '/storage/emulated/0/Music',
          '/sdcard/Music',
          '/storage/emulated/0/Download',
        ];
        for (final dirPath in candidates) {
          final dir = Directory(dirPath);
          if (dir.existsSync() && _containsAudioFiles(dir)) {
            return dir.path;
          }
        }
        return AndroidPlatformBridge.cachedDefaultMusicDir ??
            '/storage/emulated/0/Music';
      }

      final roots = <Directory>[
        Directory.current,
        File(Platform.resolvedExecutable).parent,
      ];
      for (final root in roots) {
        var cursor = root.absolute;
        for (var depth = 0; depth < 7; depth++) {
          for (final sub in <List<String>>[
            const ['音乐', 'My_music'],
            const ['音乐'],
          ]) {
            final probe = Directory(p.normalize(p.joinAll([cursor.path, ...sub])));
            if (probe.existsSync()) {
              return probe.path;
            }
          }
          final parent = cursor.parent;
          if (parent.path == cursor.path) break;
          cursor = parent;
        }
      }
      final userHome =
          Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
      if (userHome != null && userHome.isNotEmpty) {
        final systemMusic = Directory(p.join(userHome, 'Music'));
        if (systemMusic.existsSync() && _containsAudioFiles(systemMusic)) {
          return systemMusic.path;
        }
      }
    } catch (_) {
      // Ignore filesystem errors in restricted environments
    }
    return null;
  }

  bool _containsAudioFiles(Directory dir) {
    try {
      return dir.listSync().whereType<File>().any((f) {
        final lower = f.path.toLowerCase();
        return lower.endsWith('.flac') ||
            lower.endsWith('.mp3') ||
            lower.endsWith('.wav') ||
            lower.endsWith('.m4a') ||
            lower.endsWith('.ogg') ||
            lower.endsWith('.aac');
      });
    } catch (_) {
      return false;
    }
  }

  /// Loads persisted local tracks/playlists/favorites and automatically scans
  /// the detected music directory on desktop when no real tracks are indexed yet.
  /// On Android, users explicitly select target folders so broad storage
  /// directories are never imported uninvited.
  Future<List<TrackModel>> bootstrapLibraryAndAutoScan() async {
    await _db.loadFromDisk();
    _refreshFromDb();

    if (Platform.isAndroid) {
      return state.tracks;
    }

    final hasReal = _db.allTracks.any((t) => !t.filePath.startsWith('demo://'));
    if (hasReal) {
      return state.tracks;
    }

    final detectedDir = detectDefaultMusicDirectory();
    if (detectedDir != null && isRustCoreInitialized) {
      await scanLocalDirectory(detectedDir);
    }
    return state.tracks;
  }

  Future<int> scanLocalDirectory(
    String dirPath, {
    String? artworkCacheDir,
    bool replaceExistingDirs = false,
  }) async {
    final trimmed = dirPath.trim();
    if (trimmed.isEmpty) {
      state = state.copyWith(lastScanError: '扫描路径不能为空');
      return 0;
    }
    if (Platform.isAndroid &&
        LibraryDatabase.isBlockedAndroidStorageRoot(trimmed)) {
      state = state.copyWith(lastScanError: '不能扫描手机存储根目录，请选择具体的音乐子文件夹');
      return 0;
    }
    if (Platform.isWindows &&
        LibraryDatabase.isBlockedWindowsDriveRoot(trimmed)) {
      state = state.copyWith(lastScanError: '不能直接扫描整个磁盘根目录，请选择具体的音乐文件夹');
      return 0;
    }
    final dir = Directory(trimmed);
    if (!dir.existsSync()) {
      state = state.copyWith(lastScanError: '目录不存在: $trimmed');
      return 0;
    }

    state = state.copyWith(
      isScanning: true,
      lastScanRootDir: trimmed,
      clearError: true,
    );

    try {
      final resolvedCacheDir =
          artworkCacheDir ?? LibraryDatabase.resolveDefaultArtworkCacheDir();

      final summary = await scanDirectory(
        rootDir: trimmed,
        artworkCacheDir: resolvedCacheDir,
      );

      if (replaceExistingDirs) {
        _db.setSingleScanDirectory(trimmed);
      } else {
        _db.addScanDirectory(trimmed);
      }
      final count = _db.replaceScannedTracksForDirectory(
        trimmed,
        summary.tracks,
      );
      _db.pruneTracksOutsideScanDirectories();
      await _db.saveToDisk();

      _refreshFromDb();
      state = state.copyWith(
        isScanning: false,
        lastScannedFilesChecked: summary.totalFilesChecked,
        lastScanElapsedMs: summary.elapsedMs.toInt(),
        lastScanRootDir: summary.rootDir,
      );
      return count;
    } catch (e) {
      state = state.copyWith(
        isScanning: false,
        lastScanError: 'Rust 扫描引擎异常: $e',
      );
      return 0;
    }
  }
}

final libraryProvider = NotifierProvider<LibraryNotifier, LibraryState>(
  LibraryNotifier.new,
);
