import 'package:flutter/widgets.dart';
import 'package:rust_core/rust_core.dart';

@immutable
class TrackModel {
  const TrackModel({
    required this.id,
    required this.filePath,
    required this.parentDir,
    required this.fileName,
    required this.fileSize,
    required this.modifiedMs,
    required this.title,
    required this.artist,
    required this.album,
    this.albumArtist,
    this.genre,
    this.trackNumber,
    this.discNumber,
    this.year,
    required this.durationMs,
    required this.format,
    this.sampleRate,
    this.bitDepth,
    this.bitrateKbps,
    this.channels,
    this.embeddedLyrics,
    this.artworkCachePath,
    required this.seedColorArgb,
    this.isFavorite = false,
    this.playCount = 0,
    this.lastPlayedMs,
  });

  final String id;
  final String filePath;
  final String parentDir;
  final String fileName;
  final int fileSize;
  final int modifiedMs;
  final String title;
  final String artist;
  final String album;
  final String? albumArtist;
  final String? genre;
  final int? trackNumber;
  final int? discNumber;
  final int? year;
  final int durationMs;
  final String format;
  final int? sampleRate;
  final int? bitDepth;
  final int? bitrateKbps;
  final int? channels;
  final String? embeddedLyrics;
  final String? artworkCachePath;
  final int seedColorArgb;
  final bool isFavorite;
  final int playCount;
  final int? lastPlayedMs;

  Color get seedColor => Color(seedColorArgb);

  bool get isLossless =>
      format == 'FLAC' || format == 'WAV' || format == 'ALAC';

  String get formatBadge {
    final parts = <String>[format];
    if (bitDepth != null && sampleRate != null && sampleRate! > 0) {
      final khz = (sampleRate! / 1000.0)
          .toStringAsFixed(sampleRate! % 1000 == 0 ? 0 : 1);
      parts.add('${bitDepth!}-bit / $khz kHz');
    } else if (sampleRate != null && sampleRate! > 0) {
      final khz = (sampleRate! / 1000.0)
          .toStringAsFixed(sampleRate! % 1000 == 0 ? 0 : 1);
      parts.add('$khz kHz');
    } else if (bitrateKbps != null && bitrateKbps! > 0) {
      parts.add('${bitrateKbps!} kbps');
    }
    return parts.join(' · ');
  }

  String get formattedDuration => formatMilliseconds(durationMs);

  static String formatMilliseconds(int ms) {
    if (ms <= 0) return '00:00';
    final totalSeconds = ms ~/ 1000;
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }

  factory TrackModel.fromScanned(
    ScannedTrack scanned, {
    bool isFavorite = false,
    int playCount = 0,
    int? lastPlayedMs,
  }) {
    return TrackModel(
      id: scanned.id,
      filePath: scanned.filePath,
      parentDir: scanned.parentDir,
      fileName: scanned.fileName,
      fileSize: scanned.fileSize.toInt(),
      modifiedMs: scanned.modifiedMs.toInt(),
      title: scanned.title,
      artist: scanned.artist,
      album: scanned.album,
      albumArtist: scanned.albumArtist,
      genre: scanned.genre,
      trackNumber: scanned.trackNumber,
      discNumber: scanned.discNumber,
      year: scanned.year,
      durationMs: scanned.durationMs.toInt(),
      format: scanned.format,
      sampleRate: scanned.sampleRate,
      bitDepth: scanned.bitDepth,
      bitrateKbps: scanned.bitrateKbps,
      channels: scanned.channels,
      embeddedLyrics: scanned.embeddedLyrics,
      artworkCachePath: scanned.artworkCachePath,
      seedColorArgb: scanned.seedColorArgb,
      isFavorite: isFavorite,
      playCount: playCount,
      lastPlayedMs: lastPlayedMs,
    );
  }

  TrackModel copyWith({
    String? title,
    String? artist,
    String? album,
    String? albumArtist,
    String? genre,
    int? trackNumber,
    int? discNumber,
    int? year,
    int? durationMs,
    String? embeddedLyrics,
    String? artworkCachePath,
    int? seedColorArgb,
    bool? isFavorite,
    int? playCount,
    int? lastPlayedMs,
  }) {
    return TrackModel(
      id: id,
      filePath: filePath,
      parentDir: parentDir,
      fileName: fileName,
      fileSize: fileSize,
      modifiedMs: modifiedMs,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      albumArtist: albumArtist ?? this.albumArtist,
      genre: genre ?? this.genre,
      trackNumber: trackNumber ?? this.trackNumber,
      discNumber: discNumber ?? this.discNumber,
      year: year ?? this.year,
      durationMs: durationMs ?? this.durationMs,
      format: format,
      sampleRate: sampleRate,
      bitDepth: bitDepth,
      bitrateKbps: bitrateKbps,
      channels: channels,
      embeddedLyrics: embeddedLyrics ?? this.embeddedLyrics,
      artworkCachePath: artworkCachePath ?? this.artworkCachePath,
      seedColorArgb: seedColorArgb ?? this.seedColorArgb,
      isFavorite: isFavorite ?? this.isFavorite,
      playCount: playCount ?? this.playCount,
      lastPlayedMs: lastPlayedMs ?? this.lastPlayedMs,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'filePath': filePath,
    'parentDir': parentDir,
    'fileName': fileName,
    'fileSize': fileSize,
    'modifiedMs': modifiedMs,
    'title': title,
    'artist': artist,
    'album': album,
    'albumArtist': albumArtist,
    'genre': genre,
    'trackNumber': trackNumber,
    'discNumber': discNumber,
    'year': year,
    'durationMs': durationMs,
    'format': format,
    'sampleRate': sampleRate,
    'bitDepth': bitDepth,
    'bitrateKbps': bitrateKbps,
    'channels': channels,
    'embeddedLyrics': embeddedLyrics,
    'artworkCachePath': artworkCachePath,
    'seedColorArgb': seedColorArgb,
    'isFavorite': isFavorite,
    'playCount': playCount,
    'lastPlayedMs': lastPlayedMs,
  };

  factory TrackModel.fromJson(Map<String, dynamic> json) {
    return TrackModel(
      id: json['id'] as String,
      filePath: json['filePath'] as String,
      parentDir: json['parentDir'] as String? ?? '',
      fileName: json['fileName'] as String? ?? '',
      fileSize: (json['fileSize'] as num?)?.toInt() ?? 0,
      modifiedMs: (json['modifiedMs'] as num?)?.toInt() ?? 0,
      title: json['title'] as String? ?? 'Unknown',
      artist: json['artist'] as String? ?? 'Unknown Artist',
      album: json['album'] as String? ?? 'Unknown Album',
      albumArtist: json['albumArtist'] as String?,
      genre: json['genre'] as String?,
      trackNumber: (json['trackNumber'] as num?)?.toInt(),
      discNumber: (json['discNumber'] as num?)?.toInt(),
      year: (json['year'] as num?)?.toInt(),
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      format: json['format'] as String? ?? 'AUDIO',
      sampleRate: (json['sampleRate'] as num?)?.toInt(),
      bitDepth: (json['bitDepth'] as num?)?.toInt(),
      bitrateKbps: (json['bitrateKbps'] as num?)?.toInt(),
      channels: (json['channels'] as num?)?.toInt(),
      embeddedLyrics: json['embeddedLyrics'] as String?,
      artworkCachePath: json['artworkCachePath'] as String?,
      seedColorArgb: (json['seedColorArgb'] as num?)?.toInt() ?? 0xFF0A84FF,
      isFavorite: json['isFavorite'] as bool? ?? false,
      playCount: (json['playCount'] as num?)?.toInt() ?? 0,
      lastPlayedMs: (json['lastPlayedMs'] as num?)?.toInt(),
    );
  }
}
