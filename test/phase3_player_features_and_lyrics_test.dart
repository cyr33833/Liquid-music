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
[ti:Time]
[ar:Pink Floyd]
[offset:0]
[00:12.34]Ticking away the moments that make up a dull day
[00:12.34]滴答流逝的瞬间拼凑出平淡无奇的一天
[00:18.50]Fritter and waste the hours in an offhand way
[00:18.50]漫不经心地虚度着大好时光
[00:25.00]Kicking around on a piece of ground in your home town
[00:25.00]在家乡的一隅之地徘徊游荡
''';

      final doc = parseLrcDocument(rawLrc: sampleLrc);
      expect(doc.isSynced, isTrue);
      expect(doc.isBilingual, isTrue);
      expect(doc.lines.length, 3);
      expect(
        doc.lines[0].originalText,
        'Ticking away the moments that make up a dull day',
      );
      expect(
        doc.lines[0].translatedText,
        '滴答流逝的瞬间拼凑出平淡无奇的一天',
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
        contains('[00:18.50]Fritter and waste the hours in an offhand way'),
      );
      expect(formatted, contains('[00:18.50]漫不经心地虚度着大好时光'));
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
[00:10.00]Here comes the sun
[00:10.00]太阳升起来了
[00:18.50]And I say it's all right
[00:18.50]我说一切都会好起来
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

        expect(find.text('Here comes the sun'), findsOneWidget);
        expect(find.text('太阳升起来了'), findsOneWidget);
        expect(find.text("And I say it's all right"), findsOneWidget);
        expect(find.text('我说一切都会好起来'), findsOneWidget);

        // Tap the second lyric line -> should seek to 18500 ms
        await tester.tap(find.text("And I say it's all right"));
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

        expect(find.text('太阳升起来了'), findsOneWidget);
        expect(find.text('Here comes the sun'), findsNothing);
      },
    );
  });
}
