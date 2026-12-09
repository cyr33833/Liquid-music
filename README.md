# Liquid Player · 本地无损音乐播放器

[![Version](https://img.shields.io/badge/Version-v0.3.6%20(Build%209)-0A84FF?style=flat-square)](https://github.com/cyr33833/Liquid-music/releases)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue?style=flat-square)](LICENSE)
[![Flutter](https://img.shields.io/badge/Flutter-3.47%2B-02569B?style=flat-square)](https://flutter.dev)
[![Rust](https://img.shields.io/badge/Rust-lofty%20%2B%20rodio%20%2B%20symphonia-DEA584?style=flat-square)](https://www.rust-lang.org)
[![Android](https://img.shields.io/badge/Android-Media3%20ExoPlayer%20%2B%20MediaSessionService-3DDC84?style=flat-square)](https://developer.android.com/media/media3)
[![Windows](https://img.shields.io/badge/Windows-x64%20DirectX%20%2B%20WASAPI-0078D6?style=flat-square)](#)

一款从零构建的跨平台（**Windows 桌面端 + Android 移动端**）本地无损音乐播放器。采用 **Flutter + Riverpod** 构建 Liquid Glass 视觉界面，**Rust (`flutter_rust_bridge` + `lofty` + `rodio/symphonia`)** 驱动高速扫描、音频解码与 FLAC 原子写回，并在 Android 端结合 **AndroidX Media3 (`ExoPlayer` + `MediaSessionService`)** 提供后台播放与系统原生媒体通知栏。

> 📦 **下载安装包**：前往 [GitHub Releases](https://github.com/cyr33833/Liquid-music/releases) 获取 Windows 便携版（`Liquid-Player-v0.3.6-windows-x64.zip`）与 Android 安装包（`Liquid-Player-v0.3.6-android.apk`）。

---

## 界面预览

### 桌面端（Windows）

| 无边框沉浸音乐库 | 全屏亚克力正在播放与双语歌词 |
| :---: | :---: |
| ![桌面端音乐库](docs/screenshots/01_library.png) | ![桌面端正在播放](docs/screenshots/02_now_playing.png) |
| **Apple Music 风格沉浸全屏歌词** | **外观材质、扫描目录与引擎设置** |
| ![桌面端全屏歌词](docs/screenshots/03_fullscreen_lyrics.png) | ![桌面端系统设置](docs/screenshots/04_settings.png) |

### 移动端（Android）

| 音乐库与悬浮导航坞 | 移动端沉浸正在播放 | 移动端全屏居中歌词 |
| :---: | :---: | :---: |
| <img src="docs/screenshots/05_mobile_library.png" alt="移动端音乐库" width="260" /> | <img src="docs/screenshots/06_mobile_now_playing.png" alt="移动端正在播放" width="260" /> | <img src="docs/screenshots/07_mobile_fullscreen_lyrics.png" alt="移动端全屏歌词" width="260" /> |

---

## 核心特性

1. **Liquid Glass 视觉克制规范与对比度保障**
   - **连续曲率超椭圆（Squircle）**：全项目统一采用 `RoundedSuperellipseBorder` / `RSuperellipse`（控制组件 8~10 dp、卡片 16 dp），拒绝传统圆形圆角，并配备自动化测试门禁校验。
   - **四级表面明度、动态取色与 WCAG AA 对比度**：`SurfaceLevel.page -> card -> block -> inset` 清晰视觉层级；支持专辑封面动态取色（`鲜明 Vivid / 浸染 Tinted / 柔和 Soft / 极简黑白 Mono`）与浅色/深色/跟随系统主题，次要文本与双语译文在深浅主题下均严格满足 WCAG AA（≥ 4.5:1）可读对比度；分段控件使用中性半透明选中态，克制减少大面积高饱和色块。
   - **双档界面材质**：提供「**液态玻璃**（`Standard`）」与「**纯色性能**（`None`）」两档切换，避免多层嵌套模糊开销，支持高刷新率流畅渲染。
   - **中英混排字体 & 自绘矢量图标**：内嵌 **Google Sans Flex** 作为英文/数字主字体，中文自动回退 **微软雅黑**（Windows）与系统 CJK 无衬线字体；全站使用统一 `1.5~1.75 px` 描边粗细的 24×24 网格自绘矢量图标引擎 `AppGlyphs`；Windows 与 Android 应用图标均采用透明角落连续曲率超椭圆（Squircle）白底黑音符设计。

2. **沉浸式播放器、`FluidTrackSlider` 与居中纯净歌词**
   - **跨端全屏播放与桌面亚克力透视**：Windows 桌面端与 Android 移动端统一在点击歌曲/底栏后全屏展开正在播放页（同时自动隐藏底栏迷你播放器与底层重复窗口控制栏）；Windows 开启「液态玻璃」时自动启用原生 DWM Acrylic（`DWMSBT_TRANSIENTWINDOW` / Win10 `SetWindowCompositionAttribute` 回退）透视背景，可直接透过半透明渐变层看到并模糊映出窗口下方运行的其他桌面应用。
   - **自适应流体进度/音量滑块（`FluidTrackSlider`）**：Apple Music / Linear 风格超细静音轨道（`3.5 dp`），指针悬停或触控拖拽时丝滑展开至 `6.0 dp` 并显现圆润滑块，移动端支持触觉反馈。
   - **Apple Music / BitChord 风格全屏歌词页**：完全去除左侧时间轴与高亮行背后生硬底框，采用上下 `ShaderMask` 渐隐融合边缘，通过 `RenderAbstractViewport` 精确计算让当前播放句居中停留；超宽屏自动约束 `maxWidth: 896` 居中控制区，支持手动滚动暂留、点击歌词行即时跳转进度，以及「双语对照 / 仅原文 / 仅译文」一键切换。

3. **跨平台无损引擎、移动端 Edge-to-Edge 与原生通知栏**
   - **Windows**：Rust `rodio + symphonia-all` WASAPI 无损解码播放，`main.cpp` 声明独立显卡高性能优先与自绘无边框窗口控制栏（置顶/最小化/最大化/关闭）；默认支持关闭缩小至系统托盘后台继续播放，并提供托盘左键唤醒与右键菜单（显示主窗口 / 播放暂停 / 下一首 / 退出）。
   - **Android / 移动端交互优化**：解锁系统屏幕最高刷新率并全面适配 Edge-to-Edge 系统栏；窄屏下采用紧凑迷你播放栏、悬浮液态玻璃导航坞，以及底部弹出式曲目快捷操作表与候选匹配面板（含快捷收藏）；内置 `LiquidPlaybackService`（`MediaSessionService` + `ExoPlayer`），提供带专辑封面、进度拖拽与上一首/暂停播放/下一首双向同步的系统通知栏与锁屏控制。

4. **无边框轻量曲库、交互式统计与全量设置记忆**
   - 支持 `FLAC / WAV / MP3 / AAC / M4A / OGG / OPUS` 递归扫描、封面提取缓存与 7 维浏览（歌曲、专辑、歌手多艺人拆分、流派、文件夹、收藏、最近播放）；桌面端去除冗余 Bento/Hero 卡片，改为无边框清晰列表行与悬停显现快捷操作；听歌统计看板支持交互式播放曲线悬停提示与 Hi-Fi 无损规格摘要；曲库顶部与分类列表内置「**全部播放**」与「**随机播放**」双快捷入口。
   - **防全盘误扫隔离**：Android 禁止选择内部存储/SD 卡根目录、Windows 禁止选择磁盘根目录（`C:\`、`D:\`），并采用目录边界校验严格隔离扫描范围。
   - **全量设置持久化 & 原子化断点续播**：通过 `UiSettingsStore`（`liquid_ui_settings.json`）持久化主题外观、界面材质、配色风格、侧边栏展开与半透明、窗口置顶、歌词显示模式，重启自动还原；`PlaybackStateStore` 同步保存上次曲目、毫秒进度、音量、无缝播放、淡入淡出及循环/随机/倍速状态。

5. **候选匹配、火山引擎双语翻译与 FLAC 原子写入**
   - **候选匹配与手工确认**：集成 **LRCLIB** 歌词检索与 **MusicBrainz + Cover Art Archive** 封面/元数据查询（同时支持导入本地 `.lrc` 与本地图片），以候选清单供用户确认选中。
   - **火山引擎机器翻译**：内置 OpenAPI v4 `HMAC-SHA256` 签名器，按行剥离时间戳批量翻译并严格按时间轴对齐合成为双语 LRC。
   - **Rust `lofty` 五步原子安全写入**：写入临时 `.tmp` 文件 → `sync_all()` → `lofty` 独立回读校验采样率/位深/声道与标签 → 可选 `.bak` 备份 → 原子替换原文件并可选导出同名 `.lrc`。

---

## 项目目录结构（分支树状说明）

```text
liquid_player/
├── README.md                                  # 项目总览、目录说明与使用指南
├── pubspec.yaml                               # Flutter 工程配置、依赖声明、GoogleSans 字体资源与版本号 (0.3.6+9)
├── analysis_options.yaml                      # Dart 静态分析入口配置
├── lint_options.yaml                          # 项目严格代码规范规则（单引号、尾逗号、返回类型等）
├── .gitignore                                 # Git 忽略规则（忽略 build/、dist/、references/、.dart_tool/ 等）
│
├── lib/                                       # Flutter / Dart 应用主源码
│   ├── main.dart                              # 应用入口、Android 系统边到边设置、生命周期监听与断点续播冷启动恢复
│   ├── core/                                  # 核心基础设施层
│   │   ├── app_version.dart                   # 与 pubspec.yaml 同步的语义化版本号常量
│   │   ├── audio/
│   │   │   └── audio_engine.dart              # 跨平台音频引擎抽象（Rust Symphonia / Android Media3 / 测试模拟器 / 混合路由）
│   │   ├── lookup/
│   │   │   ├── lyrics_provider.dart           # LRCLIB 在线歌词检索与候选解析
│   │   │   └── metadata_provider.dart         # MusicBrainz & Cover Art Archive 元数据/封面检索
│   │   ├── platform/
│   │   │   └── android_platform_bridge.dart   # Android 路径获取、音频/存储权限、SAF 目录选择器通道封装
│   │   ├── translation/
│   │   │   ├── translation_provider.dart      # 火山引擎翻译凭据管理与逐行双语 LRC 时间轴对齐生成
│   │   │   └── volcengine_signer.dart         # 火山引擎 OpenAPI v4 HMAC-SHA256 请求签名器
│   │   └── window/
│   │       └── desktop_window_controller.dart   # Windows 无边框窗口拖拽、置顶、最小化、最大化、主题与关闭通道
│   ├── database/                              # 本地持久化层（原子临时文件替换写入）
│   │   ├── library_database.dart              # 曲库索引、自建歌单、7 维聚合、根目录拦截与路径边界隔离清理
│   │   ├── playback_state_store.dart          # 断点续播状态存储（上次曲目、毫秒进度、音量、播放模式与 Engine 参数）
│   │   └── ui_settings_store.dart             # 外观主题、液态玻璃档位、配色风格、侧边栏、置顶、托盘关闭与歌词模式持久化存储
│   ├── models/                                # 数据模型定义
│   │   ├── track.dart                         # 曲目模型、无损格式徽章与时长格式化工具
│   │   └── library_views.dart                 # 专辑/歌手/流派/文件夹摘要、歌单模型与听歌统计视图模型
│   ├── providers/                             # Riverpod 全局状态管理层
│   │   ├── library_provider.dart              # 曲库扫描调度、筛选排序、歌单 CRUD 与目录隔离维护
│   │   ├── playback_provider.dart             # 播放队列、随机/循环、倍速、淡入淡出、睡眠定时、断点恢复与通知栏联动
│   │   ├── metadata_lookup_provider.dart      # 候选搜索、火山翻译与 FLAC 原子写入流程状态机
│   │   ├── theme_provider.dart                # 主题明暗、材质档位、配色风格、侧边栏与歌词显示模式状态
│   │   └── feedback_provider.dart             # 顶部悬浮状态提示胶囊管理器
│   ├── ui/                                    # Liquid Glass 设计系统原语组件库
│   │   ├── ui.dart                            # UI 组件统一导出桶文件
│   │   ├── color.dart                         # 专辑动态取色引擎（Vivid/Tinted/Soft/Mono）与表面对比度阶梯
│   │   ├── shape.dart                         # 连续曲率超椭圆（RSuperellipse / RoundedSuperellipseBorder）尺寸规范
│   │   ├── surface.dart                       # 4 级表面明度与 SurfaceScope 上下文继承
│   │   ├── typography.dart                    # Apple 风格字阶体系与 GoogleSans + 微软雅黑字体回退配置
│   │   ├── glyphs.dart                        # 24x24 dp 自绘矢量图标引擎（AppGlyphs / GlyphIcon / AnimatedGlyph）
│   │   ├── liquid_glass.dart                  # 液态玻璃 / 纯色降级渲染容器与性能优化宿主
│   │   ├── press_surface.dart                 # 统一按压态、卡片、按钮、状态标签与纯净专辑封面组件 TrackArtworkBox
│   │   ├── fluid_slider.dart                  # 悬停/拖拽自适应展开的流体进度与音量滑块 FluidTrackSlider
│   │   └── navigation_shell.dart              # 桌面侧边栏 + 无边框标题条 + 移动端悬浮胶囊导航与迷你播放栏
│   ├── views/                                 # 应用主页面与弹窗视图
│   │   ├── showcase_page.dart                 # 主导航外壳绑定、迷你播放栏连接与反馈胶囊叠加层
│   │   ├── library_page.dart                  # 本地音乐库主视图（无边框列表行、悬停操作、7 维分类、检索排序与分类下钻）
│   │   ├── playlists_queue_page.dart          # 播放队列拖拽重排、自建歌单管理、Gapless/Crossfade 与睡眠定时器
│   │   ├── stats_page.dart                    # 听歌统计看板（交互式播放曲线悬停提示、无损 Hi-Fi 规格与榜单）
│   │   ├── settings_page.dart                 # 外观材质、扫描目录管理、火山引擎密钥配置、版本与后端状态
│   │   ├── now_playing_modal.dart             # 全屏沉浸正在播放页（桌面端含双栏歌词与原生 DWM Acrylic 透视背景）
│   │   ├── fullscreen_lyrics_page.dart        # Apple Music / BitChord 风格暗色氛围全屏纯净歌词页
│   │   └── candidate_lookup_sheet.dart        # 候选歌词/封面对比、双语翻译预览与 FLAC 原子注入弹窗
│   └── widgets/                               # 通用业务组件
│       └── bilingual_lyrics_view.dart         # 无时间轴、ShaderMask 渐隐、无背景框居中自动滚屏双语歌词视图
│
├── packages/rust_core/                        # Rust 原生核心库与 flutter_rust_bridge 2.13 绑定
│   ├── pubspec.yaml                           # rust_core Dart 子包配置
│   ├── flutter_rust_bridge.yaml               # FFI 代码生成配置文件
│   ├── lib/                                   # Dart 侧 FFI 导出与 FRB 自动生成绑定代码
│   └── rust/                                  # Rust Cargo 工程
│       ├── Cargo.toml                         # Rust 依赖清单（lofty, rodio, symphonia, image, sha2, walkdir 等）
│       └── src/
│           ├── lib.rs                         # Crate 根模块与 FFI 导出
│           ├── frb_generated.rs               # flutter_rust_bridge Rust 侧胶水代码
│           └── api/
│               ├── init.rs                    # FRB 运行时初始化钩子
│               ├── scanner.rs                 # 高速本地目录递归扫描、封面缓存导出与主色提取
│               ├── player.rs                  # rodio + symphonia 无损解码线程、倍速/音量与精确进度同步
│               ├── lyrics.rs                  # 双语 LRC 解析、二分查找定位与双语合并生成
│               ├── metadata.rs                # 封面等比缩放与 FLAC 5 步安全原子写回流水线
│               └── system.rs                  # 火山引擎 OpenAPI v4 HMAC-SHA256 底层签名工具
│
├── android/                                   # Android 原生宿主工程
│   ├── build.gradle.kts / settings.gradle.kts # Gradle 构建配置
│   └── app/
│       ├── build.gradle.kts                   # 应用配置（minSdk 24、Media3 1.5.1 依赖、自动读取版本号）
│       └── src/main/
│           ├── AndroidManifest.xml            # 音频/图片/通知权限、MediaSessionService 与前台播放服务注册
│           ├── kotlin/com/liquidplayer/liquid_player/
│           │   ├── MainActivity.kt            # 最高刷新率请求、SAF 目录严格解析、权限申请与音频方法桥
│           │   └── LiquidPlaybackService.kt   # Media3 ExoPlayer 宿主与系统媒体通知栏前台服务
│           └── res/                           # 白底黑音符自适应图标、状态栏纯白小图标与启动样式资源
│
├── windows/                                   # Windows 原生宿主工程
│   ├── CMakeLists.txt                         # 顶层 CMake 配置与自动捆绑 rust_core.dll
│   └── runner/
│       ├── main.cpp                           # 强制独立显卡高性能 GPU 偏好、DPI 感知与 COM 初始化
│       ├── flutter_window.cpp / .h            # Win32 无边框拖拽/最小化/最大化/置顶/系统托盘缩入、DWM Acrylic 透视材质与主题同步通道
│       ├── Runner.rc / resource.h             # Windows 版本信息与白底黑音符应用图标绑定
│       └── resources/app_icon.ico             # 多尺寸（16~256 px）Windows 图标文件
│
├── assets/fonts/                              # 静态资源目录
│   └── GoogleSansFlex.ttf                     # Google Sans Flex 可变字体
│
├── docs/                                      # 项目文档与截图
│   ├── DESIGN_SYSTEM.md                       # 视觉规范文档
│   ├── FEATURE_SPEC.md                        # 产品功能规格文档
│   ├── ARCHITECTURE.md                        # 系统架构与安全写回设计文档
│   ├── BUILD_GUIDE.md                         # 环境搭建与构建手册
│   └── screenshots/                           # README 展示截图（01~04 桌面端，05~07 移动端）
│
├── test/                                      # 自动化测试套件
│   ├── lint/superellipse_corners_test.dart    # 超椭圆圆角与自定义矢量图标强制门禁测试
│   ├── widget_test.dart                       # 界面材质、歌词切换、动态取色与 Rust FFI 基础测试
│   ├── phase2_scanner_and_playback_test.dart  # Rust 扫描器、曲库数据库与无损播放集成测试
│   ├── phase3_player_features_and_lyrics_test.dart # 歌单管理、多歌手拆分、LRC 解析与统计视图测试
│   ├── phase4_lookup_translation_and_flac_atomic_test.dart # 火山签名、候选映射与 FLAC 原子写回测试
│   ├── phase5_performance_and_regression_test.dart # 120 Hz 查找性能基准与全页签渲染回归测试
│   ├── ui_baseline_regression_test.dart       # 视觉基线、WCAG AA 对比度与移动端多分辨率回归测试
│   └── bugfix_regression_test.dart            # 多页导航、断点续播重启恢复与目录隔离回归测试
│
├── .agents/skills/ui-work/SKILL.md            # 项目级 UI 规范工作指引
│
└── [本地构建与临时忽略目录，不纳入 Git]
    ├── build/                                 # Flutter / Gradle / CMake 构建产物缓存
    ├── dist/                                  # Release 打包输出（.zip / .apk）
    ├── .dart_tool/                            # Dart 包解析缓存
    └── references/                            # 只读开源设计参考工程（不提交至仓库）
```

---

## 快速开始与编译打包

### 环境要求

- **Flutter SDK**：`3.47+`（Dart `3.10+`）
- **Rust 工具链**：`cargo` + `rustc`（Windows 需 MSVC 工具链；Android 交叉编译需对应 NDK）
- **平台构建环境**：Windows 需 Visual Studio（含 Desktop C++ 开发组件）；Android 需 Android SDK / JDK 17

### 常用开发与验证命令

```powershell
# 1. 运行 Dart 静态分析
flutter analyze

# 2. 运行全部 Flutter 单元、组件与规范门禁测试
flutter test -r compact

# 3. 运行 Rust 核心单元测试（扫描、LRC 解析、FLAC 原子写入与播放测试）
cargo test --manifest-path packages/rust_core/rust/Cargo.toml

# 4. 构建 Windows Release 桌面版
flutter build windows --release

# 5. 构建 Android Release APK
flutter build apk --release
```

---

## 文档索引与致谢

- [DESIGN_SYSTEM.md](docs/DESIGN_SYSTEM.md)：Liquid Glass、超椭圆连续圆角、四级表面明度与动态配色规范
- [FEATURE_SPEC.md](docs/FEATURE_SPEC.md)：完整产品功能规格与交互流程
- [ARCHITECTURE.md](docs/ARCHITECTURE.md)：Flutter / Rust / Kotlin 分层架构、数据库与 FLAC 原子写入设计
- [BUILD_GUIDE.md](docs/BUILD_GUIDE.md)：环境要求、编译运行与已知限制说明

界面布局、交互动效与歌词呈现分别参考汲取了 **FlClash**、**PixelPlayerOSS** 与 **BitChord** 的优秀开源实践。

---

## 开源协议

- 本项目源码采用 **[GNU General Public License v3.0 (GPL-3.0)](LICENSE)** 协议开源：你可以自由使用、研究、修改并分发本软件及其衍生作品，但任何公开发布的修改版或衍生软件也必须以相同的 **GPL-3.0** 协议开放源码，防止闭源换壳商用。
- 内嵌字体 [GoogleSansFlex.ttf](assets/fonts/GoogleSansFlex.ttf)（Copyright Google LLC）遵循 **SIL Open Font License 1.1 (OFL-1.1)**。
