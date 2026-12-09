import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart'
    show InputDecoration, Switch, TextField, Theme, ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/app_version.dart';
import '../core/platform/android_platform_bridge.dart';
import '../models/library_views.dart';
import '../providers/feedback_provider.dart';
import '../providers/library_provider.dart';
import '../providers/playback_provider.dart';
import '../providers/theme_provider.dart';
import '../ui/ui.dart';
import 'candidate_lookup_sheet.dart';

/// Clean FlClash-style Settings Page:
/// 1. Appearance, Material You color styles & Liquid Glass tiers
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
        final pickRes = await AndroidPlatformBridge.pickDirectoryWithResult();
        if (!mounted) return;
        if (pickRes.errorMessage != null) {
          ref
              .read(appFeedbackProvider.notifier)
              .show(
                pickRes.errorMessage!,
                tone: StatusChipTone.warning,
                glyph: AppGlyphs.warning,
              );
          return;
        }
        final chosen = pickRes.path;
        if (chosen != null && chosen.isNotEmpty) {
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
    final backendName = ref.watch(
      playbackProvider.select((s) => s.backendName),
    );
    final rustStatus = ref.watch(rustCoreStatusProvider);

    final mediaPad = MediaQuery.paddingOf(context);
    final isMobileWidth =
        MediaQuery.sizeOf(context).width < LiquidNavigationShell.desktopBreakpoint;
    final topPad = mediaPad.top + 16.0;
    final bottomPad = AppLayout.scrollBottomPadding(context);
    final hPad = AppLayout.pageHorizontalPadding(context);

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(hPad, topPad, hPad, bottomPad),
          sliver: SliverList.list(
            children: [
              Text(
                '系统设置',
                style: AppTextStyle.headline.of(context, emphasized: true),
              ),
              const SizedBox(height: 16),

              // 1. Appearance & Liquid Glass
              PrismSection(
                title: '外观与材质',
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
                          '界面材质',
                          style: AppTextStyle.subheadline.of(
                            context,
                            emphasized: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ConnectedSegmentBar<LiquidGlassMode>(
                          values: LiquidGlassMode.values,
                          selected: uiState.glassMode,
                          labelBuilder: (m) => m.label,
                          onChanged: uiNotifier.setGlassMode,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          '配色风格',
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
                  if (!isMobileWidth && !Platform.isAndroid) ...[
                    PrismListRow(
                      leading: GlyphIcon(
                        AppGlyphs.sidebar,
                        size: 18,
                        color: cs.onSurfaceVariant,
                      ),
                      title: '侧边栏半透明材质',
                      trailing: Switch(
                        value: uiState.sidebarTranslucent,
                        onChanged: uiNotifier.toggleSidebarTranslucent,
                      ),
                    ),
                    PrismListRow(
                      leading: GlyphIcon(
                        AppGlyphs.minimize,
                        size: 18,
                        color: cs.onSurfaceVariant,
                      ),
                      title: '关闭时缩小到任务栏托盘',
                      subtitle: '点击关闭按钮时隐藏至系统托盘继续播放',
                      trailing: Switch(
                        value: uiState.minimizeToTrayOnClose,
                        onChanged: (v) =>
                            unawaited(uiNotifier.toggleMinimizeToTrayOnClose(v)),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 18),

              // 2. Scan Directories Management
              PrismSection(
                title: '本地曲库与扫描目录',
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final fieldMaxWidth = constraints.maxWidth < 480
                            ? constraints.maxWidth
                            : 320.0;
                        return Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: fieldMaxWidth,
                              ),
                              child: TextField(
                                key: const ValueKey('settings_dir_input'),
                                controller: _dirController,
                                style: AppTextStyle.subheadline.of(context),
                                decoration: InputDecoration(
                                  hintText: '输入或选择本地无损音乐文件夹路径',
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
                            if (Platform.isWindows || Platform.isAndroid)
                              PrismButton(
                                label: _pickingFolder ? '选择中...' : '浏览文件夹...',
                                glyph: AppGlyphs.folderSearch,
                                onPressed: _pickingFolder ? null : _pickFolder,
                              ),
                            PrismButton(
                              label: libState.isScanning
                                  ? '正在扫描...'
                                  : '添加到曲库并扫描',
                              glyph: AppGlyphs.refresh,
                              filled: true,
                              onPressed: libState.isScanning
                                  ? null
                                  : () async {
                                      final path = _dirController.text.trim();
                                      if (path.isNotEmpty) {
                                        await _scanPath(path);
                                      } else if (Platform.isAndroid ||
                                          Platform.isWindows) {
                                        await _pickFolder();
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
                        );
                      },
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
                          color: cs.onSurfaceVariant,
                        ),
                        title: FolderSummary.extractFolderName(dir),
                        subtitle: dir,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            PrismIconButton(
                              glyph: AppGlyphs.refresh,
                              tooltip: '重新扫描此目录',
                              ghost: true,
                              size: 32,
                              onPressed: () => _scanPath(dir),
                            ),
                            const SizedBox(width: 4),
                            PrismIconButton(
                              glyph: AppGlyphs.trash,
                              tooltip: '移除目录记录',
                              ghost: true,
                              size: 32,
                              onPressed: () {
                                libNotifier.removeScanDirectory(dir);
                                ref
                                    .read(playbackProvider.notifier)
                                    .syncQueueFromLibrary(
                                      ref.read(libraryProvider).tracks,
                                    );
                                ref
                                    .read(appFeedbackProvider.notifier)
                                    .show('已移除扫描目录及所属曲目');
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
                title: '引擎信息',
                children: [
                  PrismListRow(
                    leading: GlyphIcon(
                      AppGlyphs.musicNote,
                      size: 18,
                      color: cs.onSurfaceVariant,
                    ),
                    title: '应用版本',
                    subtitle: kAppVersionDisplay,
                  ),
                  PrismListRow(
                    leading: GlyphIcon(
                      AppGlyphs.equalizer,
                      size: 18,
                      color: cs.onSurfaceVariant,
                    ),
                    title: '音频播放后端',
                    subtitle: backendName,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        DecoratedBox(
                          decoration: ShapeDecoration(
                            color: cs.success,
                            shape: AppShape.full,
                          ),
                          child: const SizedBox.square(dimension: 6),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '已就绪',
                          style: AppTextStyle.caption1.of(
                            context,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PrismListRow(
                    leading: GlyphIcon(
                      AppGlyphs.sliders,
                      size: 18,
                      color: cs.onSurfaceVariant,
                    ),
                    title: 'Rust 标签内核',
                    subtitle: 'v${rustStatus.version} · ${rustStatus.targetArch}',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        DecoratedBox(
                          decoration: ShapeDecoration(
                            color: rustStatus.loftyReady
                                ? cs.success
                                : cs.warning,
                            shape: AppShape.full,
                          ),
                          child: const SizedBox.square(dimension: 6),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          rustStatus.loftyReady ? 'lofty 就绪' : '离线回退',
                          style: AppTextStyle.caption1.of(
                            context,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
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
