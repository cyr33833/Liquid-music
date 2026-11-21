import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_player/database/library_database.dart';
import 'package:liquid_player/providers/library_provider.dart';
import 'package:liquid_player/providers/playback_provider.dart';
import 'package:liquid_player/providers/theme_provider.dart';
import 'package:path/path.dart' as p;
import 'package:rust_core/rust_core.dart';

void main() {
  setUpAll(() async {
    await initRustCore();
  });

  group('Phase 2: Rust Lofty Scanner Engine, LibraryDatabase & Playback Loop', () {
    test(
      'Scans local audio directory via Rust lofty, extracts tags/lyrics/seedColor, and persists to LibraryDatabase',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'liquid_phase2_scan_',
        );
        addTearDown(() async {
          if (tempDir.existsSync()) {
            await tempDir.delete(recursive: true);
          }
        });

        final track1Path = p.join(tempDir.path, 'Pink Floyd - Time.wav');
        final track1Lrc = p.join(tempDir.path, 'Pink Floyd - Time.lrc');
        final track2Path = p.join(tempDir.path, 'Daft Punk - Giorgio.wav');

        expect(
          generateTestWavFile(filePath: track1Path, durationMs: 800),
          isTrue,
        );
        expect(
          generateTestWavFile(filePath: track2Path, durationMs: 1000),
          isTrue,
        );
        await File(track1Lrc).writeAsString(
          '[00:00.10] Ticking away the moments\n[00:00.10] 滴答流逝的时光\n',
        );

        final dbDir = p.join(tempDir.path, 'db');
        final container = ProviderContainer(
          overrides: [
            libraryDatabaseProvider.overrideWithValue(
              LibraryDatabase(storageDirPath: dbDir),
            ),
          ],
        );
        addTearDown(container.dispose);

        final count = await container
            .read(libraryProvider.notifier)
            .scanLocalDirectory(
              tempDir.path,
              artworkCacheDir: p.join(tempDir.path, 'art_cache'),
            );

        expect(count, 2);
        final libState = container.read(libraryProvider);
        expect(libState.tracks.length, 2);
        expect(libState.losslessCount, 2);

        final pinkFloyd = libState.tracks.firstWhere(
          (t) => t.artist == 'Pink Floyd',
        );
        expect(pinkFloyd.title, 'Time');
        expect(pinkFloyd.format, 'WAV');
        expect(pinkFloyd.sampleRate, 44100);
        expect(pinkFloyd.embeddedLyrics, contains('滴答流逝的时光'));

        // Verify persistence reload from disk
        final reloadedDb = LibraryDatabase(storageDirPath: dbDir);
        await reloadedDb.loadFromDisk();
        expect(reloadedDb.allTracks.length, 2);
      },
    );

    test(
      'PlaybackController plays scanned track through Rust engine and updates global HCT theme seedColor',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'liquid_phase2_play_',
        );
        addTearDown(() async {
          if (tempDir.existsSync()) {
            await tempDir.delete(recursive: true);
          }
        });

        final wavPath = p.join(tempDir.path, 'Utada Hikaru - First Love.wav');
        expect(
          generateTestWavFile(filePath: wavPath, durationMs: 1200),
          isTrue,
        );

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await container
            .read(libraryProvider.notifier)
            .scanLocalDirectory(tempDir.path);
        final scannedTracks = container.read(libraryProvider).tracks;
        expect(scannedTracks, isNotEmpty);

        final track = scannedTracks.first;
        final playbackNotifier = container.read(playbackProvider.notifier);

        await playbackNotifier.playTrack(
          track,
          newQueue: scannedTracks,
          enablePolling: false,
        );

        final playState = container.read(playbackProvider);
        expect(playState.isPlaying, isTrue);
        expect(playState.currentTrack?.id, track.id);
        expect(playState.backendName, contains('Rust Symphonia'));

        // Verify that the global UI theme seed color updated to the track's seed color
        expect(
          container.read(appUiProvider).seedColor,
          track.seedColor,
        );

        // Seek and pause verification
        await playbackNotifier.seekTo(500);
        expect(
          container.read(playbackProvider).positionMs,
          greaterThanOrEqualTo(480),
        );

        await playbackNotifier.togglePlayPause(enablePolling: false);
        expect(container.read(playbackProvider).isPlaying, isFalse);
      },
    );

    test(
      'Scans real local FLAC files from sibling music folder when available on host',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final siblingDir = container
            .read(libraryProvider.notifier)
            .detectDefaultMusicDirectory();
        if (siblingDir == null) {
          return;
        }

        final count = await container
            .read(libraryProvider.notifier)
            .scanLocalDirectory(siblingDir);
        expect(count, greaterThan(0));

        final tracks = container.read(libraryProvider).tracks;
        final flacTracks = tracks.where((t) => t.format == 'FLAC').toList();
        expect(flacTracks, isNotEmpty);
        expect(flacTracks.first.durationMs, greaterThan(0));
      },
    );
  });
}
