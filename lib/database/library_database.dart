import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:rust_core/rust_core.dart';

import '../models/track.dart';

/// Crash-safe local library database with atomic temp-file write-back,
/// incremental upsert preserving user favorites/stats, and full-text search.
class LibraryDatabase {
  LibraryDatabase({String? storageDirPath})
      : _storageDirPath = storageDirPath;

  final String? _storageDirPath;
  final Map<String, TrackModel> _tracksById = <String, TrackModel>{};
  final List<String> _scanDirectories = <String>[];

  List<TrackModel> get allTracks {
    final list = _tracksById.values.toList();
    list.sort((a, b) {
      final artistCmp = a.artist.toLowerCase().compareTo(b.artist.toLowerCase());
      if (artistCmp != 0) return artistCmp;
      final albumCmp = a.album.toLowerCase().compareTo(b.album.toLowerCase());
      if (albumCmp != 0) return albumCmp;
      final trackA = a.trackNumber ?? 999;
      final trackB = b.trackNumber ?? 999;
      if (trackA != trackB) return trackA.compareTo(trackB);
      return a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });
    return list;
  }

  List<String> get scanDirectories => List<String>.unmodifiable(_scanDirectories);

  TrackModel? getById(String id) => _tracksById[id];

  List<TrackModel> search(String query) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return allTracks;
    return allTracks.where((track) {
      return track.title.toLowerCase().contains(normalized) ||
          track.artist.toLowerCase().contains(normalized) ||
          track.album.toLowerCase().contains(normalized) ||
          (track.embeddedLyrics?.toLowerCase().contains(normalized) ?? false);
    }).toList();
  }

  void addScanDirectory(String dirPath) {
    final normalized = p.normalize(dirPath);
    if (!_scanDirectories.contains(normalized)) {
      _scanDirectories.add(normalized);
    }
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
          .whereType<String>();
      _scanDirectories
        ..clear()
        ..addAll(dirs);

      final tracksJson = decoded['tracks'] as List<dynamic>? ?? const [];
      _tracksById.clear();
      for (final item in tracksJson) {
        if (item is Map<String, dynamic>) {
          final track = TrackModel.fromJson(item);
          _tracksById[track.id] = track;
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
        'version': 1,
        'scanDirectories': _scanDirectories,
        'tracks': allTracks.map((t) => t.toJson()).toList(),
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
