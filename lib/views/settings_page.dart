import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart'
    show InputDecoration, Switch, TextField, Theme, ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/platform/android_platform_bridge.dart';
import '../models/library_views.dart';
import '../providers/feedback_provider.dart';
import '../providers/library_provider.dart';
import '../providers/playback_provider.dart';
import '../providers/theme_provider.dart';
import '../ui/ui.dart';
import 'candidate_lookup_sheet.dart';

/// Clean FlClash-style Settings Page:
/// 1. Appearance, Material You color styles, OLED Pure Black & Liquid Glass tiers
/// 2. Scan directories manager with native Windows FolderBrowserDialog picker
/// 3. Volcengine MT credentials & HMAC-SHA256 connectivity check
/// 4. Audio playback engine & Rust lofty core runtime details
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  late final TextEditingController _dirController;
  var _pickingFolder = false;

  @override
  void initState() {
    super.initState();
    _dirController = TextEditingController();
  }

  @override
  void dispose() {
    _dirController.dispose();
    super.dispose();
  }

  Future<void> _pickFolder() async {
    if (_pickingFolder) return;
    if (Platform.isAndroid) {
      setState(() => _pickingFolder = true);
      try {
        final hasPerm = await AndroidPlatformBridge.hasAudioPermission();
        if (!hasPerm) {
          final granted = await AndroidPlatformBridge.requestAudioPermission();
          if (!granted && mounted) {
            ref
                .read(appFeedbackProvider.notifier)
                .show(
                  '需要授予本地音频读取权限后才能扫描音乐',
                  tone: StatusChipTone.warning,
                  glyph: AppGlyphs.warning,
                );
            return;
          }
        }
        final chosen = await AndroidPlatformBridge.pickDirectory();
        if (chosen != null && chosen.isNotEmpty && mounted) {
          _dirController.text = chosen;
          await _scanPath(chosen);
        }
      } finally {
        if (mounted) {
          setState(() => _pickingFolder = false);
        }
      }
      return;
    }

    if (!Platform.isWindows) return;
    setState(() => _pickingFolder = true);
    try {
      const script =
          'Add-Type -AssemblyName System.Windows.Forms; '
          '\$d = New-Object System.Windows.Forms.FolderBrowserDialog; '
          '\$d.Description = "选择无损音乐曲库目录"; '
          '\$d.UseDescriptionForTitle = \$true; '
          'if (\$d.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { '
          'Write-Output \$d.SelectedPath }';
      final result = await Process.run(
        'powershell',
        ['-NoProfile', '-STA', '-Command', script],
      );
      final chosen = result.stdout.toString().trim();
      if (chosen.isNotEmpty && mounted) {
        _dirController.text = chosen;
        await _scanPath(chosen);
      }
    } catch (_) {
      if (mounted) {
        ref
            .read(appFeedbackProvider.notifier)
            .show(
              '无法呼出系统文件夹选择框，请直接粘贴路径后扫描',
              tone: StatusChipTone.warning,
              glyph: AppGlyphs.warning,
            );
      }
    } finally {
      if (mounted) {
        setState(() => _pickingFolder = false);
      }
    }
  }

  Future<void> _scanPath(String dirPath) async {
    final notifier = ref.read(libraryProvider.notifier);
    final count = await notifier.scanLocalDirectory(dirPath);
    if (!mounted) return;
    final libState = ref.read(libraryProvider);
    if (libState.lastScanError != null) {
      ref
          .read(appFeedbackProvider.notifier)
          .show(
            libState.lastScanError!,
            tone: StatusChipTone.error,
            glyph: AppGlyphs.warning,
          );
      return;
    }
    ref
        .read(playbackProvider.notifier)
        .syncQueueFromLibrary(libState.tracks);
    ref
        .read(appFeedbackProvider.notifier)
        .show('已扫描并更新 $count 首本地曲目');
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final uiState = ref.watch(appUiProvider);
    final uiNotifier = ref.read(appUiProvider.notifier);
    final libState = ref.watch(libraryProvider);
    final libNotifier = ref.read(libraryProvider.notifier);
    final playbackState = ref.watch(playbackProvider);
    final rustStatus = ref.watch(rustCoreStatusProvider);

    final mediaPad = MediaQuery.paddingOf(context);
    final isMobileWidth =
        MediaQuery.sizeOf(context).width < LiquidNavigationShell.desktopBreakpoint;
    final topPad = mediaPad.top + 16.0;
    final bottomPad = isMobileWidth ? mediaPad.bottom + 188.0 : 132.0;

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(24, topPad, 24, bottomPad),
          sliver: SliverList.list(
            children: [
              Text(
                '系统设置',
                style: AppTextStyle.headline.of(context, emphasized: true),
              ),
              const SizedBox(height: 2),
              Text(
                '外观材质分级、本地扫描目录管理、火山双语翻译凭据与底层引擎参数',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.caption1.of(
                  context,
                  color: cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 18),

              // 1. Appearance & Liquid Glass
              PrismSection(
                title: '外观与液态玻璃材质',
                footer:
                    '液态玻璃支持极致增强（实时背景模糊与边缘高光）、标准均衡及性能关闭三级降级。',
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '主题外观',
                          style: AppTextStyle.subheadline.of(
                            context,
                            emphasized: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ConnectedSegmentBar<ThemeMode>(
                          values: const [
                            ThemeMode.system,
                            ThemeMode.light,
                            ThemeMode.dark,
                          ],
                          selected: uiState.themeMode,
                          labelBuilder: (m) => switch (m) {
                            ThemeMode.system => '跟随系统',
                            ThemeMode.light => '浅色',
                            ThemeMode.dark => '深色',
                          },
                          onChanged: uiNotifier.setThemeMode,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          '液态玻璃分级',
                          style: AppTextStyle.subheadline.of(
                            context,
                            emphasized: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ConnectedSegmentBar<LiquidGlassMode>(
                          values: LiquidGlassMode.values,
                          selected: uiState.glassMode,
                          labelBuilder: (m) => switch (m) {
                            LiquidGlassMode.ultra => '极致模糊',
                            LiquidGlassMode.standard => '标准均衡',
                            LiquidGlassMode.none => '高性能纯色',
                          },
                          onChanged: uiNotifier.setGlassMode,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Material You 配色风格',
                          style: AppTextStyle.subheadline.of(
                            context,
                            emphasized: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ConnectedSegmentBar<ColorStyle>(
                          values: ColorStyle.values,
                          selected: uiState.colorStyle,
                          scrollable: true,
                          labelBuilder: (c) => c.label,
                          onChanged: uiNotifier.setColorStyle,
                        ),
                      ],
                    ),
                  ),
                  PrismListRow(
                    leading: GlyphIcon(
                      AppGlyphs.sparkles,
                      size: 18,
                      color: cs.primary,
                    ),
                    title: 'OLED 纯黑深色背景',
                    subtitle: '在深色模式下将页面底色降为 #000000，保留悬浮卡片层级对比',
                    trailing: Switch(
                      value: uiState.isPureBlack,
                      onChanged: uiNotifier.togglePureBlack,
                    ),
                  ),
                  PrismListRow(
                    leading: GlyphIcon(
                      AppGlyphs.sidebar,
                      size: 18,
                      color: cs.primary,
                    ),
                    title: '侧边栏半透明材质',
                    subtitle: '允许桌面端左侧导航栏在非性能关闭模式下透出背景玻璃感',
                    trailing: Switch(
                      value: uiState.sidebarTranslucent,
                      onChanged: uiNotifier.toggleSidebarTranslucent,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // 2. Scan Directories Management
              PrismSection(
                title: '本地曲库与扫描目录',
                footer:
                    '索引数据自动持久化保存至本地应用数据目录，支持多文件夹叠加扫描与快速增量刷新。',
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: 320,
                          child: TextField(
                            key: const ValueKey('settings_dir_input'),
                            controller: _dirController,
                            style: AppTextStyle.subheadline.of(context),
                            decoration: InputDecoration(
                              hintText: '输入或选择本地无损音乐文件夹路径',
                              isDense: true,
                              filled: true,
                              fillColor: SurfaceLevel.inset.colorOf(cs),
                              border: AppShape.input,
                              enabledBorder: AppShape.input,
                              focusedBorder: AppShape.input,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                            ),
                          ),
                        ),
                        if (Platform.isWindows || Platform.isAndroid)
                          PrismButton(
                            label: _pickingFolder ? '选择中...' : '浏览文件夹...',
                            glyph: AppGlyphs.folder,
                            onPressed: _pickingFolder ? null : _pickFolder,
                          ),
                        PrismButton(
                          label: libState.isScanning ? '正在扫描...' : '添加到曲库并扫描',
                          glyph: AppGlyphs.refresh,
                          filled: true,
                          onPressed: libState.isScanning
                              ? null
                              : () async {
                                  final path = _dirController.text.trim();
                                  if (path.isNotEmpty) {
                                    await _scanPath(path);
                                  } else {
                                    final detected = libNotifier
                                        .detectDefaultMusicDirectory();
                                    if (detected != null) {
                                      _dirController.text = detected;
                                      await _scanPath(detected);
                                    }
                                  }
                                },
                        ),
                      ],
                    ),
                  ),
                  if (libState.scanDirectories.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        '尚未添加自定义扫描目录',
                        style: AppTextStyle.subheadline.of(
                          context,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    )
                  else
                    for (final dir in libState.scanDirectories)
                      PrismListRow(
                        leading: GlyphIcon(
                          AppGlyphs.folder,
                          size: 18,
                          color: cs.primary,
                        ),
                        title: FolderSummary.extractFolderName(dir),
                        subtitle: dir,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            PrismIconButton(
                              glyph: AppGlyphs.refresh,
                              tooltip: '重新扫描此目录',
                              size: 32,
                              onPressed: () => _scanPath(dir),
                            ),
                            const SizedBox(width: 6),
                            PrismIconButton(
                              glyph: AppGlyphs.trash,
                              tooltip: '移除目录记录',
                              size: 32,
                              onPressed: () {
                                libNotifier.removeScanDirectory(dir);
                                ref
                                    .read(appFeedbackProvider.notifier)
                                    .show('已移除扫描目录记录');
                              },
                            ),
                          ],
                        ),
                      ),
                ],
              ),
              const SizedBox(height: 18),

              // 3. Volcengine Translation Credentials Card
              const VolcengineSettingsCard(),
              const SizedBox(height: 18),

              // 4. Audio Engine & Rust Core Info
              PrismSection(
                title: '音频播放与底层引擎信息',
                children: [
                  PrismListRow(
                    leading: GlyphIcon(
                      AppGlyphs.equalizer,
                      size: 18,
                      color: cs.primary,
                    ),
                    title: '音频播放后端',
                    subtitle: playbackState.backendName,
                    trailing: const StatusChip(
                      label: '已就绪',
                      tone: StatusChipTone.success,
                    ),
                  ),
                  PrismListRow(
                    leading: GlyphIcon(
                      AppGlyphs.sliders,
                      size: 18,
                      color: cs.primary,
                    ),
                    title: 'Rust 标签与原子写入内核',
                    subtitle:
                        'v${rustStatus.version} · ${rustStatus.targetArch} · 支持 ${rustStatus.supportedFormats.join(" / ")}',
                    trailing: StatusChip(
                      label: rustStatus.loftyReady ? 'lofty 就绪' : '离线回退',
                      tone: rustStatus.loftyReady
                          ? StatusChipTone.success
                          : StatusChipTone.warning,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
