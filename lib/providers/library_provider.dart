import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:rust_core/rust_core.dart';

import '../database/library_database.dart';
import '../models/track.dart';
import 'theme_provider.dart';

@immutable
class LibraryState {
  const LibraryState({
    this.tracks = const [],
    this.scanDirectories = const [],
    this.searchQuery = '',
    this.isScanning = false,
    this.lastScannedFilesChecked = 0,
    this.lastScanElapsedMs = 0,
    this.lastScanRootDir,
    this.lastScanError,
  });

  final List<TrackModel> tracks;
  final List<String> scanDirectories;
  final String searchQuery;
  final bool isScanning;
  final int lastScannedFilesChecked;
  final int lastScanElapsedMs;
  final String? lastScanRootDir;
  final String? lastScanError;

  List<TrackModel> get filteredTracks {
    final q = searchQuery.trim().toLowerCase();
    if (q.isEmpty) return tracks;
    return tracks.where((t) {
      return t.title.toLowerCase().contains(q) ||
          t.artist.toLowerCase().contains(q) ||
          t.album.toLowerCase().contains(q) ||
          t.format.toLowerCase().contains(q);
    }).toList();
  }

  int get losslessCount => tracks.where((t) => t.isLossless).length;

  LibraryState copyWith({
    List<TrackModel>? tracks,
    List<String>? scanDirectories,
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
      scanDirectories: scanDirectories ?? this.scanDirectories,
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
    final demoModels = _buildInitialDemoTracks();
    _db.upsertTrackModels(demoModels);
    return LibraryState(
      tracks: _db.allTracks,
      scanDirectories: _db.scanDirectories,
    );
  }

  List<TrackModel> _buildInitialDemoTracks() {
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
          trackNumber: i + 1,
          year: 2022,
          durationMs: 256000,
          format: 'FLAC',
          sampleRate: 96000,
          bitDepth: 24,
          bitrateKbps: 2850,
          channels: 2,
          embeddedLyrics: '${d.originalLyric}\n${d.translatedLyric}',
          seedColorArgb: d.seedColor.toARGB32(),
        ),
      );
    }
    return list;
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void toggleFavorite(String trackId) {
    _db.toggleFavorite(trackId);
    state = state.copyWith(tracks: _db.allTracks);
  }

  /// Resolves a default local music directory relative to the workspace if one
  /// exists on disk (e.g., `../音乐/My_music` or `../音乐`), without hardcoding
  /// any user account path.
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

  /// Scans [dirPath] using the Rust `lofty` scanner engine (`scanDirectory`),
  /// extracts metadata, embedded lyrics, cover art thumbnails, and dominant
  /// HCT seed colors, and upserts them into [LibraryDatabase].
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
      // Once real physical files are scanned, prioritize real files in the list
      final realTracks = allTracks
          .where((t) => !t.filePath.startsWith('demo://'))
          .toList();
      final effectiveTracks = realTracks.isNotEmpty ? realTracks : allTracks;

      state = state.copyWith(
        isScanning: false,
        tracks: effectiveTracks,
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
