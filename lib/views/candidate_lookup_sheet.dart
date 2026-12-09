import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart'
    show
        DialogRoute,
        InputDecoration,
        Material,
        MaterialType,
        TextField,
        Theme;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/lookup/lyrics_provider.dart';
import '../core/lookup/metadata_provider.dart';
import '../models/track.dart';
import '../providers/metadata_lookup_provider.dart';
import '../providers/playback_provider.dart';
import '../ui/ui.dart';

/// Opens the modal Liquid Glass Candidate Lookup, Volcengine Translation, and
/// FLAC Atomic Injection dialog for [track].
Future<void> showCandidateLookupDialog(
  BuildContext context,
  WidgetRef ref,
  TrackModel track,
) async {
  // Trigger initial search for candidates immediately
  _ignoreFuture(
    ref.read(metadataLookupProvider.notifier).searchCandidatesForTrack(track),
  );

  final isMobileSheet =
      Platform.isAndroid ||
      MediaQuery.sizeOf(context).width < LiquidNavigationShell.desktopBreakpoint;

  await Navigator.of(context).push(
    DialogRoute<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: Theme.of(context).colorScheme.modalScrim,
      builder: (dialogContext) {
        final size = MediaQuery.sizeOf(dialogContext);
        final bottomPad = MediaQuery.paddingOf(dialogContext).bottom;
        return AnimatedPadding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(dialogContext).bottom,
          ),
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          child: Align(
            alignment: isMobileSheet ? Alignment.bottomCenter : Alignment.center,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 920,
                maxHeight: isMobileSheet ? size.height * 0.88 : 760,
              ),
              child: Padding(
                padding: isMobileSheet
                    ? EdgeInsets.fromLTRB(
                        10,
                        12,
                        10,
                        math.max(10.0, bottomPad),
                      )
                    : const EdgeInsets.all(16),
                child: CandidateLookupPanel(
                  initialTrack: track,
                  onClose: () => Navigator.of(dialogContext).pop(),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

void _ignoreFuture(Future<void> future) {}

/// Settings card for Volcengine Machine Translation API credentials (`AK` / `SK`)
/// and live `HMAC-SHA256` OpenAPI v4 connectivity testing.
class VolcengineSettingsCard extends ConsumerStatefulWidget {
  const VolcengineSettingsCard({super.key});

  @override
  ConsumerState<VolcengineSettingsCard> createState() =>
      _VolcengineSettingsCardState();
}

class _VolcengineSettingsCardState
    extends ConsumerState<VolcengineSettingsCard> {
  late final TextEditingController _akController;
  late final TextEditingController _skController;
  String _targetLang = 'zh';
  bool _initializedFromState = false;

  @override
  void initState() {
    super.initState();
    _akController = TextEditingController();
    _skController = TextEditingController();
  }

  @override
  void dispose() {
    _akController.dispose();
    _skController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lookupState = ref.watch(metadataLookupProvider);
    final notifier = ref.read(metadataLookupProvider.notifier);
    final cs = Theme.of(context).colorScheme;

    if (!_initializedFromState && lookupState.credentials.isConfigured) {
      _initializedFromState = true;
      _akController.text = lookupState.credentials.accessKeyId;
      _skController.text = lookupState.credentials.secretAccessKey;
      _targetLang = lookupState.credentials.targetLanguage;
    }

    return PrismSection(
      title: '火山引擎翻译 API',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          DecoratedBox(
            decoration: ShapeDecoration(
              color: lookupState.credentials.isConfigured
                  ? cs.success
                  : cs.onSurfaceVariant.opacity38,
              shape: AppShape.full,
            ),
            child: const SizedBox.square(dimension: 6),
          ),
          const SizedBox(width: 6),
          Text(
            lookupState.credentials.isConfigured
                ? '已配置 AK: ${lookupState.credentials.maskedAccessKey}'
                : '未配置',
            style: AppTextStyle.caption1.of(
              context,
              color: cs.onSurfaceVariant,
            ),
          ),
        ],
      ),
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final fieldW = constraints.maxWidth < 540
                      ? constraints.maxWidth
                      : 260.0;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      SizedBox(
                        width: fieldW,
                        child: TextField(
                          key: const ValueKey('volc_ak_input'),
                          controller: _akController,
                          style: AppTextStyle.subheadline.of(context),
                          decoration: InputDecoration(
                            hintText: '输入火山引擎 AccessKey ID (AK)',
                            isDense: true,
                            filled: true,
                            fillColor: SurfaceLevel.inset.colorOf(cs),
                            border: AppShape.inputBorder(cs),
                            enabledBorder: AppShape.inputBorder(cs),
                            focusedBorder: AppShape.inputBorder(
                              cs,
                              focused: true,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: fieldW,
                        child: TextField(
                          key: const ValueKey('volc_sk_input'),
                          controller: _skController,
                          obscureText: true,
                          style: AppTextStyle.subheadline.of(context),
                          decoration: InputDecoration(
                            hintText: '输入火山引擎 SecretAccessKey (SK)',
                            isDense: true,
                            filled: true,
                            fillColor: SurfaceLevel.inset.colorOf(cs),
                            border: AppShape.inputBorder(cs),
                            enabledBorder: AppShape.inputBorder(cs),
                            focusedBorder: AppShape.inputBorder(
                              cs,
                              focused: true,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '目标语言:',
                    style: AppTextStyle.caption1.of(
                      context,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                  for (final lang in const [
                    ('zh', '简体中文 (zh)'),
                    ('en', 'English (en)'),
                    ('ja', '日本語 (ja)'),
                  ])
                    PressSurface(
                      fill: _targetLang == lang.$1
                          ? cs.neutralSelectedSurface
                          : SurfaceLevel.inset.colorOf(cs),
                      shape: _targetLang == lang.$1
                          ? AppShape.all(
                              AppCorner.sm,
                              side: BorderSide(
                                color: cs.neutralSelectedBorder,
                                width: 1.0,
                              ),
                            )
                          : AppShape.sm,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      onPressed: () => setState(() => _targetLang = lang.$1),
                      child: Text(
                        lang.$2,
                        style: AppTextStyle.caption1.of(
                          context,
                          emphasized: _targetLang == lang.$1,
                          color: _targetLang == lang.$1
                              ? cs.neutralSelectedForeground
                              : cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  PrismButton(
                    key: const ValueKey('volc_save_credentials_btn'),
                    label: '保存凭据',
                    glyph: AppGlyphs.check,
                    active: true,
                    onPressed: () {
                      notifier.saveVolcengineCredentials(
                        accessKeyId: _akController.text,
                        secretAccessKey: _skController.text,
                        targetLanguage: _targetLang,
                      );
                    },
                  ),
                  PrismButton(
                    key: const ValueKey('volc_test_connectivity_btn'),
                    label: lookupState.isTestingConnectivity
                        ? '正在测试...'
                        : '测试连通性',
                    glyph: AppGlyphs.sparkles,
                    onPressed: () {
                      notifier.testVolcengineConnectivity(
                        overrideAk: _akController.text,
                        overrideSk: _skController.text,
                        overrideTargetLang: _targetLang,
                      );
                    },
                  ),
                  if (lookupState.credentials.isConfigured)
                    PrismButton(
                      key: const ValueKey('volc_clear_credentials_btn'),
                      label: '清除凭据',
                      glyph: AppGlyphs.close,
                      onPressed: () {
                        _akController.clear();
                        _skController.clear();
                        notifier.clearVolcengineCredentials();
                      },
                    ),
                ],
              ),
              if (lookupState.connectivityResult != null) ...[
                const SizedBox(height: 12),
                PrismCard(
                  corner: AppCorner.md,
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      GlyphIcon(
                        lookupState.connectivityResult!.success
                            ? AppGlyphs.check
                            : AppGlyphs.warning,
                        size: 16,
                        color: lookupState.connectivityResult!.success
                            ? cs.success
                            : cs.warning,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          lookupState.connectivityResult!.message,
                          style: AppTextStyle.caption1.of(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Interactive Candidate Lookup, Preview, Volcengine Bilingual Merger, and
/// Rust `lofty` FLAC Atomic Writer panel.
class CandidateLookupPanel extends ConsumerStatefulWidget {
  const CandidateLookupPanel({
    super.key,
    required this.initialTrack,
    this.onClose,
  });

  final TrackModel initialTrack;
  final VoidCallback? onClose;

  @override
  ConsumerState<CandidateLookupPanel> createState() =>
      _CandidateLookupPanelState();
}

class _CandidateLookupPanelState extends ConsumerState<CandidateLookupPanel> {
  late final TextEditingController _titleQueryController;
  late final TextEditingController _artistQueryController;
  bool _showInlineCredentialEditor = false;

  Future<void> _pickLocalFile({
    required String title,
    required String filter,
    required Future<bool> Function(String path) onChosen,
  }) async {
    if (!Platform.isWindows) return;
    try {
      final script =
          'Add-Type -AssemblyName System.Windows.Forms; '
          '\$d = New-Object System.Windows.Forms.OpenFileDialog; '
          '\$d.Title = "$title"; '
          '\$d.Filter = "$filter"; '
          'if (\$d.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { '
          'Write-Output \$d.FileName }';
      final res = await Process.run(
        'powershell',
        ['-NoProfile', '-STA', '-Command', script],
      );
      final filePath = res.stdout.toString().trim();
      if (filePath.isNotEmpty && mounted) {
        await onChosen(filePath);
      }
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    _titleQueryController = TextEditingController(
      text: widget.initialTrack.title,
    );
    _artistQueryController = TextEditingController(
      text: widget.initialTrack.artist,
    );
  }

  @override
  void dispose() {
    _titleQueryController.dispose();
    _artistQueryController.dispose();
    super.dispose();
  }

  StatusChip _buildDurationDeltaChip(double deltaSeconds) {
    final formatted = 'Δ ${deltaSeconds.toStringAsFixed(1)}s';
    if (deltaSeconds <= 2.0) {
      return StatusChip(
        label: '$formatted 精准匹配',
        tone: StatusChipTone.success,
        glyph: AppGlyphs.check,
      );
    }
    if (deltaSeconds <= 5.0) {
      return StatusChip(
        label: '$formatted 轻微偏差',
        tone: StatusChipTone.warning,
        glyph: AppGlyphs.warning,
      );
    }
    return StatusChip(
      label: '$formatted 时长差异大',
      tone: StatusChipTone.error,
      glyph: AppGlyphs.warning,
    );
  }

  @override
  Widget build(BuildContext context) {
    final lookupState = ref.watch(metadataLookupProvider);
    final notifier = ref.read(metadataLookupProvider.notifier);
    final track = lookupState.targetTrack ?? widget.initialTrack;
    final parsedPreview = parseLyricsSafe(lookupState.previewLyricsText);

    final isMobileSheet =
        Platform.isAndroid ||
        MediaQuery.sizeOf(context).width <
            LiquidNavigationShell.desktopBreakpoint;

    return ElevatedSurfaceTheme(
      child: Builder(
        builder: (elevatedContext) {
          final colorScheme = Theme.of(elevatedContext).colorScheme;
          return Material(
            type: MaterialType.transparency,
            child: LiquidGlassPane(
              style: LiquidGlassStyle.alert(colorScheme),
              corner: AppCorner.card,
              padding: EdgeInsets.all(isMobileSheet ? 16 : 20),
              child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (isMobileSheet) ...[
                    Center(
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          color: colorScheme.onSurface.withValues(alpha: 0.22),
                          shape: AppShape.full,
                        ),
                        child: const SizedBox(width: 36, height: 4),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  // Overflow-free responsive header
                  Row(
                    children: [
                      GlyphIcon(
                        AppGlyphs.sparkles,
                        size: 22,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '候选歌词/封面检索 · 火山双语翻译 · FLAC 原子注入',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyle.headline.of(
                                elevatedContext,
                                emphasized: true,
                              ),
                            ),
                            Text(
                              '目标曲目: ${track.title} — ${track.artist} · ${track.album} (${track.format} · ${track.formattedDuration})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyle.caption1.of(
                                elevatedContext,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (widget.onClose != null) ...[
                        const SizedBox(width: 8),
                        PrismIconButton(
                          key: const ValueKey('close_candidate_sheet_btn'),
                          glyph: AppGlyphs.close,
                          tooltip: '关闭',
                          onPressed: widget.onClose,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      PrismButton(
                        label: _showInlineCredentialEditor
                            ? '收起火山密钥'
                            : '火山 AK/SK 配置',
                        glyph: AppGlyphs.translate,
                        onPressed: () {
                          setState(() {
                            _showInlineCredentialEditor =
                                !_showInlineCredentialEditor;
                          });
                        },
                      ),
                      if (Platform.isWindows) ...[
                        PrismButton(
                          label: '导入本地 .lrc',
                          glyph: AppGlyphs.lyrics,
                          onPressed: () {
                            _ignoreFuture(
                              _pickLocalFile(
                                title: '选择本地 .lrc 歌词文件',
                                filter: 'LRC 歌词 (*.lrc;*.txt)|*.lrc;*.txt',
                                onChosen: notifier.importLocalLyricsFile,
                              ),
                            );
                          },
                        ),
                        PrismButton(
                          label: '导入本地封面',
                          glyph: AppGlyphs.album,
                          onPressed: () {
                            _ignoreFuture(
                              _pickLocalFile(
                                title: '选择本地封面图片',
                                filter:
                                    '图片文件 (*.jpg;*.jpeg;*.png;*.webp)|*.jpg;*.jpeg;*.png;*.webp',
                                onChosen: notifier.importLocalCoverFile,
                              ),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                  if (_showInlineCredentialEditor) ...[
                    const SizedBox(height: 12),
                    const VolcengineSettingsCard(),
                  ],
                  const SizedBox(height: 14),

                  // Search query controls
                  PrismCard(
                    corner: AppCorner.lg,
                    padding: const EdgeInsets.all(12),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final narrow = constraints.maxWidth < 500;
                        final queryW = narrow ? constraints.maxWidth : 200.0;
                        return Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            SizedBox(
                              width: queryW,
                              child: TextField(
                                key: const ValueKey(
                                  'candidate_query_title_input',
                                ),
                                controller: _titleQueryController,
                                style: AppTextStyle.subheadline.of(
                                  elevatedContext,
                                ),
                                decoration: InputDecoration(
                                  hintText: '检索歌名',
                                  isDense: true,
                                  border: AppShape.inputBorder(colorScheme),
                                  enabledBorder: AppShape.inputBorder(
                                    colorScheme,
                                  ),
                                  focusedBorder: AppShape.inputBorder(
                                    colorScheme,
                                    focused: true,
                                  ),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(
                              width: queryW,
                              child: TextField(
                                key: const ValueKey(
                                  'candidate_query_artist_input',
                                ),
                                controller: _artistQueryController,
                                style: AppTextStyle.subheadline.of(
                                  elevatedContext,
                                ),
                                decoration: InputDecoration(
                                  hintText: '检索歌手',
                                  isDense: true,
                                  border: AppShape.inputBorder(colorScheme),
                                  enabledBorder: AppShape.inputBorder(
                                    colorScheme,
                                  ),
                                  focusedBorder: AppShape.inputBorder(
                                    colorScheme,
                                    focused: true,
                                  ),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                ),
                              ),
                            ),
                            PrismButton(
                              key: const ValueKey('candidate_search_btn'),
                              label: lookupState.isSearching
                                  ? '正在检索...'
                                  : '检索候选列表',
                              glyph: AppGlyphs.search,
                              filled: true,
                              onPressed: () {
                                notifier.searchCandidatesForTrack(
                                  track,
                                  customTitle: _titleQueryController.text,
                                  customArtist: _artistQueryController.text,
                                );
                              },
                            ),
                          ],
                        );
                      },
                    ),
                  ),

                  if (lookupState.lastStatusMessage != null) ...[
                    const SizedBox(height: 10),
                    PrismCard(
                      corner: AppCorner.md,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          GlyphIcon(
                            lookupState.hasError
                                ? AppGlyphs.warning
                                : AppGlyphs.check,
                            size: 16,
                            color: lookupState.hasError
                                ? colorScheme.error
                                : colorScheme.success,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              lookupState.lastStatusMessage!,
                              style: AppTextStyle.caption1.of(
                                elevatedContext,
                                color: lookupState.hasError
                                    ? colorScheme.error
                                    : colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 14),

                  // 1. Lyrics Candidate List (Mandatory manual selection)
                  Text(
                    '1. 歌词候选 (LRCLIB / 本地)',
                    style: AppTextStyle.subheadline.of(
                      elevatedContext,
                      emphasized: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (lookupState.lyricsCandidates.isEmpty)
                    PrismCard(
                      corner: AppCorner.md,
                      padding: const EdgeInsets.all(14),
                      child: Text(
                        lookupState.isSearching
                            ? '正在查询 LRCLIB 与本地歌词库...'
                            : '暂无候选结果，请点击上方“检索候选列表”',
                        style: AppTextStyle.subheadline.of(
                          elevatedContext,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  else
                    Column(
                      children: [
                        for (final candidate in lookupState.lyricsCandidates)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _buildLyricsCandidateRow(
                              elevatedContext,
                              candidate: candidate,
                              targetDurationMs: track.durationMs,
                              isSelected:
                                  lookupState.selectedLyricsCandidateId ==
                                  candidate.id,
                              onSelect: () =>
                                  notifier.selectLyricsCandidate(candidate.id),
                            ),
                          ),
                      ],
                    ),

                  const SizedBox(height: 12),

                  // 2. Metadata & Cover Art Candidate List (Mandatory manual selection)
                  Text(
                    '2. 封面与元信息候选 (MusicBrainz)',
                    style: AppTextStyle.subheadline.of(
                      elevatedContext,
                      emphasized: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (lookupState.metadataCandidates.isEmpty)
                    PrismCard(
                      corner: AppCorner.md,
                      padding: const EdgeInsets.all(14),
                      child: Text(
                        lookupState.isSearching
                            ? '正在查询 MusicBrainz 与 Cover Art Archive...'
                            : '暂无封面与元信息候选结果',
                        style: AppTextStyle.subheadline.of(
                          elevatedContext,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  else
                    Column(
                      children: [
                        for (final candidate in lookupState.metadataCandidates)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _buildMetadataCandidateRow(
                              elevatedContext,
                              candidate: candidate,
                              targetDurationMs: track.durationMs,
                              isSelected:
                                  lookupState.selectedMetadataCandidateId ==
                                  candidate.id,
                              onSelect: () => notifier
                                  .selectMetadataCandidate(candidate.id),
                            ),
                          ),
                      ],
                    ),

                  const SizedBox(height: 14),

                  // 3. Live Preview + Volcengine Translation + FLAC Atomic Write
                  PrismCard(
                    corner: AppCorner.lg,
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '3. 预览与双语合成',
                              style: AppTextStyle.subheadline.of(
                                elevatedContext,
                                emphasized: true,
                              ),
                            ),
                            StatusChip(
                              label: parsedPreview.isBilingual
                                  ? '双语同时间戳 LRC (${parsedPreview.lines.length} 行)'
                                  : (parsedPreview.isSynced
                                        ? '单语时间轴 LRC (${parsedPreview.lines.length} 行)'
                                        : '纯文本歌词 (${parsedPreview.lines.length} 行)'),
                              tone: parsedPreview.isBilingual
                                  ? StatusChipTone.success
                                  : StatusChipTone.primary,
                              glyph: parsedPreview.isBilingual
                                  ? AppGlyphs.translate
                                  : AppGlyphs.musicNote,
                            ),
                            PrismButton(
                              key: const ValueKey(
                                'volc_translate_bilingual_btn',
                              ),
                              label: lookupState.isTranslating
                                  ? '正在合成双语 LRC...'
                                  : '火山翻译合成双语 LRC',
                              glyph: AppGlyphs.translate,
                              onPressed: () {
                                notifier.translatePreviewToBilingual();
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Cover preview thumbnail
                            SuperellipseBox(
                              corner: AppCorner.md,
                              clipBehavior: Clip.antiAlias,
                              color: track.seedColor.withValues(alpha: 0.28),
                              child: SizedBox(
                                width: 84,
                                height: 84,
                                child: lookupState.previewCoverBytes != null &&
                                        lookupState
                                            .previewCoverBytes!
                                            .isNotEmpty
                                    ? Image.memory(
                                        lookupState.previewCoverBytes!,
                                        fit: BoxFit.cover,
                                      )
                                    : Center(
                                        child: GlyphIcon(
                                          AppGlyphs.album,
                                          size: 32,
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            // Lyrics preview box
                            Expanded(
                              child: SuperellipseBox(
                                color: SurfaceLevel.inset.colorOf(colorScheme),
                                corner: AppCorner.md,
                                padding: const EdgeInsets.all(10),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxHeight: 140,
                                  ),
                                  child: SingleChildScrollView(
                                    child: Text(
                                      lookupState.previewLyricsText.isEmpty
                                          ? '尚未选择歌词候选项'
                                          : lookupState.previewLyricsText,
                                      key: const ValueKey(
                                        'candidate_lyrics_preview_text',
                                      ),
                                      style: AppTextStyle.caption1.of(
                                        elevatedContext,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _buildOptionToggle(
                              elevatedContext,
                              key: const ValueKey('opt_inject_cover'),
                              label: '写入封面',
                              selected: lookupState.injectCoverArt,
                              onTap: () => notifier.setInjectCoverArt(
                                !lookupState.injectCoverArt,
                              ),
                            ),
                            _buildOptionToggle(
                              elevatedContext,
                              key: const ValueKey('opt_inject_lyrics'),
                              label: '写入双语歌词',
                              selected: lookupState.injectBilingualLyrics,
                              onTap: () => notifier.setInjectBilingualLyrics(
                                !lookupState.injectBilingualLyrics,
                              ),
                            ),
                            _buildOptionToggle(
                              elevatedContext,
                              key: const ValueKey('opt_export_lrc'),
                              label: '导出 .lrc',
                              selected: lookupState.exportSiblingLrcFile,
                              onTap: () => notifier.setExportSiblingLrcFile(
                                !lookupState.exportSiblingLrcFile,
                              ),
                            ),
                            _buildOptionToggle(
                              elevatedContext,
                              key: const ValueKey('opt_create_backup'),
                              label: '保留 .bak 备份',
                              selected: lookupState.createBackupFile,
                              onTap: () => notifier.setCreateBackupFile(
                                !lookupState.createBackupFile,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        PrismButton(
                          key: const ValueKey('atomic_flac_write_btn'),
                          label: lookupState.isWritingFlac
                              ? '正在写入并校验...'
                              : '写入 FLAC 并刷新曲库',
                          glyph: AppGlyphs.check,
                          filled: true,
                          onPressed: () async {
                            await notifier.applySelectedCandidatesToTrack();
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildLyricsCandidateRow(
    BuildContext context, {
    required LyricsCandidate candidate,
    required int targetDurationMs,
    required bool isSelected,
    required VoidCallback onSelect,
  }) {
    final cs = Theme.of(context).colorScheme;
    final deltaSec = candidate.durationDeltaSeconds(targetDurationMs);

    return PrismCard(
      key: ValueKey('lyrics_candidate_${candidate.id}'),
      corner: AppCorner.control,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      isSelected: isSelected,
      onPressed: onSelect,
      child: Row(
        children: [
          GlyphIcon(
            isSelected ? AppGlyphs.check : AppGlyphs.musicNote,
            size: 18,
            color: isSelected ? cs.onSurface : cs.onSurfaceVariant,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${candidate.title} — ${candidate.artist}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.subheadline.of(
                    context,
                    emphasized: true,
                    color: cs.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '专辑: ${candidate.album}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.caption1.of(
                    context,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    StatusChip(
                      label: candidate.source,
                      tone: StatusChipTone.neutral,
                    ),
                    StatusChip(
                      label: candidate.hasSyncedLyrics ? '逐行时间轴' : '纯文本',
                      tone: candidate.hasSyncedLyrics
                          ? StatusChipTone.success
                          : StatusChipTone.warning,
                    ),
                    _buildDurationDeltaChip(deltaSec),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetadataCandidateRow(
    BuildContext context, {
    required MetadataCandidate candidate,
    required int targetDurationMs,
    required bool isSelected,
    required VoidCallback onSelect,
  }) {
    final cs = Theme.of(context).colorScheme;
    final deltaSec = candidate.durationDeltaSeconds(targetDurationMs);

    return PrismCard(
      key: ValueKey('metadata_candidate_${candidate.id}'),
      corner: AppCorner.control,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      isSelected: isSelected,
      onPressed: onSelect,
      child: Row(
        children: [
          SuperellipseBox(
            corner: AppCorner.sm,
            color: Color(candidate.fallbackColorArgb).withValues(
              alpha: 0.25,
            ),
            child: SizedBox(
              width: 38,
              height: 38,
              child: Center(
                child: GlyphIcon(
                  isSelected ? AppGlyphs.check : AppGlyphs.album,
                  size: 18,
                  color: isSelected
                      ? cs.onSurface
                      : Color(candidate.fallbackColorArgb),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${candidate.title} — ${candidate.artist}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.subheadline.of(
                    context,
                    emphasized: true,
                    color: cs.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '专辑: ${candidate.album}${candidate.year != null ? " (${candidate.year})" : ""}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.caption1.of(
                    context,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    StatusChip(
                      label: candidate.source,
                      tone: StatusChipTone.neutral,
                    ),
                    StatusChip(
                      label: candidate.hasCoverArt ? '含高清封面' : '仅标签',
                      tone: candidate.hasCoverArt
                          ? StatusChipTone.success
                          : StatusChipTone.warning,
                    ),
                    _buildDurationDeltaChip(deltaSec),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOptionToggle(
    BuildContext context, {
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final cs = Theme.of(context).colorScheme;
    return PressSurface(
      key: key,
      fill: selected
          ? cs.neutralSelectedSurface
          : SurfaceLevel.inset.colorOf(cs),
      shape: selected
          ? AppShape.all(
              AppCorner.sm,
              side: BorderSide(color: cs.neutralSelectedBorder, width: 1.0),
            )
          : AppShape.sm,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      onPressed: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GlyphIcon(
            selected ? AppGlyphs.check : AppGlyphs.sliders,
            size: 14,
            color: selected
                ? cs.neutralSelectedForeground
                : cs.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.caption1.of(
                context,
                emphasized: selected,
                color: selected
                    ? cs.neutralSelectedForeground
                    : cs.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
