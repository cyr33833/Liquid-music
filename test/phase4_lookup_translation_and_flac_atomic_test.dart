import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart' show MaterialApp, Scaffold, ThemeData;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_player/core/lookup/lyrics_provider.dart';
import 'package:liquid_player/core/lookup/metadata_provider.dart';
import 'package:liquid_player/core/translation/translation_provider.dart';
import 'package:liquid_player/core/translation/volcengine_signer.dart';
import 'package:liquid_player/models/track.dart';
import 'package:liquid_player/providers/library_provider.dart';
import 'package:liquid_player/providers/metadata_lookup_provider.dart';
import 'package:liquid_player/providers/playback_provider.dart';
import 'package:liquid_player/views/candidate_lookup_sheet.dart';
import 'package:path/path.dart' as p;
import 'package:rust_core/rust_core.dart';

class _FakeLyricsProvider implements LyricsProvider {
  @override
  String get providerName => 'LRCLIB';

  @override
  Future<List<LyricsCandidate>> searchLyrics({
    required String title,
    required String artist,
    String? album,
    int? durationMs,
    String? audioFilePath,
  }) async {
    final targetDuration = durationMs ?? 10000;
    return [
      LyricsCandidate(
        id: 'lrclib_cand_1',
        source: 'LRCLIB',
        title: title,
        artist: artist,
        album: album ?? 'Liquid Sessions',
        durationMs: targetDuration + 600,
        hasSyncedLyrics: true,
        lyricsContent: '[ti:$title]\n'
            '[00:01.20]Morning light reflects across the quiet river\n'
            '[00:04.80]Crystal waves move gently through the mist',
      ),
      LyricsCandidate(
        id: 'lrclib_cand_2',
        source: 'LRCLIB',
        title: '$title (Live Mix)',
        artist: artist,
        album: '${album ?? "Liquid Sessions"} Deluxe',
        durationMs: targetDuration + 4200,
        hasSyncedLyrics: true,
        lyricsContent: '[ti:$title (Live Mix)]\n'
            '[00:02.00]Sound waves travel through the open valley\n'
            '[00:06.50]Digital glass glows under the starlight',
      ),
    ];
  }
}

class _FakeMetadataProvider implements MetadataProvider {
  @override
  String get providerName => 'MusicBrainz + CAA';

  @override
  Future<List<MetadataCandidate>> searchMetadata({
    required String title,
    required String artist,
    String? album,
    int? durationMs,
    String? audioFilePath,
  }) async {
    final targetDuration = durationMs ?? 10000;
    return [
      MetadataCandidate(
        id: 'mb_cand_1',
        source: 'MusicBrainz + CAA',
        title: title,
        artist: artist,
        album: album ?? 'Liquid Sessions',
        durationMs: targetDuration + 300,
        releaseId: 'rel_001',
        year: 2026,
        coverArtUrl: 'https://coverartarchive.org/release/rel_001/front-500',
        fallbackColorArgb: 0xFF0A84FF,
      ),
      MetadataCandidate(
        id: 'mb_cand_2',
        source: 'MusicBrainz + CAA',
        title: '$title (24-Bit Collector Edition)',
        artist: artist,
        album: 'Collector Vault',
        durationMs: targetDuration + 3900,
        releaseId: 'rel_002',
        year: 2026,
        coverArtUrl: 'https://coverartarchive.org/release/rel_002/front-500',
        fallbackColorArgb: 0xFF8E54E9,
      ),
    ];
  }

  @override
  Future<Uint8List?> fetchCoverArtBytes(MetadataCandidate candidate) async {
    return generateTestCoverPng(
      width: 600,
      height: 600,
      argbColor: candidate.fallbackColorArgb,
    );
  }
}

void main() {
  setUpAll(() async {
    await initRustCore();
  });

  group('Phase 4.1: Volcengine OpenAPI v4 Signer & Bilingual Alignment Pipeline', () {
    test('VolcengineSigner produces deterministic HMAC-SHA256 v4 headers', () {
      const signer = VolcengineSigner();
      final fixedTime = DateTime.utc(2026, 11, 22, 6, 30, 0);

      final signed = signer.signTranslateTextRequest(
        accessKeyId: 'AKLT_TEST_KEY_ID_01',
        secretAccessKey: 'SK_TEST_SECRET_KEY_VALUE_01',
        timestampUtc: fixedTime,
        jsonPayload: const {
          'TargetLanguage': 'zh',
          'TextList': [
            'Morning light reflects across the quiet river',
            'Crystal waves move gently through the mist',
          ],
        },
      );

      expect(signed.xDate, '20261122T063000Z');
      expect(signed.uri.toString(),
          'https://translate.volcengineapi.com/?Action=TranslateText&Version=2020-06-01');
      expect(signed.headers['X-Date'], '20261122T063000Z');
      expect(signed.headers['X-Content-Sha256'], signed.contentSha256);
      expect(
        signed.headers['Authorization'],
        startsWith(
          'HMAC-SHA256 Credential=AKLT_TEST_KEY_ID_01/20261122/cn-north-1/translate/request, '
          'SignedHeaders=content-type;host;x-content-sha256;x-date, Signature=',
        ),
      );
      expect(signed.signatureHex.length, 64);
    });

    test('VolcengineCredentialStore persists and loads AK/SK in local vault', () async {
      final tempDir = await Directory.systemTemp.createTemp('liquid_volc_vault_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });

      final vaultPath = p.join(tempDir.path, 'vault.dat');
      final store = VolcengineCredentialStore(storageFilePath: vaultPath);

      await store.saveCredentials(
        const VolcengineCredentials(
          accessKeyId: 'AKLT_DEMO_998877',
          secretAccessKey: 'SK_DEMO_SECRET_112233',
          region: 'cn-north-1',
          targetLanguage: 'zh',
        ),
      );

      // Ensure raw file on disk does not contain plaintext AK/SK
      final rawDiskText = await File(vaultPath).readAsString();
      expect(rawDiskText.contains('AKLT_DEMO_998877'), isFalse);
      expect(rawDiskText.contains('SK_DEMO_SECRET_112233'), isFalse);

      final loaded = await store.loadCredentials();
      expect(loaded.isConfigured, isTrue);
      expect(loaded.accessKeyId, 'AKLT_DEMO_998877');
      expect(loaded.secretAccessKey, 'SK_DEMO_SECRET_112233');

      await store.clearCredentials();
      final cleared = await store.loadCredentials();
      expect(cleared.isConfigured, isFalse);
    });

    test('VolcengineTranslateProvider strips timestamps, batches requests, and merges bilingual LRC', () async {
      final capturedRequests = <VolcengineSignedRequest>[];

      final provider = VolcengineTranslateProvider(
        customHttpSender: (signedReq) async {
          capturedRequests.add(signedReq);
          final payload = jsonDecode(utf8.decode(signedReq.bodyBytes)) as Map;
          final textList = (payload['TextList'] as List).cast<String>();

          final translations = textList.map((line) {
            if (line.contains('Morning light')) {
              return {'Translation': '晨光映照在宁静的河面上', 'DetectedSourceLanguage': 'en'};
            }
            if (line.contains('Crystal waves')) {
              return {'Translation': '晶莹的波浪在薄雾中轻轻涌动', 'DetectedSourceLanguage': 'en'};
            }
            return {'Translation': '译: $line', 'DetectedSourceLanguage': 'en'};
          }).toList();

          return (
            200,
            jsonEncode({'TranslationList': translations}),
          );
        },
      );

      final conn = await provider.testConnectivity(
        accessKeyId: 'AK_LIVE_TEST',
        secretAccessKey: 'SK_LIVE_TEST',
      );
      expect(conn.success, isTrue);
      expect(conn.statusCode, 200);

      const sourceLrc = '''
[ti:River Light]
[ar:Liquid Ensemble]
[00:02.10]Morning light reflects across the quiet river
[00:07.45]Crystal waves move gently through the mist
''';

      final res = await provider.translateLrcToBilingual(
        rawLrc: sourceLrc,
        accessKeyId: 'AK_LIVE_TEST',
        secretAccessKey: 'SK_LIVE_TEST',
        allowLocalFallback: false,
      );

      expect(res.success, isTrue);
      expect(res.totalLinesTranslated, 2);
      expect(
        res.bilingualLrc,
        contains(
          '[00:02.10]Morning light reflects across the quiet river\n'
          '[00:02.10]晨光映照在宁静的河面上',
        ),
      );
      expect(
        res.bilingualLrc,
        contains(
          '[00:07.45]Crystal waves move gently through the mist\n'
          '[00:07.45]晶莹的波浪在薄雾中轻轻涌动',
        ),
      );

      // Verify timestamps were stripped before sending to Volcengine API
      final lastReqPayload =
          jsonDecode(utf8.decode(capturedRequests.last.bodyBytes)) as Map;
      final sentTexts = (lastReqPayload['TextList'] as List).cast<String>();
      expect(sentTexts, [
        'Morning light reflects across the quiet river',
        'Crystal waves move gently through the mist',
      ]);
    });
  });

  group('Phase 4.2: Rust lofty FLAC Atomic Writer & End-to-End Provider Pipeline', () {
    test('Atomically injects cover art & bilingual lyrics into FLAC file without corrupting audio stream', () async {
      final tempDir = await Directory.systemTemp.createTemp('liquid_flac_atomic_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });

      final flacPath = p.join(tempDir.path, 'Liquid Artist - River Light.flac');
      final cacheDir = p.join(tempDir.path, 'art_cache');

      // Either copy a real local .flac file if available or generate a spec-compliant FLAC file
      final siblingMusicDir = Directory(
        p.normalize(p.join(Directory.current.path, '..', '音乐', 'My_music')),
      );
      File? realFlacSample;
      if (siblingMusicDir.existsSync()) {
        for (final entity in siblingMusicDir.listSync()) {
          if (entity is File && entity.path.toLowerCase().endsWith('.flac')) {
            realFlacSample = entity;
            break;
          }
        }
      }

      if (realFlacSample != null) {
        await realFlacSample.copy(flacPath);
      } else {
        final created = generateTestFlacFile(
          filePath: flacPath,
          sampleRate: 44100,
          totalSamples: BigInt.from(44100 * 10),
        );
        expect(created, isTrue);
      }

      final container = ProviderContainer(
        overrides: [
          lyricsProvidersProvider.overrideWithValue([_FakeLyricsProvider()]),
          metadataProvidersProvider.overrideWithValue([_FakeMetadataProvider()]),
        ],
      );
      addTearDown(container.dispose);

      // 1. Scan initial FLAC directory into libraryProvider
      final libNotifier = container.read(libraryProvider.notifier);
      final scannedCount = await libNotifier.scanLocalDirectory(
        tempDir.path,
        artworkCacheDir: cacheDir,
      );
      expect(scannedCount, 1);

      final initialTrack = container.read(libraryProvider).tracks.first;
      expect(initialTrack.format, 'FLAC');

      // Put track into playback queue so we can verify queue auto-refresh
      container
          .read(playbackProvider.notifier)
          .syncQueueFromLibrary([initialTrack]);

      // 2. Search candidates for track
      final lookupNotifier = container.read(metadataLookupProvider.notifier);
      await lookupNotifier.searchCandidatesForTrack(initialTrack);

      final afterSearch = container.read(metadataLookupProvider);
      expect(afterSearch.lyricsCandidates.length, 2);
      expect(afterSearch.metadataCandidates.length, 2);

      // 3. Manually select the second lyrics candidate & second metadata candidate
      lookupNotifier.selectLyricsCandidate('lrclib_cand_2');
      await lookupNotifier.selectMetadataCandidate('mb_cand_2');

      expect(
        container.read(metadataLookupProvider).previewLyricsText,
        contains('Sound waves travel through the open valley'),
      );

      // 4. Translate selected lyrics candidate into bilingual LRC
      final trRes = await lookupNotifier.translatePreviewToBilingual();
      expect(trRes.success, isTrue);
      expect(
        container.read(metadataLookupProvider).previewLyricsText,
        contains(
          '[00:02.00]Sound waves travel through the open valley\n'
          '[00:02.00]声波穿过开阔的山谷',
        ),
      );

      // 5. Execute atomic FLAC injection
      final writeOk = await lookupNotifier.applySelectedCandidatesToTrack(
        artworkCacheDir: cacheDir,
      );
      expect(writeOk, isTrue);

      final finalLookupState = container.read(metadataLookupProvider);
      expect(finalLookupState.hasError, isFalse);
      expect(finalLookupState.lastWriteResult?.success, isTrue);
      expect(finalLookupState.lastWriteResult?.verifiedHasCover, isTrue);
      expect(
        finalLookupState.lastWriteResult?.verifiedDurationMs.toInt(),
        initialTrack.durationMs,
      );

      // Verify .bak backup and sibling .lrc files were created
      expect(File('$flacPath.bak').existsSync(), isTrue);
      expect(
        File(p.setExtension(flacPath, '.lrc')).existsSync(),
        isTrue,
      );

      // Verify libraryProvider and playbackProvider automatically refreshed
      final refreshedTrack = container.read(libraryProvider).tracks.first;
      expect(refreshedTrack.album, 'Collector Vault');
      expect(refreshedTrack.embeddedLyrics, contains('声波穿过开阔的山谷'));
      expect(refreshedTrack.artworkCachePath, isNotNull);

      final activePlaybackLyrics =
          container.read(playbackProvider).parsedLyrics;
      expect(activePlaybackLyrics.isBilingual, isTrue);
    });
  });

  group('Phase 4.3: CandidateLookupPanel UI Manual Selection & Bilingual Merge Widget Test', () {
    testWidgets(
      'Renders candidate lists with duration delta chips, previews manual selection, and translates to bilingual LRC',
      (tester) async {
        const sampleTrack = TrackModel(
          id: 'ui_test_track',
          filePath: 'demo://ui_test.flac',
          parentDir: 'demo://library',
          fileName: 'Horizon.flac',
          fileSize: 28000000,
          modifiedMs: 0,
          title: 'Horizon',
          artist: 'Liquid Studio',
          album: 'Glass Sessions',
          durationMs: 200000,
          format: 'FLAC',
          seedColorArgb: 0xFF0A84FF,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              lyricsProvidersProvider.overrideWithValue([_FakeLyricsProvider()]),
              metadataProvidersProvider.overrideWithValue([
                _FakeMetadataProvider(),
              ]),
            ],
            child: MaterialApp(
              theme: ThemeData.dark(useMaterial3: true),
              home: const Scaffold(
                body: CandidateLookupPanel(initialTrack: sampleTrack),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap search candidates button
        await tester.tap(find.byKey(const ValueKey('candidate_search_btn')));
        await tester.pumpAndSettle();

        // Both lyrics candidates and metadata candidates should appear
        expect(
          find.byKey(const ValueKey('lyrics_candidate_lrclib_cand_1')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('lyrics_candidate_lrclib_cand_2')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('metadata_candidate_mb_cand_1')),
          findsOneWidget,
        );

        // Manually select candidate 2
        final cand2Finder = find.byKey(
          const ValueKey('lyrics_candidate_lrclib_cand_2'),
        );
        await tester.ensureVisible(cand2Finder);
        await tester.pumpAndSettle();
        await tester.tap(cand2Finder);
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Sound waves travel through the open valley'),
          findsOneWidget,
        );

        // Tap Volcengine bilingual translation button
        final translateBtnFinder = find.byKey(
          const ValueKey('volc_translate_bilingual_btn'),
        );
        await tester.ensureVisible(translateBtnFinder);
        await tester.pumpAndSettle();
        await tester.tap(translateBtnFinder);
        await tester.pumpAndSettle();

        expect(find.textContaining('声波穿过开阔的山谷'), findsOneWidget);
      },
    );
  });
}
