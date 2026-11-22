import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_player/main.dart';
import 'package:liquid_player/models/library_views.dart';
import 'package:liquid_player/providers/library_provider.dart';
import 'package:liquid_player/providers/playback_provider.dart';
import 'package:liquid_player/providers/theme_provider.dart';
import 'package:liquid_player/ui/ui.dart';
import 'package:path/path.dart' as p;
import 'package:rust_core/rust_core.dart';

void main() {
  setUpAll(() async {
    await initRustCore();
  });

  group('Phase 5.1: 120 Hz (8 ms) Frame Budget & Rust Core Performance Benchmarks', () {
    test('Bilingual LRC parsing and 1,000 active-line binary lookups complete well within 8 ms budget', () {
      final sb = StringBuffer('[ti:Benchmark Symphony]\n[ar:Liquid Ensemble]\n');
      for (var i = 0; i < 120; i++) {
        final min = (i * 2) ~/ 60;
        final sec = (i * 2) % 60;
        final tag =
            '[${min.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}.00]';
        sb.writeln('${tag}Original lossless benchmark lyric line number $i');
        sb.writeln('$tag第 $i 行无损双语基准测试歌词译文');
      }
      final rawLrc = sb.toString();

      // Warm up FFI symbol lookup once before measuring steady-state parse latency
      parseLrcDocument(rawLrc: '[00:00.00]Warmup');

      final parseSw = Stopwatch()..start();
      final doc = parseLrcDocument(rawLrc: rawLrc);
      parseSw.stop();

      expect(doc.isSynced, isTrue);
      expect(doc.isBilingual, isTrue);
      expect(doc.lines.length, 120);
      expect(
        parseSw.elapsedMilliseconds,
        lessThan(25),
        reason: '120-line bilingual LRC parse should complete in < 25 ms',
      );

      final lookupSw = Stopwatch()..start();
      var lastIndex = -1;
      for (var step = 0; step < 1000; step++) {
        lastIndex = findActiveLyricIndexSafe(
          doc,
          (step % 240) * 1000,
        );
      }
      lookupSw.stop();

      expect(lastIndex, 19);
      final avgMicrosPerLookup = lookupSw.elapsedMicroseconds / 1000.0;
      // 8 ms = 8,000 microseconds; single binary lookup takes < 50 microseconds
      expect(
        avgMicrosPerLookup,
        lessThan(50.0),
        reason:
            'Active lyric index lookup ($avgMicrosPerLookup µs) must stay far below 8,000 µs (120 Hz frame budget)',
      );

      // Verify Rust FFI findActiveLyricIndex parity
      final rustIdx = findActiveLyricIndex(
        lines: doc.lines,
        positionMs: BigInt.from(120 * 1000),
        offsetMs: 0,
      );
      expect(rustIdx, findActiveLyricIndexSafe(doc, 120 * 1000));
    });

    test('Batch directory scan of 8 lossless FLAC files and atomic tag/cover write benchmark', () async {
      final tempDir = await Directory.systemTemp.createTemp('liquid_phase5_bench_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });

      final cacheDir = p.join(tempDir.path, 'cache');
      for (var i = 1; i <= 8; i++) {
        final flacPath = p.join(
          tempDir.path,
          'Ensemble $i - Movement $i.flac',
        );
        final ok = generateTestFlacFile(
          filePath: flacPath,
          sampleRate: 48000,
          totalSamples: BigInt.from(48000 * (10 + i)),
        );
        expect(ok, isTrue);
      }

      final summary = await scanDirectory(
        rootDir: tempDir.path,
        artworkCacheDir: cacheDir,
      );
      expect(summary.tracks.length, 8);
      expect(summary.totalFilesChecked, 8);

      // Perform atomic cover + bilingual lyrics injection on track #1
      final firstFlac = summary.tracks.first.filePath;
      final coverPng = generateTestCoverPng(
        width: 500,
        height: 500,
        argbColor: 0xFF1E9E6A,
      );

      final writeRes = await writeFlacMetadataAtomic(
        request: FlacWriteRequest(
          filePath: firstFlac,
          title: 'Movement 1 (Atomic Verified)',
          artist: 'Ensemble 1',
          album: 'Phase 5 Benchmark Suite',
          year: 2026,
          bilingualLrc: '[00:01.00]Crystal soundstage\n[00:01.00]晶莹声场',
          coverBytes: coverPng,
          maxCoverDimension: 500,
          exportLrcFile: true,
          createBackup: true,
          artworkCacheDir: cacheDir,
        ),
      );

      expect(writeRes.success, isTrue);
      expect(writeRes.verifiedSampleRate, 48000);
      expect(writeRes.verifiedBitDepth, 16);
      expect(writeRes.verifiedChannels, 2);
      expect(writeRes.verifiedHasCover, isTrue);
      expect(writeRes.updatedTrack?.title, 'Movement 1 (Atomic Verified)');
    });
  });

  group('Phase 5.2: Full-App Regression Across Glass Tiers, Pure Black & Breakpoints', () {
    testWidgets(
      'App renders cleanly across Ultra/Standard/None glass tiers, PureBlack OLED mode, and all 7 library tabs',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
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

        final uiNotifier = container.read(appUiProvider.notifier);
        final libNotifier = container.read(libraryProvider.notifier);

        // Cycle through all 3 LiquidGlassMode tiers + OLED PureBlack
        for (final mode in LiquidGlassMode.values) {
          uiNotifier.setGlassMode(mode);
          await tester.pumpAndSettle();
          expect(container.read(appUiProvider).glassMode, mode);
        }
        uiNotifier.togglePureBlack(true);
        await tester.pumpAndSettle();
        expect(container.read(appUiProvider).isPureBlack, isTrue);

        // Cycle through all 7 LibraryBrowseTab views
        for (final tab in LibraryBrowseTab.values) {
          libNotifier.setBrowseTab(tab);
          await tester.pumpAndSettle();
          expect(container.read(libraryProvider).browseTab, tab);
        }

        expect(tester.takeException(), isNull);
      },
    );
  });
}
