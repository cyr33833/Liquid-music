import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:rust_core/rust_core.dart';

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
  return LibraryDatabase();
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
[00:00.00]Ticking away the moments that make up a dull day
[00:00.00]滴答流逝的瞬间拼凑出平淡无奇的一天
[00:08.50]Fritter and waste the hours in an offhand way
[00:08.50]漫不经心地虚度着大好时光
[00:17.20]Kicking around on a piece of ground in your home town
[00:17.20]在家乡的一隅之地徘徊游荡
[02:38.10]Ticking away the moments that make up a dull day
[02:38.10]滴答流逝的瞬间拼凑出平淡无奇的一天''',
      '''[ti:First Love]
[ar:宇多田ヒカル]
[00:00.00]最後のキスはタバコのflavorがした
[00:00.00]最后的吻带着香烟的味道
[00:10.00]ニガくてせつない香り
[00:10.00]苦涩而令人心碎的芬芳
[02:16.40]You are always gonna be my love
[02:16.40]你将永远是我的挚爱''',
      '''[ti:Hotel California]
[ar:Eagles]
[00:00.00]On a dark desert highway, cool wind in my hair
[00:00.00]在漆黑的荒漠公路上，凉风吹拂我的发梢
[00:12.00]Warm smell of colitas, rising up through the air
[00:12.00]空气中弥漫着温暖的草木香气
[04:25.00]Welcome to the Hotel California
[04:25.00]欢迎来到加州旅馆''',
      '''[ti:Give Life Back to Music]
[ar:Daft Punk]
[00:00.00]Let the music in tonight
[00:00.00]今夜让音乐流淌进心扉
[00:10.00]Just turn on the music
[00:10.00]只需奏响那段旋律
[01:18.50]Give life back to music
[01:18.50]让音乐重获生命''',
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
  }

  void upsertCustomTracks(List<TrackModel> models) {
    _db.upsertTrackModels(models);
    _refreshFromDb();
  }

  void notifyPlaybackRecorded(String trackId) {
    _db.recordPlayback(trackId);
    _refreshFromDb();
  }

  PlaylistModel createPlaylist(String name, {String description = ''}) {
    final pl = _db.createPlaylist(name, description: description);
    _refreshFromDb();
    return pl;
  }

  void deletePlaylist(String playlistId) {
    _db.deletePlaylist(playlistId);
    _refreshFromDb();
  }

  void addTrackToPlaylist(String playlistId, String trackId) {
    _db.addTrackToPlaylist(playlistId, trackId);
    _refreshFromDb();
  }

  void removeTrackFromPlaylist(String playlistId, String trackId) {
    _db.removeTrackFromPlaylist(playlistId, trackId);
    _refreshFromDb();
  }

  void reorderPlaylistTracks(String playlistId, int oldIndex, int newIndex) {
    _db.reorderPlaylistTracks(playlistId, oldIndex, newIndex);
    _refreshFromDb();
  }

  List<TrackModel> getPlaylistTracks(String playlistId) =>
      _db.resolvePlaylistTracks(playlistId);

  List<AlbumSummary> get albums => _db.buildAlbumSummaries();

  List<ArtistSummary> get artists => _db.buildArtistSummaries();

  List<GenreSummary> get genres => _db.buildGenreSummaries();

  List<FolderSummary> get folders => _db.buildFolderSummaries();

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
      final current = Directory.current;
      final candidates = [
        p.normalize(p.join(current.path, '..', '音乐', 'My_music')),
        p.normalize(p.join(current.path, '..', '音乐')),
      ];
      for (final candidate in candidates) {
        if (Directory(candidate).existsSync()) {
          return candidate;
        }
      }
    } catch (_) {
      // Ignore filesystem errors in restricted environments
    }
    return null;
  }

  Future<int> scanLocalDirectory(
    String dirPath, {
    String? artworkCacheDir,
  }) async {
    final trimmed = dirPath.trim();
    if (trimmed.isEmpty) {
      state = state.copyWith(lastScanError: '扫描路径不能为空');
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
          artworkCacheDir ??
          p.join(Directory.systemTemp.path, 'liquid_player_art_cache');

      final summary = await scanDirectory(
        rootDir: trimmed,
        artworkCacheDir: resolvedCacheDir,
      );

      _db.addScanDirectory(trimmed);
      final count = _db.upsertScannedTracks(summary.tracks);
      await _db.saveToDisk();

      final allTracks = _db.allTracks;
      final realTracks = allTracks
          .where((t) => !t.filePath.startsWith('demo://'))
          .toList();
      final effectiveTracks = realTracks.isNotEmpty ? realTracks : allTracks;

      state = state.copyWith(
        isScanning: false,
        tracks: effectiveTracks,
        playlists: _db.allPlaylists,
        scanDirectories: _db.scanDirectories,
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
