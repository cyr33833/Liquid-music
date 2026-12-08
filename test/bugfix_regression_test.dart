import 'dart:io';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart' hide RepeatMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_player/core/app_version.dart';
import 'package:liquid_player/core/audio/audio_engine.dart';
import 'package:liquid_player/database/library_database.dart';
import 'package:liquid_player/database/playback_state_store.dart';
import 'package:liquid_player/database/ui_settings_store.dart';
import 'package:liquid_player/main.dart';
import 'package:liquid_player/models/track.dart';
import 'package:liquid_player/providers/library_provider.dart';
import 'package:liquid_player/providers/playback_provider.dart';
import 'package:liquid_player/providers/theme_provider.dart';
import 'package:liquid_player/ui/ui.dart';
import 'package:liquid_player/views/candidate_lookup_sheet.dart';
import 'package:liquid_player/views/fullscreen_lyrics_page.dart';
import 'package:liquid_player/views/library_page.dart';
import 'package:liquid_player/views/now_playing_modal.dart';
import 'package:liquid_player/views/playlists_queue_page.dart';
import 'package:liquid_player/views/settings_page.dart';
import 'package:liquid_player/views/stats_page.dart';
import 'package:path/path.dart' as p;
import 'package:rust_core/rust_core.dart';

TrackModel _sampleTrack(int idx, String filePath) {
  return TrackModel(
    id: 'reg_$idx',
    filePath: filePath,
    parentDir: Directory(filePath).parent.path,
    fileName: 'Track $idx.flac',
    fileSize: 2048000,
    modifiedMs: 1000,
    title: 'Sample Track $idx',
    artist: 'Artist ${idx % 2}',
    album: 'Album ${idx % 2}',
    genre: 'Electronic',
    trackNumber: idx + 1,
    year: 2024,
    durationMs: 210000,
    format: 'FLAC',
    sampleRate: 96000,
    bitDepth: 24,
    bitrateKbps: 2800,
    channels: 2,
    embeddedLyrics: '[00:01.00]Hello\n[00:01.00]你好',
    seedColorArgb: 0xFF0A84FF,
  );
}

void main() {
  group('Bugfix Regression: Multi-Page Navigation & Zero Overflow UI', () {
    testWidgets(
      'Sidebar switches cleanly between all 4 destinations without stacking showcase slabs',
      (tester) async {
        tester.view.physicalSize = const Size(1240, 820);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const LiquidPlayerApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(LibraryPage), findsOneWidget);
        expect(find.byType(PlaylistsAndQueuePage), findsNothing);
        expect(find.textContaining('玻璃实验室'), findsNothing);

        await tester.tap(find.text('队列与歌单'));
        await tester.pumpAndSettle();
        expect(find.byType(PlaylistsAndQueuePage), findsOneWidget);
        expect(find.byType(LibraryPage), findsNothing);

        await tester.tap(find.text('听歌统计'));
        await tester.pumpAndSettle();
        expect(find.byType(ListeningStatsPage), findsOneWidget);

        await tester.tap(find.text('设置'));
        await tester.pumpAndSettle();
        expect(find.byType(SettingsPage), findsOneWidget);

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Library Album drill-down opens album tracks and returns cleanly via Back button',
      (tester) async {
        tester.view.physicalSize = const Size(1240, 820);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const LiquidPlayerApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Switch browse tab to Albums
        await tester.tap(find.text('专辑'));
        await tester.pumpAndSettle();
        expect(find.text('The Dark Side of the Moon'), findsOneWidget);

        // Tap album card to drill down
        await tester.tap(find.text('The Dark Side of the Moon'));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('drilldown_back_btn')), findsOneWidget);

        // Return via Back button
        await tester.tap(find.byKey(const ValueKey('drilldown_back_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('drilldown_back_btn')), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'NowPlayingModal and CandidateLookupPanel render with zero RenderFlex overflow at desktop & narrow widths',
      (tester) async {
        final track = _sampleTrack(1, 'demo://reg_1.flac');

        for (final viewport in const [Size(1240, 820), Size(430, 800)]) {
          tester.view.physicalSize = viewport;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(
            const ProviderScope(
              child: LiquidPlayerApp(),
            ),
          );
          await tester.pumpAndSettle();

          // Open NowPlayingModal via FloatingMiniPlayer
          await tester.tap(find.byType(FloatingMiniPlayer));
          await tester.pumpAndSettle();
          expect(find.byType(NowPlayingModal), findsOneWidget);
          final modalWidget = tester.widget<NowPlayingModal>(
            find.byType(NowPlayingModal),
          );
          expect(modalWidget.isFullScreen, isTrue);
          expect(tester.takeException(), isNull);

          if (viewport.width < 700) {
            // Open Apple Music-style FullScreenLyricsPage via Lyrics menu button
            await tester.tap(
              find.byKey(const ValueKey('open_fullscreen_lyrics_btn')),
            );
            await tester.pumpAndSettle();
            expect(find.byType(FullScreenLyricsPage), findsOneWidget);
            expect(find.textContaining('[0'), findsNothing);
            expect(tester.takeException(), isNull);

            await tester.tap(
              find.byKey(const ValueKey('lyrics_screen_close_btn')),
            );
            await tester.pumpAndSettle();
            expect(find.byType(FullScreenLyricsPage), findsNothing);
          }

          // Dismiss modal
          await tester.tap(find.byKey(const ValueKey('now_playing_close_btn')));
          await tester.pumpAndSettle();

          // Open CandidateLookupPanel inside DialogRoute directly
          final ctx = tester.element(find.byType(LibraryPage));
          unawaitedNow(ctx, track);
          await tester.pumpAndSettle();
          expect(find.byType(CandidateLookupPanel), findsOneWidget);
          expect(tester.takeException(), isNull);

          await tester.tap(find.byKey(const ValueKey('close_candidate_sheet_btn')));
          await tester.pump(const Duration(seconds: 2));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      },
    );
  });

  group('Bugfix Regression: Playback Sleep Timer, Shuffle, Crossfade & Database Maintenance', () {
    testWidgets(
      'Sleep timer counts down every second and clears/pauses cleanly on expiry or cancel',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final notifier = container.read(playbackProvider.notifier);
        notifier.setSleepTimerMinutes(1);

        expect(container.read(playbackProvider).sleepTimerRemainingSeconds, 60);

        await tester.pump(const Duration(seconds: 5));
        expect(container.read(playbackProvider).sleepTimerRemainingSeconds, 55);

        await tester.pump(const Duration(seconds: 56));
        expect(container.read(playbackProvider).sleepTimerRemainingSeconds, isNull);
        expect(container.read(playbackProvider).isPlaying, isFalse);

        // Cancel test
        notifier.setSleepTimerMinutes(15, stopAfterCurrent: true);
        expect(container.read(playbackProvider).sleepTimerRemainingSeconds, 900);
        expect(container.read(playbackProvider).sleepStopAfterCurrentTrack, isTrue);

        notifier.cancelSleepTimer();
        expect(container.read(playbackProvider).sleepTimerRemainingSeconds, isNull);
        expect(container.read(playbackProvider).sleepStopAfterCurrentTrack, isFalse);
      },
    );

    test('Shuffle mode selects a different track from queue and crossfade updates state', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final libTracks = container.read(libraryProvider).tracks;
      expect(libTracks.length, greaterThanOrEqualTo(4));

      final playback = container.read(playbackProvider.notifier);
      playback.syncQueueFromLibrary(libTracks);
      playback.toggleShuffle();
      playback.setCrossfadeSeconds(4);

      expect(container.read(playbackProvider).isShuffle, isTrue);
      expect(container.read(playbackProvider).crossfadeSeconds, 4);

      final initialId = container.read(playbackProvider).currentTrack?.id;
      await playback.playNext();
      final nextId = container.read(playbackProvider).currentTrack?.id;
      expect(nextId, isNotNull);
      expect(nextId, isNot(initialId));
    });

    test('LibraryDatabase supports playlist rename, directory removal, and prunes stale files', () async {
      final tempDir = await Directory.systemTemp.createTemp('liquid_reg_db_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });

      final aliveFile = File('${tempDir.path}/alive.flac')..writeAsStringSync('fLaC');
      final missingPath = '${tempDir.path}/deleted.flac';

      final db = LibraryDatabase(storageDirPath: tempDir.path);
      db.addScanDirectory(tempDir.path);
      db.upsertTrackModels([
        _sampleTrack(1, aliveFile.path),
        _sampleTrack(2, missingPath),
        _sampleTrack(3, 'demo://track_0.flac'),
      ]);

      final pl = db.createPlaylist('旧歌单名称');
      db.renamePlaylist(pl.id, '深夜无损精选', description: '已重命名');
      expect(db.allPlaylists.single.name, '深夜无损精选');
      expect(db.allPlaylists.single.description, '已重命名');

      await db.saveToDisk();

      final reloaded = LibraryDatabase(storageDirPath: tempDir.path);
      await reloaded.loadFromDisk();

      // Alive real track & demo track preserved; missing non-demo file pruned
      expect(reloaded.getById('reg_1'), isNotNull);
      expect(reloaded.getById('reg_2'), isNull);
      expect(reloaded.getById('reg_3'), isNotNull);
      expect(reloaded.allPlaylists.single.name, '深夜无损精选');

      reloaded.removeScanDirectory(tempDir.path);
      expect(reloaded.scanDirectories, isEmpty);
    });

    test('Directory scan isolation blocks storage roots, avoids prefix collisions, and prunes removed directories', () {
      expect(LibraryDatabase.isBlockedAndroidStorageRoot('/storage/emulated/0'), isTrue);
      expect(LibraryDatabase.isBlockedAndroidStorageRoot('/storage/emulated/0/'), isTrue);
      expect(LibraryDatabase.isBlockedAndroidStorageRoot('/sdcard'), isTrue);
      expect(LibraryDatabase.isBlockedAndroidStorageRoot('/storage/self/primary'), isTrue);
      expect(
        LibraryDatabase.isBlockedAndroidStorageRoot('/storage/emulated/0/Music/Lossless'),
        isFalse,
      );
      expect(LibraryDatabase.isBlockedWindowsDriveRoot(r'C:\'), isTrue);
      expect(LibraryDatabase.isBlockedWindowsDriveRoot('D:/'), isTrue);
      expect(
        LibraryDatabase.isBlockedWindowsDriveRoot(r'D:\Music\Lossless'),
        isFalse,
      );

      expect(
        LibraryDatabase.isPathWithinDirectory(
          '/storage/emulated/0/Music/Lossless/Album/track.flac',
          '/storage/emulated/0/Music/Lossless',
        ),
        isTrue,
      );
      expect(
        LibraryDatabase.isPathWithinDirectory(
          '/storage/emulated/0/Music2/track.flac',
          '/storage/emulated/0/Music',
        ),
        isFalse,
      );

      final db = LibraryDatabase();
      const dirA = '/storage/emulated/0/Music/FolderA';
      const dirB = '/storage/emulated/0/Music/FolderB';

      ScannedTrack fakeScanned(String id, String filePath) {
        final parent = filePath.substring(0, filePath.lastIndexOf('/'));
        return ScannedTrack(
          id: id,
          filePath: filePath,
          parentDir: parent,
          fileName: '$id.flac',
          fileSize: BigInt.from(1024),
          modifiedMs: BigInt.from(1000),
          title: id,
          artist: 'Artist',
          album: 'Album',
          durationMs: BigInt.from(180000),
          format: 'FLAC',
          seedColorArgb: 0xFF0A84FF,
        );
      }

      db.addScanDirectory(dirA);
      final countA = db.replaceScannedTracksForDirectory(dirA, [
        fakeScanned('t_a1', '$dirA/song1.flac'),
        fakeScanned('t_leak', '$dirB/leaked.flac'),
      ]);
      expect(countA, 1);
      expect(db.getById('t_a1'), isNotNull);
      expect(db.getById('t_leak'), isNull);

      db.addScanDirectory(dirB);
      db.replaceScannedTracksForDirectory(dirB, [
        fakeScanned('t_b1', '$dirB/song2.flac'),
      ]);
      expect(db.allTracks.length, 2);

      // Removing dirA also prunes tracks inside dirA
      db.removeScanDirectory(dirA);
      expect(db.getById('t_a1'), isNull);
      expect(db.getById('t_b1'), isNotNull);

      // Switching to a single directory replaces previous directory scope completely
      db.setSingleScanDirectory(dirA);
      expect(db.scanDirectories, equals([p.normalize(dirA)]));
      expect(db.getById('t_b1'), isNull);
    });
    testWidgets(
      'TrackArtworkBox hides vertical equalizer overlay, Settings removes OLED Pure Black, and version matches pubspec.yaml',
      (tester) async {
        tester.view.physicalSize = const Size(1000, 820);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          const Directionality(
            textDirection: TextDirection.ltr,
            child: TrackArtworkBox(
              seedColor: Color(0xFF0A84FF),
              size: 72,
              isActive: true,
            ),
          ),
        );
        final glyphFinder = find.byType(GlyphIcon);
        expect(glyphFinder, findsOneWidget);
        expect(
          tester.widget<GlyphIcon>(glyphFinder).glyph,
          isNot(AppGlyphs.equalizer),
        );

        await tester.pumpWidget(
          const ProviderScope(
            child: LiquidPlayerApp(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('设置'));
        await tester.pumpAndSettle();

        expect(find.text('OLED 纯黑深色背景'), findsNothing);
        await tester.scrollUntilVisible(
          find.text(kAppVersionDisplay),
          300,
          scrollable: find.descendant(
            of: find.byType(SettingsPage),
            matching: find.byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            ),
          ),
        );
        expect(find.text(kAppVersionDisplay), findsOneWidget);

        final pubspecContent = File('pubspec.yaml').readAsStringSync();
        expect(pubspecContent, contains('version: $kAppVersionSpec'));
        expect(tester.takeException(), isNull);
      },
    );

    test(
      'PlaybackStateStore and PlaybackNotifier restore last played track, position, and resume seamlessly across restarts',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('liquid_resume_');
        addTearDown(() async {
          await Future<void>.delayed(const Duration(milliseconds: 40));
          if (tempDir.existsSync()) {
            try {
              await tempDir.delete(recursive: true);
            } catch (_) {}
          }
        });

        final tracks = <TrackModel>[
          for (var i = 0; i < 4; i++)
            _sampleTrack(i, p.join(tempDir.path, 'track_$i.flac')),
        ];

        final store = PlaybackStateStore(storageDirPath: tempDir.path);

        final container1 = ProviderContainer(
          overrides: [
            playbackStateStoreProvider.overrideWithValue(store),
          ],
        );
        addTearDown(container1.dispose);

        final notifier1 = container1.read(playbackProvider.notifier);
        await notifier1.playTrack(
          tracks[2],
          newQueue: tracks,
          enablePolling: false,
        );
        notifier1.toggleShuffle();
        notifier1.cycleRepeatMode();
        await notifier1.seekTo(74500);
        await notifier1.togglePlayPause(enablePolling: false);
        notifier1.persistCurrentStateNow(sync: true);

        final loadedRaw = await store.load();
        expect(loadedRaw, isNotNull);
        expect(loadedRaw!.trackId, tracks[2].id);
        expect(loadedRaw.positionMs, inInclusiveRange(74500, 75000));

        // Simulate fresh cold restart with a brand new ProviderContainer
        final container2 = ProviderContainer(
          overrides: [
            playbackStateStoreProvider.overrideWithValue(store),
          ],
        );
        addTearDown(container2.dispose);

        final notifier2 = container2.read(playbackProvider.notifier);
        await notifier2.restoreFromLibraryAndSavedState(tracks);

        final restored = container2.read(playbackProvider);
        expect(restored.currentTrack?.id, tracks[2].id);
        expect(restored.currentIndex, 2);
        expect(restored.positionMs, inInclusiveRange(74500, 75000));
        expect(restored.isPlaying, isFalse);
        expect(restored.isShuffle, isTrue);
        expect(restored.repeatMode, RepeatMode.one);

        // Tapping Play resumes right from saved timestamp (~74500 ms) instead of 0
        await notifier2.togglePlayPause(enablePolling: false);
        final resumed = container2.read(playbackProvider);
        expect(resumed.isPlaying, isTrue);
        expect(resumed.currentTrack?.id, tracks[2].id);
        expect(resumed.positionMs, greaterThanOrEqualTo(74500));
      },
    );

    test(
      'Auto-advance handles external completion, duplicate callbacks, repeat modes, shuffle, sleep-stop, and slow load re-entrancy',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('liquid_autoadv_');
        addTearDown(() async {
          await Future<void>.delayed(const Duration(milliseconds: 40));
          if (tempDir.existsSync()) {
            try {
              await tempDir.delete(recursive: true);
            } catch (_) {}
          }
        });

        final tracks = <TrackModel>[
          for (var i = 0; i < 3; i++)
            _sampleTrack(i, p.join(tempDir.path, 'auto_$i.flac')),
        ];
        final fakeEngine = _FakeAutoAdvanceEngine();
        final store = PlaybackStateStore(storageDirPath: tempDir.path);

        final container = ProviderContainer(
          overrides: [
            audioPlaybackEngineProvider.overrideWithValue(fakeEngine),
            playbackStateStoreProvider.overrideWithValue(store),
          ],
        );
        addTearDown(container.dispose);

        final notifier = container.read(playbackProvider.notifier);

        // 1. RepeatMode.all (default): external completion advances 0 -> 1,
        // and immediate duplicate completion callback must NOT skip to 2.
        await notifier.playTrack(
          tracks[0],
          newQueue: tracks,
          enablePolling: false,
        );
        expect(container.read(playbackProvider).currentIndex, 0);

        final completedPath0 = tracks[0].filePath;
        fakeEngine.markCompleted();
        fakeEngine.emitExternalSnapshot(
          PlaybackEngineSnapshot(
            currentPath: completedPath0,
            isPlaying: false,
            isCompleted: true,
            positionMs: tracks[0].durationMs,
            durationMs: tracks[0].durationMs,
            backendName: fakeEngine.backendName,
          ),
        );
        // Duplicate callback before next track finishes loading (or right after).
        fakeEngine.emitExternalSnapshot(
          PlaybackEngineSnapshot(
            currentPath: completedPath0,
            isPlaying: false,
            isCompleted: true,
            positionMs: tracks[0].durationMs,
            durationMs: tracks[0].durationMs,
            backendName: fakeEngine.backendName,
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(container.read(playbackProvider).currentIndex, 1);
        expect(container.read(playbackProvider).isPlaying, isTrue);

        // 2. RepeatMode.all wraps from last track (2) back to index 0.
        await notifier.playTrack(tracks[2], enablePolling: false);
        expect(container.read(playbackProvider).currentIndex, 2);
        fakeEngine.markCompleted();
        await notifier.refreshSnapshot();
        expect(container.read(playbackProvider).currentIndex, 0);
        expect(container.read(playbackProvider).isPlaying, isTrue);

        // 3. RepeatMode.one replays the current track from position 0.
        notifier.cycleRepeatMode(); // all -> one
        expect(container.read(playbackProvider).repeatMode, RepeatMode.one);
        await notifier.seekTo(12345);
        fakeEngine.markCompleted();
        await notifier.refreshSnapshot();
        expect(container.read(playbackProvider).currentIndex, 0);
        expect(container.read(playbackProvider).positionMs, 0);
        expect(container.read(playbackProvider).isPlaying, isTrue);

        // 4. RepeatMode.off at last track stops cleanly when shuffle is off.
        notifier.cycleRepeatMode(); // one -> off
        expect(container.read(playbackProvider).repeatMode, RepeatMode.off);
        await notifier.playTrack(tracks[2], enablePolling: false);
        fakeEngine.markCompleted();
        await notifier.refreshSnapshot();
        expect(container.read(playbackProvider).currentIndex, 2);
        expect(container.read(playbackProvider).isPlaying, isFalse);

        // 5. RepeatMode.off with shuffle enabled advances even from the last index.
        notifier.toggleShuffle();
        expect(container.read(playbackProvider).isShuffle, isTrue);
        await notifier.playTrack(tracks[2], enablePolling: false);
        fakeEngine.markCompleted();
        await notifier.refreshSnapshot();
        expect(container.read(playbackProvider).currentIndex, isNot(2));
        expect(container.read(playbackProvider).isPlaying, isTrue);
        notifier.toggleShuffle();

        // 6. sleepStopAfterCurrentTrack stops playback and clears flag on completion.
        notifier.cycleRepeatMode(); // off -> all
        expect(container.read(playbackProvider).repeatMode, RepeatMode.all);
        await notifier.playTrack(tracks[0], enablePolling: false);
        notifier.setSleepTimerMinutes(null, stopAfterCurrent: true);
        expect(container.read(playbackProvider).sleepStopAfterCurrentTrack, isTrue);
        fakeEngine.markCompleted();
        await notifier.refreshSnapshot();
        expect(container.read(playbackProvider).currentIndex, 0);
        expect(container.read(playbackProvider).isPlaying, isFalse);
        expect(container.read(playbackProvider).sleepStopAfterCurrentTrack, isFalse);

        // 7. Concurrent refreshSnapshot() calls during slow loadAndPlay advance once.
        fakeEngine.loadDelay = const Duration(milliseconds: 50);
        await notifier.playTrack(tracks[0], enablePolling: false);
        expect(container.read(playbackProvider).currentIndex, 0);
        fakeEngine.markCompleted();
        await Future.wait<void>([
          notifier.refreshSnapshot(),
          notifier.refreshSnapshot(),
          notifier.refreshSnapshot(),
        ]);
        expect(container.read(playbackProvider).currentIndex, 1);
        expect(container.read(playbackProvider).isPlaying, isTrue);
      },
    );

    test(
      'togglePlayPause recovers from unprepared IDLE error state and unresponsive play() by reloading at paused position',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('liquid_recover_');
        addTearDown(() async {
          await Future<void>.delayed(const Duration(milliseconds: 40));
          if (tempDir.existsSync()) {
            try {
              await tempDir.delete(recursive: true);
            } catch (_) {}
          }
        });

        final tracks = <TrackModel>[
          for (var i = 0; i < 2; i++)
            _sampleTrack(i, p.join(tempDir.path, 'recover_$i.flac')),
        ];
        final fakeEngine = _FakeAutoAdvanceEngine();
        final store = PlaybackStateStore(storageDirPath: tempDir.path);

        final container = ProviderContainer(
          overrides: [
            audioPlaybackEngineProvider.overrideWithValue(fakeEngine),
            playbackStateStoreProvider.overrideWithValue(store),
          ],
        );
        addTearDown(container.dispose);

        final notifier = container.read(playbackProvider.notifier);
        await notifier.playTrack(
          tracks[0],
          newQueue: tracks,
          enablePolling: false,
        );
        await notifier.seekTo(85000);
        expect(fakeEngine.loadCount, 1);

        // Case A: Native ExoPlayer encounters an error / drops to STATE_IDLE mid-track.
        fakeEngine.markIdleError(
          'ERROR_CODE_IO_UNSPECIFIED: codec stalled in background',
          positionMs: 85000,
        );
        fakeEngine.emitExternalSnapshot(await fakeEngine.getSnapshot());
        expect(container.read(playbackProvider).isPlaying, isFalse);
        expect(container.read(playbackProvider).positionMs, 85000);

        // Tapping Play must reload at 85000 ms rather than calling dead play().
        await notifier.togglePlayPause(enablePolling: false);
        final recoveredA = container.read(playbackProvider);
        expect(recoveredA.isPlaying, isTrue);
        expect(recoveredA.currentIndex, 0);
        expect(recoveredA.positionMs, 85000);
        expect(recoveredA.lastError, isNull);
        expect(fakeEngine.loadCount, 2);

        // Case B: Even if snapshot says isPrepared=true, native play() fails silently
        // (returns isPlaying=false) -> togglePlayPause falls back to loadAndPlay at 92000 ms.
        await notifier.seekTo(92000);
        await notifier.togglePlayPause(enablePolling: false);
        expect(container.read(playbackProvider).isPlaying, isFalse);

        fakeEngine.failNextPlayCalls = true;
        await notifier.togglePlayPause(enablePolling: false);
        final recoveredB = container.read(playbackProvider);
        expect(recoveredB.isPlaying, isTrue);
        expect(recoveredB.currentIndex, 0);
        expect(recoveredB.positionMs, 92000);
        expect(fakeEngine.loadCount, 3);
      },
    );

    test(
      'UiSettingsStore and AppUiNotifier persist and restore theme, glass mode, color style, sidebar, alwaysOnTop, and lyrics display mode',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('liquid_ui_cfg_');
        addTearDown(() async {
          await Future<void>.delayed(const Duration(milliseconds: 40));
          if (tempDir.existsSync()) {
            try {
              await tempDir.delete(recursive: true);
            } catch (_) {}
          }
        });

        final store = UiSettingsStore(storageDirPath: tempDir.path, enabled: true);

        final container1 = ProviderContainer(
          overrides: [
            uiSettingsStoreProvider.overrideWithValue(store),
          ],
        );
        addTearDown(container1.dispose);

        final notifier1 = container1.read(appUiProvider.notifier);
        notifier1.setThemeMode(ThemeMode.dark);
        notifier1.setGlassMode(LiquidGlassMode.none);
        notifier1.setColorStyle(ColorStyle.monochrome);
        notifier1.toggleSidebarTranslucent(true);
        notifier1.toggleSidebarExpanded();
        await notifier1.toggleAlwaysOnTop();
        await notifier1.toggleMinimizeToTrayOnClose(false);
        notifier1.setLyricsDisplayMode(LyricsDisplayMode.translationOnly);
        notifier1.persistSettingsNow(sync: true);

        final rawLoaded = await store.load();
        expect(rawLoaded, isNotNull);
        expect(rawLoaded!.themeModeName, 'dark');
        expect(rawLoaded.glassModeName, 'none');
        expect(rawLoaded.minimizeToTrayOnClose, isFalse);

        final container2 = ProviderContainer(
          overrides: [
            uiSettingsStoreProvider.overrideWithValue(store),
          ],
        );
        addTearDown(container2.dispose);

        final restored = container2.read(appUiProvider);
        expect(restored.themeMode, ThemeMode.dark);
        expect(restored.glassMode, LiquidGlassMode.none);
        expect(restored.colorStyle, ColorStyle.monochrome);
        expect(restored.sidebarTranslucent, isTrue);
        expect(restored.sidebarExpanded, isFalse);
        expect(restored.alwaysOnTop, isTrue);
        expect(restored.minimizeToTrayOnClose, isFalse);
        expect(restored.lyricsDisplayMode, LyricsDisplayMode.translationOnly);
      },
    );

    test(
      'PlaybackStateStore and PlaybackNotifier persist volume, gaplessEnabled, and crossfadeSeconds across restarts',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('liquid_pb_cfg_');
        addTearDown(() async {
          await Future<void>.delayed(const Duration(milliseconds: 40));
          if (tempDir.existsSync()) {
            try {
              await tempDir.delete(recursive: true);
            } catch (_) {}
          }
        });

        final store = PlaybackStateStore(storageDirPath: tempDir.path);
        final container1 = ProviderContainer(
          overrides: [
            playbackStateStoreProvider.overrideWithValue(store),
          ],
        );
        addTearDown(container1.dispose);

        final notifier1 = container1.read(playbackProvider.notifier);
        await notifier1.setVolume(0.45);
        notifier1.setGaplessEnabled(false);
        notifier1.setCrossfadeSeconds(6);
        notifier1.toggleShuffle();
        notifier1.persistCurrentStateNow(sync: true);

        final container2 = ProviderContainer(
          overrides: [
            playbackStateStoreProvider.overrideWithValue(store),
          ],
        );
        addTearDown(container2.dispose);

        final notifier2 = container2.read(playbackProvider.notifier);
        await notifier2.restoreFromLibraryAndSavedState(const []);
        final restored = container2.read(playbackProvider);
        expect(restored.volume, closeTo(0.45, 0.01));
        expect(restored.gaplessEnabled, isFalse);
        expect(restored.crossfadeSeconds, 6);
        expect(restored.isShuffle, isTrue);
      },
    );

    testWidgets(
      'LibraryPage Shuffle Play and Play All buttons toggle shuffle state and start queue playback cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(1240, 820);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const LiquidPlayerApp(),
          ),
        );
        await tester.pumpAndSettle();

        final shuffleFinder = find.byKey(const ValueKey('shuffle_play_all_btn'));
        final playAllFinder = find.byKey(const ValueKey('play_all_btn'));
        expect(shuffleFinder, findsOneWidget);
        expect(playAllFinder, findsOneWidget);

        await tester.tap(shuffleFinder);
        await tester.pumpAndSettle();
        final afterShuffle = container.read(playbackProvider);
        expect(afterShuffle.isShuffle, isTrue);
        expect(afterShuffle.isPlaying, isTrue);
        expect(afterShuffle.queue, isNotEmpty);

        await tester.tap(playAllFinder);
        await tester.pumpAndSettle();
        final afterPlayAll = container.read(playbackProvider);
        expect(afterPlayAll.isShuffle, isFalse);
        expect(afterPlayAll.isPlaying, isTrue);
        expect(afterPlayAll.currentIndex, 0);
        expect(tester.takeException(), isNull);

        await container.read(playbackProvider.notifier).togglePlayPause(
              enablePolling: false,
            );
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
      },
    );
  });
}

void unawaitedNow(BuildContext context, TrackModel track) {
  final scope = ProviderScope.containerOf(context);
  // ignore: discarded_futures
  showCandidateLookupDialog(
    context,
    _ContainerRefAdapter(scope, context),
    track,
  );
}

class _ContainerRefAdapter implements WidgetRef {
  _ContainerRefAdapter(this.container, this._context);
  final ProviderContainer container;
  final BuildContext _context;

  @override
  BuildContext get context => _context;

  @override
  bool exists(ProviderBase<Object?> provider) => container.exists(provider);

  @override
  void invalidate(ProviderOrFamily provider) => container.invalidate(provider);

  @override
  void listen<T>(
    ProviderListenable<T> provider,
    void Function(T? previous, T next) listener, {
    void Function(Object error, StackTrace stackTrace)? onError,
  }) => container.listen(provider, listener, onError: onError);

  @override
  ProviderSubscription<T> listenManual<T>(
    ProviderListenable<T> provider,
    void Function(T? previous, T next) listener, {
    void Function(Object error, StackTrace stackTrace)? onError,
    bool fireImmediately = false,
  }) => container.listen(provider, listener, onError: onError, fireImmediately: fireImmediately);

  @override
  T read<T>(ProviderListenable<T> provider) => container.read(provider);

  @override
  T refresh<T>(Refreshable<T> provider) => container.refresh(provider);

  @override
  T watch<T>(ProviderListenable<T> provider) => container.read(provider);
}

class _FakeAutoAdvanceEngine implements AudioPlaybackEngine {
  Duration loadDelay = Duration.zero;
  int loadCount = 0;
  bool failNextPlayCalls = false;
  String? _currentPath;
  bool _isPlaying = false;
  bool _isCompleted = false;
  bool _isPrepared = true;
  String? _lastError;
  int _positionMs = 0;
  int _durationMs = 210000;
  double _volume = 1.0;
  double _speed = 1.0;
  ValueChanged<PlaybackEngineSnapshot>? _onExternalSnapshot;

  @override
  String get backendName => 'Fake AutoAdvance Engine';

  PlaybackEngineSnapshot _snap() {
    return PlaybackEngineSnapshot(
      currentPath: _currentPath,
      isPlaying: _isPlaying,
      isCompleted: _isCompleted,
      isPrepared: _isPrepared,
      positionMs: _positionMs,
      durationMs: _durationMs,
      volume: _volume,
      speed: _speed,
      backendName: backendName,
      lastError: _lastError,
    );
  }

  void markCompleted() {
    _isPlaying = false;
    _isCompleted = true;
    _isPrepared = true;
    _positionMs = _durationMs;
  }

  void markIdleError(String error, {required int positionMs}) {
    _isPlaying = false;
    _isCompleted = false;
    _isPrepared = false;
    _lastError = error;
    _positionMs = positionMs;
  }

  void emitExternalSnapshot(PlaybackEngineSnapshot snap) {
    _onExternalSnapshot?.call(snap);
  }

  @override
  void setRemoteControlHandlers({
    VoidCallback? onNext,
    VoidCallback? onPrevious,
    ValueChanged<PlaybackEngineSnapshot>? onExternalSnapshot,
  }) {
    _onExternalSnapshot = onExternalSnapshot;
  }

  @override
  Future<PlaybackEngineSnapshot> loadAndPlay(
    TrackModel track, {
    int initialPositionMs = 0,
  }) async {
    loadCount++;
    if (loadDelay > Duration.zero) {
      await Future<void>.delayed(loadDelay);
    }
    _currentPath = track.filePath;
    _durationMs = track.durationMs > 0 ? track.durationMs : 210000;
    _positionMs = initialPositionMs.clamp(0, _durationMs);
    _isPlaying = true;
    _isCompleted = false;
    _isPrepared = true;
    _lastError = null;
    failNextPlayCalls = false;
    return _snap();
  }

  @override
  Future<PlaybackEngineSnapshot> play() async {
    if (failNextPlayCalls || !_isPrepared || _lastError != null) {
      _isPlaying = false;
      return _snap();
    }
    if (_isCompleted) {
      _positionMs = 0;
      _isCompleted = false;
    }
    _isPlaying = true;
    return _snap();
  }

  @override
  Future<PlaybackEngineSnapshot> pause() async {
    _isPlaying = false;
    return _snap();
  }

  @override
  Future<PlaybackEngineSnapshot> stop() async {
    _isPlaying = false;
    _isCompleted = false;
    _positionMs = 0;
    return _snap();
  }

  @override
  Future<PlaybackEngineSnapshot> seek(int positionMs) async {
    _positionMs = positionMs.clamp(0, _durationMs);
    _isCompleted = false;
    return _snap();
  }

  @override
  Future<PlaybackEngineSnapshot> setVolume(double volume) async {
    _volume = volume;
    return _snap();
  }

  @override
  Future<PlaybackEngineSnapshot> setSpeed(double speed) async {
    _speed = speed;
    return _snap();
  }

  @override
  Future<PlaybackEngineSnapshot> getSnapshot() async => _snap();

  @override
  Future<void> dispose() async {
    _onExternalSnapshot = null;
  }
}
