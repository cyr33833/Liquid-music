# Liquid Player · 本地无损音乐播放器

一款基于 **Flutter + Riverpod**、**Rust (`flutter_rust_bridge 2.13` + `lofty 0.22` + `rodio/symphonia-all`)** 与 **AndroidX Media3 (`ExoPlayer` + `MediaSession`)** 从零构建的高品质跨平台（Windows 桌面端 + Android 移动端）本地无损音乐播放器。

---

## 核心特性

1. **Liquid Glass（液态玻璃）与连续超椭圆（Squircle）设计系统**：
   - 全量采用连续曲率超椭圆圆角（`RoundedSuperellipseBorder` / `RSuperellipse`），拒绝传统圆形圆角；
   - 四级明度表面层级（`SurfaceLevel.page -> card -> block -> inset`）、HCT 专辑封面动态取色（`seededColorScheme`）与 OLED 纯黑模式（`toPureBlack`）；
   - 内置 **三档毛玻璃性能分级与低端设备降级开关**（`Ultra` / `Standard` / `None`），严格遵循 120 Hz (`8 ms`) 帧率预算；
   - 统一自绘 24x24 矢量图标引擎（`AppGlyphs` / `GlyphIcon` / `AnimatedGlyph`）。
2. **Rust `lofty` 高速曲库扫描与多平台音频引擎**：
   - 支持 `FLAC`、`WAV`、`MP3`、`AAC`、`M4A`、`OGG`、`OPUS` 本地目录递归扫描、内嵌封面提取缓存与主色提取；
   - **7 大曲库浏览维度**：歌曲、专辑、歌手（支持 `/`、`&`、`;`、`、`、`feat.` 多歌手智能拆分）、流派、文件夹、收藏、最近播放，配套自建歌单与听歌统计看板；
   - **播放控制**：队列拖拽重排、下一首插队、无缝播放（Gapless）、交叉淡入淡出（Crossfade `0s ~ 12s`）、睡眠定时器；
   - Windows 桌面端采用 Rust `rodio + symphonia-all` (WASAPI) 原生无损播放，Android 端采用 Kotlin `AndroidX Media3 (ExoPlayer + MediaSession)`。
3. **合规候选检索弹窗 + 火山引擎双语翻译 + FLAC 原子安全注入**：
   - 对接 **LRCLIB** 歌词源与 **MusicBrainz + Cover Art Archive** 封面/元数据源（同时支持本地 `.lrc` 与本地封面图片导入）；
   - **强制候选列表手动选择机制**：展示所有候选项的来源、歌名、歌手、专辑、时长差异徽标（$\Delta$）、封面缩略图与时间轴状态，由用户手动点击选中并预览；
   - **火山引擎机器翻译 (`VolcengineTranslateProvider`)**：内置 Rust `sha2` OpenAPI v4 (`HMAC-SHA256`) 签名器、设置页 AK/SK 安全存储与连通性测试按钮，按行剥离时间戳批量翻译并严格对齐回填为标准同时间戳双行双语 LRC（`[mm:ss.xx] 原文\n[mm:ss.xx] 译文`）；
   - **Rust `lofty` 五步原子写入管线**：封面自动等比压缩写入 FLAC `METADATA_BLOCK_PICTURE`，双语歌词写入 Vorbis Comment `LYRICS`（`写临时文件 .tmp -> sync_all -> lofty 独立回读校验音频属性与标签 -> 可选 .bak 备份 -> 原子替换原文件 + 可选导出同名 .lrc`），确保本地无损音频零损坏。

---

## 文档索引

- [DESIGN_SYSTEM.md](docs/DESIGN_SYSTEM.md)：Liquid Glass 液态玻璃、超椭圆连续圆角、四级表面明度、动态配色与 120 Hz 帧率规范
- [FEATURE_SPEC.md](docs/FEATURE_SPEC.md)：完整产品功能规格与交互流程
- [ARCHITECTURE.md](docs/ARCHITECTURE.md)：Flutter / Rust / Kotlin 分层架构、数据库模型、火山 v4 签名与 FLAC 原子写入设计
- [BUILD_GUIDE.md](docs/BUILD_GUIDE.md)：环境要求、编译运行命令、自动化测试指南与已知限制清单
- [.agents/skills/ui-work/SKILL.md](.agents/skills/ui-work/SKILL.md)：项目内置 UI 规范 Skill
