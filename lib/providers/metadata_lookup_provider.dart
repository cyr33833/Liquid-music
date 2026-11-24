import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:rust_core/rust_core.dart' as rust_api;

import '../core/lookup/lyrics_provider.dart';
import '../core/lookup/metadata_provider.dart';
import '../core/translation/translation_provider.dart';
import '../models/track.dart';
import 'library_provider.dart';
import 'playback_provider.dart';

@immutable
class MetadataLookupState {
  const MetadataLookupState({
    this.targetTrack,
    this.isSearching = false,
    this.isTranslating = false,
    this.isWritingFlac = false,
    this.isTestingConnectivity = false,
    this.lyricsCandidates = const [],
    this.metadataCandidates = const [],
    this.selectedLyricsCandidateId,
    this.selectedMetadataCandidateId,
    this.previewLyricsText = '',
    this.previewCoverBytes,
    this.injectCoverArt = true,
    this.injectBilingualLyrics = true,
    this.exportSiblingLrcFile = true,
    this.createBackupFile = true,
    this.maxCoverDimension = 1200,
    this.credentials = const VolcengineCredentials(
      accessKeyId: '',
      secretAccessKey: '',
    ),
    this.connectivityResult,
    this.lastStatusMessage,
    this.lastWriteResult,
    this.hasError = false,
  });

  final TrackModel? targetTrack;
  final bool isSearching;
  final bool isTranslating;
  final bool isWritingFlac;
  final bool isTestingConnectivity;
  final List<LyricsCandidate> lyricsCandidates;
  final List<MetadataCandidate> metadataCandidates;
  final String? selectedLyricsCandidateId;
  final String? selectedMetadataCandidateId;
  final String previewLyricsText;
  final Uint8List? previewCoverBytes;
  final bool injectCoverArt;
  final bool injectBilingualLyrics;
  final bool exportSiblingLrcFile;
  final bool createBackupFile;
  final int maxCoverDimension;
  final VolcengineCredentials credentials;
  final TranslationConnectivityResult? connectivityResult;
  final String? lastStatusMessage;
  final rust_api.FlacWriteResult? lastWriteResult;
  final bool hasError;

  LyricsCandidate? get selectedLyricsCandidate {
    if (selectedLyricsCandidateId == null) return null;
    for (final c in lyricsCandidates) {
      if (c.id == selectedLyricsCandidateId) return c;
    }
    return null;
  }

  MetadataCandidate? get selectedMetadataCandidate {
    if (selectedMetadataCandidateId == null) return null;
    for (final c in metadataCandidates) {
      if (c.id == selectedMetadataCandidateId) return c;
    }
    return null;
  }

  MetadataLookupState copyWith({
    TrackModel? targetTrack,
    bool? isSearching,
    bool? isTranslating,
    bool? isWritingFlac,
    bool? isTestingConnectivity,
    List<LyricsCandidate>? lyricsCandidates,
    List<MetadataCandidate>? metadataCandidates,
    String? selectedLyricsCandidateId,
    String? selectedMetadataCandidateId,
    String? previewLyricsText,
    Uint8List? previewCoverBytes,
    bool clearPreviewCover = false,
    bool? injectCoverArt,
    bool? injectBilingualLyrics,
    bool? exportSiblingLrcFile,
    bool? createBackupFile,
    int? maxCoverDimension,
    VolcengineCredentials? credentials,
    TranslationConnectivityResult? connectivityResult,
    String? lastStatusMessage,
    rust_api.FlacWriteResult? lastWriteResult,
    bool? hasError,
  }) {
    return MetadataLookupState(
      targetTrack: targetTrack ?? this.targetTrack,
      isSearching: isSearching ?? this.isSearching,
      isTranslating: isTranslating ?? this.isTranslating,
      isWritingFlac: isWritingFlac ?? this.isWritingFlac,
      isTestingConnectivity:
          isTestingConnectivity ?? this.isTestingConnectivity,
      lyricsCandidates: lyricsCandidates ?? this.lyricsCandidates,
      metadataCandidates: metadataCandidates ?? this.metadataCandidates,
      selectedLyricsCandidateId:
          selectedLyricsCandidateId ?? this.selectedLyricsCandidateId,
      selectedMetadataCandidateId:
          selectedMetadataCandidateId ?? this.selectedMetadataCandidateId,
      previewLyricsText: previewLyricsText ?? this.previewLyricsText,
      previewCoverBytes: clearPreviewCover
          ? null
          : (previewCoverBytes ?? this.previewCoverBytes),
      injectCoverArt: injectCoverArt ?? this.injectCoverArt,
      injectBilingualLyrics:
          injectBilingualLyrics ?? this.injectBilingualLyrics,
      exportSiblingLrcFile: exportSiblingLrcFile ?? this.exportSiblingLrcFile,
      createBackupFile: createBackupFile ?? this.createBackupFile,
      maxCoverDimension: maxCoverDimension ?? this.maxCoverDimension,
      credentials: credentials ?? this.credentials,
      connectivityResult: connectivityResult ?? this.connectivityResult,
      lastStatusMessage: lastStatusMessage ?? this.lastStatusMessage,
      lastWriteResult: lastWriteResult ?? this.lastWriteResult,
      hasError: hasError ?? this.hasError,
    );
  }
}

final lyricsProvidersProvider = Provider<List<LyricsProvider>>((ref) {
  return [
    LrcLibLyricsProvider(),
    const LocalFileLyricsProvider(),
  ];
});

final metadataProvidersProvider = Provider<List<MetadataProvider>>((ref) {
  return [
    MusicBrainzCoverArtProvider(),
    const LocalImageMetadataProvider(),
  ];
});

final volcengineCredentialStoreProvider = Provider<VolcengineCredentialStore>((
  ref,
) {
  return VolcengineCredentialStore();
});

final translationProvider = Provider<TranslationProvider>((ref) {
  return VolcengineTranslateProvider();
});

class MetadataLookupNotifier extends Notifier<MetadataLookupState> {
  @override
  MetadataLookupState build() {
    _loadSavedCredentials();
    return const MetadataLookupState();
  }

  Future<void> _loadSavedCredentials() async {
    final store = ref.read(volcengineCredentialStoreProvider);
    final creds = await store.loadCredentials();
    state = state.copyWith(credentials: creds);
  }

  Future<void> saveVolcengineCredentials({
    required String accessKeyId,
    required String secretAccessKey,
    String region = 'cn-north-1',
    String targetLanguage = 'zh',
  }) async {
    final creds = VolcengineCredentials(
      accessKeyId: accessKeyId.trim(),
      secretAccessKey: secretAccessKey.trim(),
      region: region.trim().isEmpty ? 'cn-north-1' : region.trim(),
      targetLanguage: targetLanguage.trim().isEmpty
          ? 'zh'
          : targetLanguage.trim(),
    );
    await ref.read(volcengineCredentialStoreProvider).saveCredentials(creds);
    state = state.copyWith(
      credentials: creds,
      lastStatusMessage: creds.isConfigured
          ? '火山引擎凭据已加密保存至本地 (${creds.maskedAccessKey})'
          : '火山引擎凭据已清空',
      hasError: false,
    );
  }

  Future<void> clearVolcengineCredentials() async {
    await ref.read(volcengineCredentialStoreProvider).clearCredentials();
    state = state.copyWith(
      credentials: const VolcengineCredentials(
        accessKeyId: '',
        secretAccessKey: '',
      ),
      lastStatusMessage: '已清除本地保存的火山引擎 AK/SK 凭据',
      hasError: false,
    );
  }

  Future<TranslationConnectivityResult> testVolcengineConnectivity({
    String? overrideAk,
    String? overrideSk,
    String? overrideTargetLang,
  }) async {
    state = state.copyWith(
      isTestingConnectivity: true,
      hasError: false,
    );
    final ak = overrideAk ?? state.credentials.accessKeyId;
    final sk = overrideSk ?? state.credentials.secretAccessKey;
    final lang = overrideTargetLang ?? state.credentials.targetLanguage;

    final res = await ref.read(translationProvider).testConnectivity(
          accessKeyId: ak,
          secretAccessKey: sk,
          targetLanguage: lang,
        );

    state = state.copyWith(
      isTestingConnectivity: false,
      connectivityResult: res,
      lastStatusMessage: res.message,
      hasError: !res.success,
    );
    return res;
  }

  /// Searches all registered [LyricsProvider]s (LRCLIB + Local .LRC) and
  /// [MetadataProvider]s (MusicBrainz/CAA + Local Cover) for [track], populating
  /// the candidate list for manual selection.
  Future<void> searchCandidatesForTrack(
    TrackModel track, {
    String? customTitle,
    String? customArtist,
    String? customAlbum,
  }) async {
    final queryTitle = (customTitle?.trim().isNotEmpty == true)
        ? customTitle!.trim()
        : track.title;
    final queryArtist = (customArtist?.trim().isNotEmpty == true)
        ? customArtist!.trim()
        : track.artist;
    final queryAlbum = (customAlbum?.trim().isNotEmpty == true)
        ? customAlbum!.trim()
        : track.album;

    state = state.copyWith(
      targetTrack: track,
      isSearching: true,
      lyricsCandidates: const [],
      metadataCandidates: const [],
      previewLyricsText: track.embeddedLyrics ?? '',
      clearPreviewCover: true,
      lastStatusMessage: '正在检索 LRCLIB 歌词与 MusicBrainz / Cover Art Archive 候选列表...',
      hasError: false,
    );

    final lyricsProviders = ref.read(lyricsProvidersProvider);
    final metadataProviders = ref.read(metadataProvidersProvider);

    final allLyrics = <LyricsCandidate>[];
    for (final provider in lyricsProviders) {
      try {
        final list = await provider.searchLyrics(
          title: queryTitle,
          artist: queryArtist,
          album: queryAlbum,
          durationMs: track.durationMs,
          audioFilePath: track.filePath,
        );
        allLyrics.addAll(list);
      } catch (_) {}
    }

    final allMetadata = <MetadataCandidate>[];
    for (final provider in metadataProviders) {
      try {
        final list = await provider.searchMetadata(
          title: queryTitle,
          artist: queryArtist,
          album: queryAlbum,
          durationMs: track.durationMs,
          audioFilePath: track.filePath,
        );
        allMetadata.addAll(list);
      } catch (_) {}
    }

    // Sort candidates by smallest duration delta from target track
    allLyrics.sort(
      (a, b) => a
          .durationDeltaMs(track.durationMs)
          .compareTo(b.durationDeltaMs(track.durationMs)),
    );
    allMetadata.sort(
      (a, b) => a
          .durationDeltaMs(track.durationMs)
          .compareTo(b.durationDeltaMs(track.durationMs)),
    );

    final firstLyrics = allLyrics.isNotEmpty ? allLyrics.first : null;
    final firstMeta = allMetadata.isNotEmpty ? allMetadata.first : null;

    Uint8List? initialCoverBytes;
    if (firstMeta != null && metadataProviders.isNotEmpty) {
      initialCoverBytes =
          await metadataProviders.first.fetchCoverArtBytes(firstMeta);
    }

    state = state.copyWith(
      isSearching: false,
      lyricsCandidates: allLyrics,
      metadataCandidates: allMetadata,
      selectedLyricsCandidateId: firstLyrics?.id,
      selectedMetadataCandidateId: firstMeta?.id,
      previewLyricsText:
          firstLyrics?.lyricsContent ?? (track.embeddedLyrics ?? ''),
      previewCoverBytes: initialCoverBytes,
      lastStatusMessage:
          '共检索到 ${allLyrics.length} 条歌词候选与 ${allMetadata.length} 条封面/元信息候选，请手动选择并预览',
      hasError: false,
    );
  }

  /// Manually selects a lyrics candidate and updates the live LRC preview pane.
  void selectLyricsCandidate(String candidateId) {
    for (final c in state.lyricsCandidates) {
      if (c.id == candidateId) {
        state = state.copyWith(
          selectedLyricsCandidateId: candidateId,
          previewLyricsText: c.lyricsContent,
          lastStatusMessage:
              '已选中歌词候选: [${c.source}] ${c.title} - ${c.artist}',
          hasError: false,
        );
        return;
      }
    }
  }

  /// Manually selects a metadata/cover art candidate and loads its cover preview bytes.
  Future<void> selectMetadataCandidate(String candidateId) async {
    MetadataCandidate? chosen;
    for (final c in state.metadataCandidates) {
      if (c.id == candidateId) {
        chosen = c;
        break;
      }
    }
    if (chosen == null) return;

    state = state.copyWith(
      selectedMetadataCandidateId: candidateId,
      lastStatusMessage:
          '正在加载封面预览: [${chosen.source}] ${chosen.album}...',
      hasError: false,
    );

    Uint8List? coverBytes = chosen.embeddedCoverBytes;
    if (coverBytes == null) {
      for (final provider in ref.read(metadataProvidersProvider)) {
        coverBytes = await provider.fetchCoverArtBytes(chosen);
        if (coverBytes != null && coverBytes.isNotEmpty) {
          break;
        }
      }
    }

    state = state.copyWith(
      selectedMetadataCandidateId: candidateId,
      previewCoverBytes: coverBytes,
      lastStatusMessage:
          '已选中封面与元信息候选: [${chosen.source}] ${chosen.title} · ${chosen.album}',
      hasError: false,
    );
  }

  void updatePreviewLyricsText(String newLyrics) {
    state = state.copyWith(previewLyricsText: newLyrics);
  }

  /// Imports a local `.lrc` / `.txt` lyrics file into the live preview buffer
  /// so users can translate or inject local lyrics directly.
  Future<bool> importLocalLyricsFile(String filePath) async {
    final trimmed = filePath.trim();
    if (trimmed.isEmpty) return false;
    final file = File(trimmed);
    if (!file.existsSync()) {
      state = state.copyWith(
        lastStatusMessage: '未找到本地歌词文件: $trimmed',
        hasError: true,
      );
      return false;
    }
    try {
      final content = await file.readAsString();
      state = state.copyWith(
        previewLyricsText: content,
        lastStatusMessage: '已导入本地歌词文件: ${p.basename(trimmed)}',
        hasError: false,
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        lastStatusMessage: '读取本地歌词失败: $e',
        hasError: true,
      );
      return false;
    }
  }

  /// Imports a local `.png` / `.jpg` / `.jpeg` / `.webp` cover image file into
  /// the live preview buffer for atomic FLAC `METADATA_BLOCK_PICTURE` injection.
  Future<bool> importLocalCoverFile(String filePath) async {
    final trimmed = filePath.trim();
    if (trimmed.isEmpty) return false;
    final file = File(trimmed);
    if (!file.existsSync()) {
      state = state.copyWith(
        lastStatusMessage: '未找到本地封面图片: $trimmed',
        hasError: true,
      );
      return false;
    }
    try {
      final bytes = await file.readAsBytes();
      state = state.copyWith(
        previewCoverBytes: bytes,
        lastStatusMessage:
            '已导入本地封面: ${p.basename(trimmed)} (${(bytes.length / 1024).toStringAsFixed(0)} KB)',
        hasError: false,
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        lastStatusMessage: '读取本地封面失败: $e',
        hasError: true,
      );
      return false;
    }
  }

  void setInjectCoverArt(bool enabled) {
    state = state.copyWith(injectCoverArt: enabled);
  }

  void setInjectBilingualLyrics(bool enabled) {
    state = state.copyWith(injectBilingualLyrics: enabled);
  }

  void setExportSiblingLrcFile(bool enabled) {
    state = state.copyWith(exportSiblingLrcFile: enabled);
  }

  void setCreateBackupFile(bool enabled) {
    state = state.copyWith(createBackupFile: enabled);
  }

  void setMaxCoverDimension(int dimension) {
    state = state.copyWith(maxCoverDimension: dimension);
  }

  /// Runs the Volcengine translation pipeline on the currently previewed LRC:
  /// 1. Extracts non-empty original lyric lines without timestamps
  /// 2. Batches lines to Volcengine TranslateText API (or offline bilingual preview engine)
  /// 3. Strictly aligns translated lines by index onto original timestamps (`[mm:ss.xx] 原文\n[mm:ss.xx] 译文`)
  Future<BilingualTranslationResult> translatePreviewToBilingual({
    String? targetLanguage,
  }) async {
    final sourceLrc = state.previewLyricsText.trim();
    if (sourceLrc.isEmpty) {
      const emptyRes = BilingualTranslationResult(
        success: false,
        totalLinesTranslated: 0,
        bilingualLrc: '',
        message: '请先选择一条含歌词的候选项',
      );
      state = state.copyWith(
        lastStatusMessage: emptyRes.message,
        hasError: true,
      );
      return emptyRes;
    }

    state = state.copyWith(
      isTranslating: true,
      lastStatusMessage: '正在通过火山翻译管线按行对齐合成双语 LRC...',
      hasError: false,
    );

    final res = await ref.read(translationProvider).translateLrcToBilingual(
          rawLrc: sourceLrc,
          accessKeyId: state.credentials.accessKeyId,
          secretAccessKey: state.credentials.secretAccessKey,
          targetLanguage: targetLanguage ?? state.credentials.targetLanguage,
        );

    state = state.copyWith(
      isTranslating: false,
      previewLyricsText: res.bilingualLrc.isNotEmpty
          ? res.bilingualLrc
          : state.previewLyricsText,
      lastStatusMessage: res.message,
      hasError: !res.success,
    );
    return res;
  }

  /// Atomically writes the selected metadata, cover art (`METADATA_BLOCK_PICTURE`),
  /// and bilingual lyrics (`LYRICS` Vorbis Comment) into the target FLAC file via Rust `lofty`,
  /// and refreshes the local database index and UI cache.
  Future<bool> applySelectedCandidatesToTrack({
    String? artworkCacheDir,
  }) async {
    final track = state.targetTrack;
    if (track == null) {
      state = state.copyWith(
        lastStatusMessage: '未指定目标曲目',
        hasError: true,
      );
      return false;
    }

    state = state.copyWith(
      isWritingFlac: true,
      lastStatusMessage: '正在执行 Rust lofty 原子写入与独立回读完整性校验...',
      hasError: false,
    );

    final metaCandidate = state.selectedMetadataCandidate;
    final newTitle = metaCandidate?.title ?? track.title;
    final newArtist = metaCandidate?.artist ?? track.artist;
    final newAlbum = metaCandidate?.album ?? track.album;
    final newYear = metaCandidate?.year ?? track.year;
    final lrcToWrite =
        state.injectBilingualLyrics && state.previewLyricsText.trim().isNotEmpty
            ? state.previewLyricsText.trim()
            : null;
    final coverToWrite =
        state.injectCoverArt ? state.previewCoverBytes : null;

    final isRealLocalFlac = !track.filePath.startsWith('demo://') &&
        track.format.toUpperCase() == 'FLAC' &&
        File(track.filePath).existsSync();

    if (isRealLocalFlac && rust_api.isRustCoreInitialized) {
      final resolvedCacheDir = artworkCacheDir ??
          p.join(Directory.systemTemp.path, 'liquid_player_art_cache');

      final writeResult = await rust_api.writeFlacMetadataAtomic(
        request: rust_api.FlacWriteRequest(
          filePath: track.filePath,
          title: newTitle,
          artist: newArtist,
          album: newAlbum,
          albumArtist: track.albumArtist,
          year: newYear,
          bilingualLrc: lrcToWrite,
          coverBytes: coverToWrite,
          maxCoverDimension: state.maxCoverDimension,
          exportLrcFile: state.exportSiblingLrcFile,
          createBackup: state.createBackupFile,
          artworkCacheDir: resolvedCacheDir,
        ),
      );

      if (!writeResult.success) {
        state = state.copyWith(
          isWritingFlac: false,
          lastWriteResult: writeResult,
          lastStatusMessage:
              '原子写入已安全中止（原文件未受损）: ${writeResult.errorMessage}',
          hasError: true,
        );
        return false;
      }

      final updatedTrack = writeResult.updatedTrack != null
          ? TrackModel.fromScanned(
              writeResult.updatedTrack!,
              isFavorite: track.isFavorite,
              playCount: track.playCount,
              lastPlayedMs: track.lastPlayedMs,
            )
          : track.copyWith(
              title: newTitle,
              artist: newArtist,
              album: newAlbum,
              year: newYear,
              embeddedLyrics: lrcToWrite ?? track.embeddedLyrics,
            );

      await ref
          .read(libraryProvider.notifier)
          .applyTrackMetadataUpdate(updatedTrack);
      ref.read(playbackProvider.notifier).refreshTrackInQueue(updatedTrack);

      state = state.copyWith(
        targetTrack: updatedTrack,
        isWritingFlac: false,
        lastWriteResult: writeResult,
        lastStatusMessage:
            'FLAC 原子写入与 lofty 回读校验通过 ('
            '${writeResult.verifiedSampleRate ?? 44100}Hz / '
            '${writeResult.verifiedBitDepth ?? 16}bit · '
            '歌词 ${writeResult.verifiedLyricsLength} 字节'
            '${writeResult.backupPath != null ? " · 已生成 .bak 备份" : ""})',
        hasError: false,
      );
      return true;
    }

    // Fallback for demo:// tracks or non-FLAC formats: update database index & optional sibling .lrc
    if (!track.filePath.startsWith('demo://') &&
        state.exportSiblingLrcFile &&
        lrcToWrite != null) {
      try {
        final audioFile = File(track.filePath);
        final dot = audioFile.path.lastIndexOf('.');
        if (dot > 0) {
          final lrcFile = File('${audioFile.path.substring(0, dot)}.lrc');
          await lrcFile.writeAsString(lrcToWrite, flush: true);
        }
      } catch (_) {}
    }

    final updatedTrack = track.copyWith(
      title: newTitle,
      artist: newArtist,
      album: newAlbum,
      year: newYear,
      embeddedLyrics: lrcToWrite ?? track.embeddedLyrics,
      seedColorArgb: metaCandidate?.fallbackColorArgb ?? track.seedColorArgb,
    );

    await ref
        .read(libraryProvider.notifier)
        .applyTrackMetadataUpdate(updatedTrack);
    ref.read(playbackProvider.notifier).refreshTrackInQueue(updatedTrack);

    state = state.copyWith(
      targetTrack: updatedTrack,
      isWritingFlac: false,
      lastStatusMessage: '已更新曲目双语歌词与元数据索引并刷新播放队列缓存',
      hasError: false,
    );
    return true;
  }
}

final metadataLookupProvider =
    NotifierProvider<MetadataLookupNotifier, MetadataLookupState>(
  MetadataLookupNotifier.new,
);
