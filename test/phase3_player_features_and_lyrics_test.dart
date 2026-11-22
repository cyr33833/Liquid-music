import 'package:flutter/material.dart' show MaterialApp, Scaffold, ThemeData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_player/models/track.dart';
import 'package:liquid_player/providers/library_provider.dart';
import 'package:liquid_player/providers/playback_provider.dart';
import 'package:liquid_player/providers/theme_provider.dart';
import 'package:liquid_player/widgets/bilingual_lyrics_view.dart';
import 'package:rust_core/rust_core.dart';

void main() {
  setUpAll(() async {
    await initRustCore();
  });

  group('Phase 3: Rust Bilingual LRC Parser & Active Line Alignment', () {
    test('Parses same-timestamp dual-line bilingual LRC and finds active line index', () {
      const sampleLrc = '''
[ti:Horizon]
[ar:Liquid Studio]
[offset:0]
[00:12.34]Morning light reflects across the quiet river
[00:12.34]晨光映照在宁静的河面上
[00:18.50]Crystal waves move gently through the mist
[00:18.50]晶莹的波浪在薄雾中轻轻涌动
[00:25.00]Resonance flows across the open horizon
[00:25.00]共鸣回荡在开阔的地平线上
''';

      final doc = parseLrcDocument(rawLrc: sampleLrc);
      expect(doc.isSynced, isTrue);
      expect(doc.isBilingual, isTrue);
      expect(doc.lines.length, 3);
      expect(
        doc.lines[0].originalText,
        'Morning light reflects across the quiet river',
      );
      expect(
        doc.lines[0].translatedText,
        '晨光映照在宁静的河面上',
      );
      expect(doc.lines[1].timestampMs.toInt(), 18500);

      expect(findActiveLyricIndexSafe(doc, 5000), -1);
      expect(findActiveLyricIndexSafe(doc, 12340), 0);
      expect(findActiveLyricIndexSafe(doc, 18500), 1);
      expect(findActiveLyricIndexSafe(doc, 30000), 2);

      final formatted = formatBilingualLrc(
        headers: doc.headers,
        lines: doc.lines,
      );
      expect(
        formatted,
        contains('[00:18.50]Crystal waves move gently through the mist'),
      );
      expect(formatted, contains('[00:18.50]晶莹的波浪在薄雾中轻轻涌动'));
    });
  });

  group('Phase 3: Multi-Dimensional Library Browsing, Playlists, Queue & Stats', () {
    test('Multi-artist delimiter splitting, albums, folders, search, playlists & stats', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final libNotifier = container.read(libraryProvider.notifier);

      libNotifier.upsertCustomTracks([
        const TrackModel(
          id: 'collab_1',
          filePath: 'C:/Music/Lossless/ChiliChill - Water.flac',
          parentDir: 'C:/Music/Lossless',
          fileName: 'ChiliChill - Water.flac',
          fileSize: 42000000,
          modifiedMs: 1000,
          title: '我的悲伤是水做的',
          artist: 'ChiliChill乐团&洛天依Official',
          album: '水做的悲伤',
          genre: 'Vocaloid / Indie',
          durationMs: 210000,
          format: 'FLAC',
          sampleRate: 96000,
          bitDepth: 24,
          embeddedLyrics: '[00:10.00]我的悲伤是水做的\n[00:10.00]My sorrow is made of water',
          seedColorArgb: 0xFF0A84FF,
          playCount: 10,
          lastPlayedMs: 999999,
        ),
      ]);

      final artists = libNotifier.artists;
      final artistNames = artists.map((a) => a.name).toList();
      expect(
        artistNames,
        containsAll(['ChiliChill乐团', '洛天依Official']),
      );

      final folders = libNotifier.folders;
      expect(
        folders.map((f) => f.folderName),
        contains('Lossless'),
      );

      // Full-text search matches bilingual lyrics content
      libNotifier.setSearchQuery('made of water');
      final results = container.read(libraryProvider).filteredTracks;
      expect(results.length, 1);
      expect(results.first.title, '我的悲伤是水做的');
      libNotifier.setSearchQuery('');

      // Custom Playlist creation, track addition & reordering
      final pl = libNotifier.createPlaylist('熬夜写代码歌单');
      libNotifier.addTrackToPlaylist(pl.id, 'demo_0');
      libNotifier.addTrackToPlaylist(pl.id, 'collab_1');
      expect(libNotifier.getPlaylistTracks(pl.id).length, 2);

      libNotifier.reorderPlaylistTracks(pl.id, 0, 2);
      expect(libNotifier.getPlaylistTracks(pl.id).first.id, 'collab_1');

      // Listening Stats verification
      final stats = libNotifier.statsSummary;
      expect(stats.totalPlays, greaterThanOrEqualTo(10));
      expect(stats.topTracks.first.playCount, greaterThanOrEqualTo(10));
    });

    test('Playback queue drag reordering preserves active playing track index, plus Gapless/Crossfade/SleepTimer', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final playbackNotifier = container.read(playbackProvider.notifier);
      final initialQueue = container.read(playbackProvider).queue;
      expect(initialQueue.length, greaterThanOrEqualTo(3));

      final activeId = initialQueue[0].id;
      // Move track at index 0 to index 2
      playbackNotifier.reorderQueue(0, 2);
      final afterMove = container.read(playbackProvider);
      expect(afterMove.currentTrack?.id, activeId);
      expect(afterMove.currentIndex, 1);

      // Gapless, Crossfade & Sleep Timer controls
      playbackNotifier.setGaplessEnabled(false);
      playbackNotifier.setCrossfadeSeconds(6);
      playbackNotifier.setSleepTimerMinutes(30);

      final updated = container.read(playbackProvider);
      expect(updated.gaplessEnabled, isFalse);
      expect(updated.crossfadeSeconds, 6);
      expect(updated.sleepTimerRemainingSeconds, 1800);

      playbackNotifier.cancelSleepTimer();
      expect(
        container.read(playbackProvider).sleepTimerRemainingSeconds,
        isNull,
      );
    });
  });

  group('Phase 3: Real-Time Scrolling Bilingual Lyrics View Widget Test', () {
    testWidgets(
      'BilingualLyricsView renders Bilingual / Original / Translation modes and seeks on line tap',
      (tester) async {
        const rawLrc = '''
[00:10.00]Morning light reflects across the quiet river
[00:10.00]晨光映照在宁静的河面上
[00:18.50]Crystal waves move gently through the mist
[00:18.50]晶莹的波浪在薄雾中轻轻涌动
''';
        final doc = parseLyricsSafe(rawLrc);
        int? soughtTimestampMs;

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(useMaterial3: true),
            home: Scaffold(
              body: BilingualLyricsView(
                document: doc,
                activeIndex: 0,
                displayMode: LyricsDisplayMode.bilingual,
                onSeekToMs: (ms) => soughtTimestampMs = ms,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Morning light reflects across the quiet river'),
          findsOneWidget,
        );
        expect(find.text('晨光映照在宁静的河面上'), findsOneWidget);
        expect(
          find.text('Crystal waves move gently through the mist'),
          findsOneWidget,
        );
        expect(find.text('晶莹的波浪在薄雾中轻轻涌动'), findsOneWidget);

        // Tap the second lyric line -> should seek to 18500 ms
        await tester.tap(
          find.text('Crystal waves move gently through the mist'),
        );
        await tester.pumpAndSettle();
        expect(soughtTimestampMs, 18500);

        // Re-pump in translationOnly mode
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(useMaterial3: true),
            home: Scaffold(
              body: BilingualLyricsView(
                document: doc,
                activeIndex: 1,
                displayMode: LyricsDisplayMode.translationOnly,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('晨光映照在宁静的河面上'), findsOneWidget);
        expect(
          find.text('Morning light reflects across the quiet river'),
          findsNothing,
        );
      },
    );
  });
}
