import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;

import 'track.dart';

enum LibraryBrowseTab {
  songs,
  albums,
  artists,
  genres,
  folders,
  favorites,
  recent;

  String get label => switch (this) {
    songs => '歌曲',
    albums => '专辑',
    artists => '歌手',
    genres => '流派',
    folders => '文件夹',
    favorites => '收藏',
    recent => '最近播放',
  };
}

enum TrackSortOption {
  artistAndAlbum,
  title,
  durationDesc,
  formatQuality;

  String get label => switch (this) {
    artistAndAlbum => '按歌手 / 专辑',
    title => '按曲目名称',
    durationDesc => '按时长降序',
    formatQuality => '按无损规格优先',
  };
}

@immutable
class AlbumSummary {
  const AlbumSummary({
    required this.id,
    required this.title,
    required this.artist,
    this.year,
    required this.tracks,
    required this.seedColorArgb,
    this.artworkCachePath,
  });

  final String id;
  final String title;
  final String artist;
  final int? year;
  final List<TrackModel> tracks;
  final int seedColorArgb;
  final String? artworkCachePath;

  int get trackCount => tracks.length;

  int get totalDurationMs =>
      tracks.fold<int>(0, (sum, item) => sum + item.durationMs);

  Color get seedColor => Color(seedColorArgb);
}

@immutable
class ArtistSummary {
  const ArtistSummary({
    required this.name,
    required this.tracks,
    required this.albumCount,
    required this.seedColorArgb,
  });

  final String name;
  final List<TrackModel> tracks;
  final int albumCount;
  final int seedColorArgb;

  int get trackCount => tracks.length;

  Color get seedColor => Color(seedColorArgb);

  static final RegExp _delimiterRegex = RegExp(
    r'\s*(?:/|&|;|、|\bfeat\.?|\bft\.?)\s*',
    caseSensitive: false,
  );

  /// Splits multi-artist credits (e.g. `ChiliChill乐团&洛天依Official`, `A / B`,
  /// `Artist feat. Guest`) into individual normalized artist names.
  static List<String> splitArtistNames(String rawArtist) {
    final trimmed = rawArtist.trim();
    if (trimmed.isEmpty) return const ['Unknown Artist'];
    final parts = trimmed
        .split(_delimiterRegex)
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    return parts.isEmpty ? <String>[trimmed] : parts;
  }
}

@immutable
class GenreSummary {
  const GenreSummary({
    required this.name,
    required this.tracks,
    required this.seedColorArgb,
  });

  final String name;
  final List<TrackModel> tracks;
  final int seedColorArgb;

  int get trackCount => tracks.length;

  Color get seedColor => Color(seedColorArgb);
}

@immutable
class FolderSummary {
  const FolderSummary({
    required this.path,
    required this.folderName,
    required this.tracks,
  });

  final String path;
  final String folderName;
  final List<TrackModel> tracks;

  int get trackCount => tracks.length;

  static String extractFolderName(String dirPath) {
    if (dirPath.isEmpty || dirPath == 'demo://library') {
      return '内置无损演示曲库 (Demo Library)';
    }
    final base = p.basename(dirPath);
    return base.isEmpty ? dirPath : base;
  }
}

@immutable
class PlaylistModel {
  const PlaylistModel({
    required this.id,
    required this.name,
    this.description = '',
    this.trackIds = const [],
    required this.createdAtMs,
    required this.updatedAtMs,
  });

  final String id;
  final String name;
  final String description;
  final List<String> trackIds;
  final int createdAtMs;
  final int updatedAtMs;

  PlaylistModel copyWith({
    String? name,
    String? description,
    List<String>? trackIds,
    int? updatedAtMs,
  }) {
    return PlaylistModel(
      id: id,
      name: name ?? this.name,
      description: description ?? this.description,
      trackIds: trackIds ?? this.trackIds,
      createdAtMs: createdAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'trackIds': trackIds,
    'createdAtMs': createdAtMs,
    'updatedAtMs': updatedAtMs,
  };

  factory PlaylistModel.fromJson(Map<String, dynamic> json) {
    return PlaylistModel(
      id: json['id'] as String,
      name: json['name'] as String? ?? '未命名歌单',
      description: json['description'] as String? ?? '',
      trackIds:
          (json['trackIds'] as List<dynamic>? ?? const [])
              .whereType<String>()
              .toList(),
      createdAtMs: (json['createdAtMs'] as num?)?.toInt() ?? 0,
      updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}

@immutable
class ListeningStatsSummary {
  const ListeningStatsSummary({
    required this.totalTracks,
    required this.losslessTracks,
    required this.totalPlays,
    required this.totalListeningDurationMs,
    required this.topTracks,
    required this.topArtists,
    required this.topAlbums,
  });

  final int totalTracks;
  final int losslessTracks;
  final int totalPlays;
  final int totalListeningDurationMs;
  final List<TrackModel> topTracks;
  final List<({String artist, int playCount, int trackCount})> topArtists;
  final List<({String album, String artist, int playCount})> topAlbums;

  double get losslessRatio =>
      totalTracks <= 0 ? 0.0 : (losslessTracks / totalTracks).clamp(0.0, 1.0);

  String get formattedListeningDuration {
    final totalSeconds = totalListeningDurationMs ~/ 1000;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    if (hours > 0) {
      return '$hours 小时 $minutes 分';
    }
    return '$minutes 分 $seconds 秒';
  }
}
