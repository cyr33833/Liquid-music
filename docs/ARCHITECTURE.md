# ARCHITECTURE.md — 系统架构设计、技术选型对比与核心管线规范

> 本文档定义**本地无损音乐播放器（Liquid Player）**的分层架构、目录结构、跨语言职责边界（Flutter/Dart + Rust `flutter_rust_bridge`/`lofty` + Android `Media3` / Desktop `media_kit`）、SQLite/Drift 数据库模型、FLAC 原子写入状态机以及火山引擎翻译 v4 签名与双语对齐算法。

---

## 一、本地环境基线与核心技术选型对比（供拍板确认）

### 1.1 本机开发环境实测基线

经 Phase 0 实测，本机（Windows 11 26H2）工具链状态如下：
- **Flutter / Dart**：`Flutter 3.47.9 (stable)`，`Dart 3.13.7`（位于 `D:\flutter`，已启用 `enable-native-assets`、`enable-android`；`windows-desktop` 当前处于未开启状态，可通过 `flutter config --enable-windows-desktop` 一键开启）。
- **Rust 工具链**：`rustc 1.99.1`，`cargo 1.99.1`（位于 `D:\Rust\.cargo\bin`），已安装编译目标：
  - `x86_64-pc-windows-msvc`
  - `aarch64-linux-android`
  - `x86_64-linux-android`
- **FFI 桥接生成器**：`flutter_rust_bridge_codegen 2.13.0` 已就绪（与参考仓库 `FlClash` 使用的 `2.13.0` 版本完全一致）。
- **C++ / Windows 编译环境**：Visual Studio BuildTools 18（`D:\Microsoft Visual Studio\18\BuildTools`，含 `VC.Tools.x86.x64`）。
- **Android 编译环境**：Android SDK `37.0.0`，Build-Tools `37.0.0`，NDK `27.0.12077973` / `28.2.13676358` / `30.0.16248370`，CMake `3.22.1`，JDK `17.0.21` & Android Studio JBR `21.0.10`，所有协议已签署。

---

### 1.2 架构决策点确认记录（已由用户拍板）

> **拍板结论（2026-11-21）**：
> 1. **工作根目录**：采用**纯英文物理目录** `<workspace>/music/liquid_player`，彻底规避 Windows 下 Gradle / NDK / Cargo / Native Assets 中文路径兼容性问题。
> 2. **目标运行平台**：**Windows 桌面端 + Android 移动端双端**（Phase 1 初始化时执行 `flutter config --enable-windows-desktop` 开启桌面支持）。
> 3. **音频播放引擎（`AudioPlaybackEngine`）**：**Android 原生 Kotlin Media3 服务**（`ExoPlayer` + `MediaLibraryService` + 双实例无缝/交叉淡入淡出）+ **Windows 桌面端 `media_kit` (`libmpv`)**，统一封装于 Dart `AudioPlaybackEngine` 抽象接口后方。
> 4. **曲库扫描、LRC 双语对齐与 FLAC 原子写入核心**：**Rust (`flutter_rust_bridge 2.13.0` + `lofty` + `image`)**，通过 Native Assets (`hook/build.dart`) 接入。

#### 决策点 A：工作目录中文路径防坑方案（已选定：方案 A2 纯英文物理目录）
Windows 下 Gradle / NDK Clang / Rust `cargo` / Flutter Native Assets 在包含非 ASCII 字符（如 `本地音乐播放器`）的路径下极易触发编码崩溃或动态库加载失败。提供两种方案供选择：

| 方案 | 具体做法 | 优点 | 缺点 | 推荐度 |
| :--- | :--- | :--- | :--- | :--- |
| **方案 A1：NTFS 目录联接映射（Junction，推荐）** | 保留桌面上的 `<workspace>/music/本地音乐播放器` 目录不变；创建 NTFS Junction 映射 `<workspace>/music/liquid_player` $\rightarrow$ `本地音乐播放器`，所有编译与 IDE 工程在纯英文路径 `liquid_player` 下执行 | 你在资源管理器中依然直接访问 `本地音乐播放器` 文件夹，同时编译器看到的是 100% 纯英文路径 `liquid_player`，两全其美 | 无 | ⭐⭐⭐⭐⭐ |
| **方案 A2：纯英文物理目录** | 直接将工程建在 `<workspace>/music/liquid_player` | 彻底无中文路径参与 | 桌面文件夹名称变为英文 `liquid_player` | ⭐⭐⭐⭐ |

#### 决策点 B：目标运行平台（Target Platforms）
| 方案 | 覆盖平台 | 说明 |
| :--- | :--- | :--- |
| **方案 B1：Windows 桌面端 + Android 移动端双端（推荐）** | Windows x64 + Android arm64/x86_64 | 发挥 Flutter + Rust `lofty` 跨平台优势；桌面端本地调试极快，Android 端享受完整随身无损听歌体验 |
| **方案 B2：仅 Android 移动端** | Android arm64/x86_64 | 专注移动端 Media3、锁屏控制与手势体验 |
| **方案 B3：仅 Windows 桌面端** | Windows x64 | 专注桌面端 Hi-Fi 本地曲库管理与 FLAC 标签/双语歌词洗版工作流 |

#### 决策点 C：音频播放引擎（`AudioPlaybackEngine` 后端选型）
我们在 Dart 层定义统一的抽象接口 `AudioPlaybackEngine`，屏蔽底层平台差异：

| 方案 | Android 侧实现 | Windows 桌面侧实现 | 优势对比 | 推荐度 |
| :--- | :--- | :--- | :--- | :--- |
| **方案 C1：Android 原生 Kotlin Media3 服务 + 桌面端 `media_kit`（推荐）** | 原生 Kotlin 编写 `LiquidMediaLibraryService`（封装 **AndroidX Media3 ExoPlayer + MediaSession + AudioFocus + 双播放器无缝/交叉淡入淡出**，对标 `PixelPlayerOSS`）通过类型安全的 Pigeon / MethodChannel + EventChannel 与 Flutter 通信 | `media_kit`（基于 `libmpv` C API，原生支持全格式无损 FLAC/WAV/APE/Opus、无缝播放与硬件音频输出） | Android 侧完全掌控 Media3 `ExoPlayer`、音频焦点、蓝牙 AVRCP 歌词/封面推送、锁屏通知栏与均衡器，无第三方 Flutter 包装层滞后问题；桌面端 `libmpv` 解码能力极强 | ⭐⭐⭐⭐⭐ |
| **方案 C2：`just_audio` + `audio_service` + `media_kit`** | 使用社区插件 `just_audio`（底层同样基于 Media3/ExoPlayer）配合 `audio_service` | 使用 `media_kit` | 开发初期样板代码少；但自定义交叉淡入淡出（Dual-Player Crossfade）和底层音频管线定制不如原生 Kotlin Media3 灵活 | ⭐⭐⭐⭐ |

#### 决策点 D：Rust FFI 接入构建方式（`flutter_rust_bridge 2.13.0`）
| 方案 | 实现机制 | 优势对比 | 推荐度 |
| :--- | :--- | :--- | :--- |
| **方案 D1：FRB v2.13 + Native Assets (`hook/build.dart`，对标 FlClash `rust_api`)** | 复用本机已安装的 `flutter_rust_bridge 2.13.0` 与 `flutter_rust_bridge_hooks`，通过 Dart Native Assets 构建钩子在 `flutter run` / `flutter test` / `flutter build` 时自动编译并打包 Rust 动态库 | 无需手写各平台 `CMakeLists.txt` 或 Gradle `cargo-ndk` 脚本，`flutter test` 在主机端直接加载 `rust_core.dll` 运行单元测试，与 FlClash 架构完全同源 | ⭐⭐⭐⭐⭐ |
| **方案 D2：FRB v2.13 + Cargokit 子模块** | 使用 FRB 默认模板自带的 `cargokit`（CMake / Gradle 插件触发 Cargo 编译） | 兼容未开启 `native-assets` 的旧版 Flutter | ⭐⭐⭐⭐ |

---

## 二、总体分层架构与跨语言职责划分

```mermaid
flowchart TB
    subgraph UI_Layer ["1. UI 与动效表现层 (Flutter + Prism UI)"]
        PrismUI["packages/prism_ui\nLiquidGlassHost / SurfaceScope / AppShape(Squircle) / SnapSheet / GooSurface"]
        AppViews["lib/views & lib/widgets\n曲库多维视图 / 全屏双语歌词播放页 / 候选手动选择弹窗 / 火山翻译设置页"]
    end

    subgraph State_Domain ["2. 状态管理与业务编排层 (Riverpod + Drift)"]
        Providers["Riverpod Notifiers & Selectors\nPlaybackController / LibraryScannerAction / MetadataLookupCoordinator / VolcengineTranslator"]
        DriftDB["Drift (SQLite + FTS5)\nsongs / albums / artists / playlists / lyrics_entries / engagements / album_art_themes"]
        SecureStore["Flutter Secure Storage\n火山翻译 AK/SK 加密存储 (Keystore / DPAPI)"]
    end

    subgraph Native_Engines ["3. 跨平台原生引擎层 (Rust FFI + Platform Audio)"]
        RustCore["packages/rust_core (Rust + flutter_rust_bridge 2.13 + lofty + image)\n• 多线程极速目录扫描与音频属性解析\n• LRC/Enhanced-LRC 解析与双语时间戳对齐合并\n• 封面图片缩放压缩与 HCT 主题种子色提取\n• FLAC 原子级临时文件写入 + lofty 回读校验 + 备份替换"]
        AndroidAudio["Android Native (Kotlin + AndroidX Media3)\n• ExoPlayer + FFmpeg 扩展支持\n• DualPlayerEngine 无缝播放 & 智能交叉淡入淡出\n• MediaLibraryService / MediaSession 锁屏 & 蓝牙控制 / AudioFocus"]
        DesktopAudio["Windows Desktop Audio (media_kit / libmpv)\n• 高采样率无损解码 (FLAC/WAV/OGG/AAC/MP3)\n• 无缝队列切换与淡入淡出"]
    end

    subgraph External_APIs ["4. 开放合规元信息与翻译服务 (HTTPS)"]
        LRCLIB["LRCLIB API\n(/api/search, /api/get)"]
        MB["MusicBrainz + Cover Art Archive\n(/ws/2/recording, /release/{id}/front)"]
        Volc["火山引擎机器翻译 OpenAPI v4\n(TranslateText, HMAC-SHA256)"]
    end

    PrismUI --> AppViews
    AppViews --> Providers
    Providers --> DriftDB
    Providers --> SecureStore
    Providers -->|Async FFI / StreamSink| RustCore
    Providers -->|AudioPlaybackEngine Interface| AndroidAudio
    Providers -->|AudioPlaybackEngine Interface| DesktopAudio
    Providers --> LRCLIB
    Providers --> MB
    Providers --> Volc
```

### 跨语言职责边界铁律

| 技术栈 | 核心职责 | 严禁越界行为 |
| :--- | :--- | :--- |
| **Rust (`packages/rust_core` + `lofty` + `image`)** | 1. 并发遍历本地音乐目录（`walkdir` + `rayon`），解析音频容器属性（采样率、位深、比特率、时长、声道）与标签（Vorbis Comments / ID3v2 / MP4 Ilst）；<br>2. 提取并缓存内嵌封面缩略图，计算封面 HCT 主题色种子；<br>3. 解析 LRC / Enhanced LRC，执行双语歌词行对齐与序列化；<br>4. 执行 **FLAC 原子写入**（`METADATA_BLOCK_PICTURE` + `LYRICS` + 通用标签）与 `lofty` 回读完整性验证。 | 不持有 UI 状态，不直接访问平台数据库；所有暴露给 `api/` 的函数均为异步非阻塞或通过 `StreamSink` 流式上报扫描进度。 |
| **Kotlin (`android/` + `AndroidX Media3`)** | 1. 维护前台 `MediaLibraryService` 与 `MediaSession`，处理系统音频焦点（AudioFocus）、耳机拔出暂停、蓝牙 AVRCP 元数据/播放状态同步；<br>2. 管理 `ExoPlayer` 实例，实现无缝播放（Gapless）、双实例交叉淡入淡出（Crossfade）、ReplayGain 音量补偿与均衡器（Equalizer）。 | 不负责曲库目录扫描，不直接修改音频文件标签（所有标签写回统一走 Rust `lofty` 原子管线）。 |
| **Dart (`Flutter` + `Riverpod` + `Drift`)** | 1. 渲染 Liquid Glass 界面、超椭圆组件与 120 Hz 弹簧过渡动画；<br>2. 维护 SQLite (Drift + FTS5) 曲库索引、歌单、收藏、播放队列快照与听歌统计；<br>3. 编排 LRCLIB、MusicBrainz、Cover Art Archive 候选检索与火山翻译 v4 请求。 | **严禁在 UI Isolate 同步执行文件 I/O、大列表全量拷贝、大图解码或音频标签解析**。 |

---

## 三、工程目录结构规范

遵循 `FlClash` 的模块化与分层解耦设计，杜绝循环依赖：

```text
liquid_player/
├── .agents/
│   └── skills/
│       └── ui-work/
│           └── SKILL.md                  # 沉淀自 FlClash 的 Liquid Glass 与 120Hz 帧率规范
├── docs/
│   ├── DESIGN_SYSTEM.md                  # 视觉语言、表面层级、圆角与动效设计系统
│   ├── FEATURE_SPEC.md                   # 功能清单与交互流程规范
│   └── ARCHITECTURE.md                   # 系统架构、数据库与核心技术规范
├── references/                           # 只读参考仓库（.gitignore 忽略，不纳入编译）
│   ├── FlClash/
│   └── PixelPlayerOSS/
├── lint_options.yaml                     # 全局严格 Lint 规则（单引号、尾逗号、child 置后、禁 print）
├── analysis_options.yaml                 # 引用 lint_options.yaml
├── pubspec.yaml
├── packages/
│   ├── prism_ui/                         # 独立 UI 基础组件库（无业务依赖、无 Riverpod 依赖）
│   │   ├── shaders/
│   │   │   ├── liquid_glass.frag         # 液态玻璃折射/色散/边缘高光着色器
│   │   │   └── ink_sparkle.frag          # Android 按压碎光着色器
│   │   └── lib/
│   │       ├── color.dart                # HCT seededColorScheme & 状态色板
│   │       ├── surface.dart              # SurfaceLevel (page/card/block/inset) & SurfaceScope
│   │       ├── shape.dart                # AppCorner / AppRadius / AppShape (RoundedSuperellipseBorder)
│   │       ├── liquid_glass.dart         # LiquidGlassHost / LiquidGlassPane / 三档降级控制
│   │       ├── goo.dart                  # GooSurface 水滴粘连变形
│   │       ├── press_surface.dart        # PressSurface / ElasticPress
│   │       ├── snap_sheet.dart           # 临界阻尼多档位底部弹窗 (MiniPlayer <-> FullPlayer)
│   │       ├── popup.dart                # AnchoredPopupRoute 水滴弹出菜单
│   │       ├── dialog.dart               # AlertDialog (AppCorner.alert = 34)
│   │       ├── typography.dart           # AppTextStyle (Apple Dynamic Type 标尺)
│   │       ├── prism_list.dart           # SliverPrismList 高性能懒加载列表
│   │       └── icons/                    # 24x24 矢量 Glyph 渲染引擎
│   └── rust_core/                        # Flutter Rust Bridge 2.13 FFI 核心包
│       ├── hook/
│       │   └── build.dart                # Native Assets 自动编译钩子
│       ├── flutter_rust_bridge.yaml
│       ├── lib/
│       │   ├── rust_core.dart
│       │   └── src/rust/                 # FRB 自动生成绑定代码（严禁手改）
│       └── rust/
│           ├── Cargo.toml                # 依赖 lofty, image, walkdir, rayon, sha2, tempfile
│           └── src/
│               ├── lib.rs
│               ├── api/                  # 仅放置 FRB 导出的薄接口层
│               │   ├── mod.rs
│               │   ├── scanner.rs        # 并发目录扫描与增量变更检测接口
│               │   ├── metadata.rs       # 音频属性与标签读取、FLAC 原子写入接口
│               │   ├── lyrics.rs         # LRC 解析、双语按行对齐合并与导出接口
│               │   └── artwork.rs        # 封面压缩、缩略图提取与 HCT 主色提取接口
│               └── core/                 # 纯 Rust 核心实现与单元测试
│                   ├── atomic_writer.rs  # 临时文件 -> fsync -> lofty 回读校验 -> 原子替换
│                   ├── flac_tagger.rs    # METADATA_BLOCK_PICTURE 与 Vorbis Comment 注入
│                   ├── lrc_merger.rs     # 结构化时间戳剥离与同时间戳双语 LRC 合成
│                   └── palette.rs        # 专辑封面 Quantizer + Score 提取主题种子色
├── lib/
│   ├── main.dart
│   ├── bootstrap.dart                    # 启动编排（RustLib.init、数据库初始化、播放服务绑定）
│   ├── application.dart                  # ManagerStack 与 PrismApp 挂载
│   ├── common/                           # 纯工具与抽象端口（不依赖具体视图与桌面特定包）
│   ├── models/                           # Freezed 领域模型（Song, Album, Artist, Lyrics, Candidate, Config）
│   ├── database/                         # Drift 数据库定义、DAO 与迁移测试
│   ├── core/
│   │   ├── audio/                        # AudioPlaybackEngine 抽象接口与双端实现
│   │   │   ├── audio_engine.dart
│   │   │   ├── android_media3_engine.dart
│   │   │   └── desktop_media_kit_engine.dart
│   │   ├── lookup/                       # 合规元信息与歌词检索抽象层
│   │   │   ├── lyrics_provider.dart      # LyricsProvider 接口 + LrcLibProvider + LocalLrcProvider
│   │   │   └── metadata_provider.dart    # MetadataProvider 接口 + MusicBrainzCoverArtProvider
│   │   ├── translation/                  # 翻译服务抽象层
│   │   │   ├── translation_provider.dart # TranslationProvider 接口
│   │   │   ├── volcengine_signer.dart    # 火山引擎 OpenAPI v4 HMAC-SHA256 签名器
│   │   │   └── volcengine_provider.dart  # VolcengineTranslateProvider 分批翻译与限流重试
│   │   └── remote/                       # 可选扩展：自托管音乐源接口 (Navidrome / Jellyfin / WebDAV)
│   ├── providers/                        # Riverpod 状态与 Action Notifiers
│   ├── ui/                               # 播放器专属 Glyph 图标、空状态插画、App Scaffold 封装
│   ├── widgets/                          # 业务复用组件（迷你播放条、候选结果卡片、双语歌词行、音质徽标）
│   └── views/                            # 页面视图（Library, NowPlaying, Queue, CandidatePicker, Stats, Settings）
├── android/                              # Android 宿主与 Kotlin Media3 播放服务
└── test/                                 # Widget 测试、数据库测试、签名测试与 Lint 架构守护测试
    └── lint/                             # superellipse_corners_test / typography_test / ui_layering_test
```

---

## 四、数据库表结构设计（Drift / SQLite + FTS5）

对标 `PixelPlayerOSS` 的 `PixelPlayerDatabase` 并针对桌面与移动端统一跨平台使用 **Drift (SQLite3)**：

### 4.1 核心表清单与职责

1. **`songs`（曲目主表）**
   - `id` (`INTEGER PRIMARY KEY AUTOINCREMENT`)
   - `file_path` (`TEXT UNIQUE NOT NULL`) — 规范化绝对路径
   - `parent_dir` (`TEXT NOT NULL`) — 所在父目录路径（建有复合索引加速文件夹树浏览）
   - `file_size` (`INTEGER NOT NULL`)、`file_modified_ms` (`INTEGER NOT NULL`) — 用于增量扫描跳过未变更文件
   - `title` (`TEXT NOT NULL`)、`artist_name` (`TEXT NOT NULL`)、`artist_id` (`INTEGER`)
   - `album_name` (`TEXT NOT NULL`)、`album_id` (`INTEGER`)、`album_artist` (`TEXT`)
   - `artists_json` (`TEXT`) — 多歌手结构化 JSON `[{"id": 1, "name": "...", "isPrimary": true}]`
   - `genre` (`TEXT`)、`track_number` (`INTEGER`)、`disc_number` (`INTEGER`)、`year` (`INTEGER`)
   - `duration_ms` (`INTEGER NOT NULL`)
   - `format` (`TEXT NOT NULL`) — `FLAC`, `MP3`, `WAV`, `AAC`, `M4A`, `OGG`, `OPUS`
   - `sample_rate` (`INTEGER`)、`bit_depth` (`INTEGER`)、`bitrate_kbps` (`INTEGER`)、`channels` (`INTEGER`)
   - `replaygain_track_db` (`REAL`)、`replaygain_album_db` (`REAL`)
   - `artwork_hash` (`TEXT`)、`artwork_cache_path` (`TEXT`) — 本地缩略图缓存路径
   - `has_embedded_lyrics` (`BOOLEAN DEFAULT 0`)、`has_bilingual_lyrics` (`BOOLEAN DEFAULT 0`)
   - `is_favorite` (`BOOLEAN DEFAULT 0`) — 由 `favorites` 表触发器自动同步
   - `source_type` (`INTEGER DEFAULT 0`) — `0=LOCAL`, `5=NAVIDROME`, `6=JELLYFIN`, `7=WEBDAV`
   - `mb_recording_id` (`TEXT`)、`mb_release_id` (`TEXT`)、`mb_artist_id` (`TEXT`)
   - `date_added_ms` (`INTEGER NOT NULL`)

2. **`songs_fts`（FTS5 全文检索虚拟表）**
   - 使用 SQLite `fts5(title, artist_name, album_name, lyrics_text, content='songs', content_rowid='id', tokenize='unicode61')`。
   - 通过 `AFTER INSERT / UPDATE / DELETE` 触发器实时同步，支持毫秒级中英日韩歌名、歌手与歌词内容检索。

3. **`albums`（专辑聚合表）& `artists`（歌手聚合表）& `song_artist_cross_ref`（多对多关联表）**
   - `albums`: `id`, `title`, `artist_name`, `year`, `track_count`, `artwork_cache_path`, `seed_color_argb`
   - `artists`: `id`, `name`, `normalized_name`, `track_count`, `album_count`, `avatar_cache_path`
   - `song_artist_cross_ref`: `(song_id, artist_id, is_primary)` 复合主键

4. **`lyrics_entries`（歌词与双语缓存表）**
   - `song_id` (`INTEGER PRIMARY KEY REFERENCES songs(id) ON DELETE CASCADE`)
   - `raw_lrc` (`TEXT NOT NULL`) — 完整 LRC 内容（若已翻译则为合并后的同时间戳双语 LRC）
   - `is_synced` (`BOOLEAN NOT NULL`) — 是否含时间轴
   - `is_bilingual` (`BOOLEAN NOT NULL`) — 是否包含双语译文行
   - `source` (`TEXT NOT NULL`) — `embedded` / `local_file` / `lrclib` / `volcengine_bilingual`
   - `lrclib_id` (`INTEGER`)、`updated_at_ms` (`INTEGER NOT NULL`)

5. **`album_art_themes`（封面动态配色缓存表）**
   - `artwork_hash` (`TEXT PRIMARY KEY`)
   - `seed_color_argb` (`INTEGER NOT NULL`)
   - `light_primary_argb` (`INTEGER NOT NULL`)、`dark_primary_argb` (`INTEGER NOT NULL`)

6. **`playlists` & `playlist_songs`（自建歌单表）**
   - `playlists`: `id`, `name`, `description`, `cover_path`, `created_at_ms`, `updated_at_ms`
   - `playlist_songs`: `playlist_id`, `song_id`, `sort_order`（使用浮点或步进索引支持 `O(1)` 拖拽重排）

7. **`favorites`（收藏表）& `song_engagements` / `playback_history`（听歌统计与历史表）**
   - `song_engagements`: `song_id`, `play_count`, `total_play_duration_ms`, `last_played_at_ms`
   - `playback_history`: `id`, `song_id`, `played_at_ms`, `listened_duration_ms`（支撑按周/月/年统计回顾）

8. **`scan_directories`（扫描目录与过滤规则表）**
   - `path` (`TEXT PRIMARY KEY`), `is_excluded` (`BOOLEAN DEFAULT 0`), `last_scanned_ms` (`INTEGER`)

---

## 五、FLAC 原子写入与完整性校验架构（Rust `lofty`）

> **数据安全铁律**：用户的本地无损音频是核心资产，任何标签、封面或双语歌词写回操作**严禁原地直接截断覆盖原文件**，必须通过“同目录临时文件 -> 磁盘刷写 `fsync` -> `lofty` 独立回读验证 -> 可选备份 -> 原子重命名替换”五步事务管线。

```mermaid
stateDiagram-v2
    [*] --> PreCheck: 接收 FlacWriteRequest (目标路径, 新封面, 双语LRC, 标签变更)
    PreCheck --> PrepareImage: 校验原文件存在、可读、魔数=="fLaC" 且剩余磁盘空间 >= 2.2x 原文件大小
    PrepareImage --> StageTempFile: 若启用封面优化，在内存缩放至 <=1200x1200 并编码 JPEG/PNG，构造 METADATA_BLOCK_PICTURE
    StageTempFile --> WriteAndFsync: 在原文件同级目录创建 <name>.<pid>.<ts>.tmp 并完整拷贝原文件
    WriteAndFsync --> ReadBackVerify: 使用 lofty 修改 tmp 文件的 VorbisComments(LYRICS等) 与 Picture 块，调用 File::sync_all()
    ReadBackVerify --> BackupOriginal: 重新调用 lofty::read_from_path(&tmp_path) 独立回读校验
    ReadBackVerify --> RollbackCleanup: 回读失败 / 音频时长或采样率变化 / LYRICS或Picture不一致
    BackupOriginal --> AtomicReplace: 若开启备份，复制原文件为 <name>.bak
    AtomicReplace --> ExportLrcFile: 调用 std::fs::rename(&tmp_path, &original_path) (Windows 使用 MoveFileExW MOVEFILE_REPLACE_EXISTING)
    ExportLrcFile --> UpdateDBIndex: 若勾选「导出同名 .lrc」，原子写入 <stem>.lrc
    UpdateDBIndex --> [*]: 通知 Dart 刷新 SQLite 索引、清除封面缓存并触发 UI 重绘
    RollbackCleanup --> [*]: 删除 .tmp 文件，原文件 100% 毫发无损，返回详细错误码
```

### 5.1 `lofty` FLAC 写入细节与防坑设计

1. **格式精准定位**：
   - 先通过文件头魔数（Magic Bytes `66 4C 61 43` = `"fLaC"`）确认容器真实格式，防止后缀名被误改为 `.flac` 的 MP3/OGG 文件因按错误格式写回而损坏（借鉴 `PixelPlayerOSS` `SongMetadataEditor.detectContainerFormat` 经验）。
2. **Vorbis Comment 双语歌词写入**：
   - 获取或创建 `TagType::VorbisComments`；
   - 将合并后的双语 LRC 字符串（UTF-8 NFC 规范化，确保不含 `\uFFFD` 乱码替换符）写入标准键 `"LYRICS"`（同时清理旧的 `"UNSYNCEDLYRICS"` 冲突键以保证各播放器读取一致）。
3. **`METADATA_BLOCK_PICTURE` 封面写入**：
   - 使用 `lofty::picture::Picture::new_unchecked`（或 `Picture::from_reader`）设置 `PictureType::CoverFront`、MIME 类型（`image/jpeg` 或 `image/png`）、宽高与色彩深度信息；
   - 先移除已有的 `PictureType::CoverFront` 块，再插入新封面块，避免多次编辑导致 FLAC 头部无限膨胀。
4. **`lofty` 独立回读校验（Read-Back Verification）**：
   - 在临时文件 `.tmp` 写入并 `sync_all()` 后，**重新打开该 `.tmp` 文件**执行 `Probe::open(&tmp_path)?.read()?`：
     - 校验 `properties().duration()`、`sample_rate()`、`bit_depth()`、`channels()` 与写入前原文件完全一致（确保音频帧数据区未被破坏）；
     - 校验回读出的 `LYRICS` 文本与传入的双语 LRC 逐字符相等；
     - 校验回读出的 `CoverFront` 图片字节哈希与待写入图片一致。
   - **只有上述三项断言全部通过，才允许执行 `MoveFileExW` / `rename` 替换原文件**。

---

## 六、火山引擎翻译 API 签名算法与双语对齐设计

### 6.1 火山引擎 OpenAPI v4 (`HMAC-SHA256`) 签名规范

火山机器翻译接口规格：
- **Endpoint**：`https://translate.volcengineapi.com`
- **Query 参数**：`Action=TranslateText&Version=2020-06-01`
- **Service & Region**：`Service = "translate"`，`Region = "cn-north-1"`
- **Request Body (JSON)**：
  ```json
  {
    "SourceLanguage": "auto",
    "TargetLanguage": "zh",
    "TextList": ["Here comes the sun", "And I say it's all right"]
  }
  ```
- **签名计算步骤（`VolcengineSigner`）**：
  1. **时间戳**：取当前 UTC 时间格式化为 `X-Date`（ISO8601 基本格式 `YYYYMMDD'T'HHMMSS'Z'`），取前 8 位作为 `ShortDate`（`YYYYMMDD`）。
  2. **Payload 哈希**：计算请求体 JSON 字节流的 SHA-256 十六进制小写摘要 `X-Content-Sha256 = Hex(SHA256(body))`。
  3. **构造规范请求（`CanonicalRequest`）**：
     ```text
     POST
     /
     Action=TranslateText&Version=2020-06-01
     content-type:application/json; charset=utf-8
     host:translate.volcengineapi.com
     x-content-sha256:<X-Content-Sha256>
     x-date:<X-Date>

     content-type;host;x-content-sha256;x-date
     <X-Content-Sha256>
     ```
  4. **构造待签名字符串（`StringToSign`）**：
     ```text
     HMAC-SHA256
     <X-Date>
     <ShortDate>/cn-north-1/translate/request
     <Hex(SHA256(CanonicalRequest))>
     ```
  5. **派生签名密钥（`SigningKey`）**：
     $$\begin{aligned}
     k_{\text{Date}} &= \text{HMAC-SHA256}(\text{UTF8}(SK),\ \text{ShortDate}) \\
     k_{\text{Region}} &= \text{HMAC-SHA256}(k_{\text{Date}},\ \text{"cn-north-1"}) \\
     k_{\text{Service}} &= \text{HMAC-SHA256}(k_{\text{Region}},\ \text{"translate"}) \\
     k_{\text{Signing}} &= \text{HMAC-SHA256}(k_{\text{Service}},\ \text{"request"}) \\
     \text{Signature} &= \text{Hex}(\text{HMAC-SHA256}(k_{\text{Signing}},\ \text{StringToSign}))
     \end{aligned}$$
  6. **组装 `Authorization` 请求头**：
     ```text
     Authorization: HMAC-SHA256 Credential=<AK>/<ShortDate>/cn-north-1/translate/request, SignedHeaders=content-type;host;x-content-sha256;x-date, Signature=<Signature>
     ```

### 6.2 结构化 LRC 时间戳剥离与双语回填对齐算法

为确保翻译前后时间轴 100% 零偏移，严禁将带 `[mm:ss.xx]` 的整行文本直接丢给翻译接口：

```mermaid
flowchart LR
    RawLRC["原始 LRC 文本"] --> Parser["1. Rust LrcParser"]
    Parser --> StructDoc["结构化 LrcDocument\n• headers: [ti, ar, al, offset]\n• lines: Vec<LrcTimedLine>"]
    StructDoc --> Filter["2. 提取待翻译纯文本队列\n跳过空行/纯伴奏符号/已有译文行\n记录映射表 batch_idx -> line_idx"]
    Filter --> Batcher["3. Volcengine 分批请求\n每批 <= 16 行 & <= 5000 字符\n并发度=2 + 429退避重试"]
    Batcher --> Aligner["4. 按 batch_idx -> line_idx 严格回填\n校验返回行数 == 请求行数"]
    Aligner --> Serializer["5. 双语 LRC 序列化器\n输出同时间戳双行:\n[mm:ss.xx] 原文\n[mm:ss.xx] 译文"]
```

- **多时间戳行展开与保序**：若原 LRC 存在复用行如 `[00:15.00][01:45.00]Chorus line`，解析阶段先展开并按时间戳排序为两条独立时间轴记录，去重翻译后再按各自时间戳分别输出双语行。
- **逐字标签（Enhanced LRC `<mm:ss.xx>`）兼容**：若原文包含 `<00:12.10>Here <00:12.40>comes`，原文行保留完整逐字标签以供卡拉 OK 逐字高亮，同时剥离标签提取纯文本 `"Here comes"` 送入火山翻译，生成的译文行冠以该行的主起始时间戳 `[00:12.10]译文`。
- **已有双语识别与防重复翻译**：若检测到同一时间戳已存在两行文本，自动识别第一行为原文、第二行为既有译文；用户选择“重新翻译”时仅替换第二行译文，绝不叠加出第三行。

---

## 七、分阶段验收与测试保障体系

1. **架构与视觉静态守门测试（`test/lint/`）**：
   - `superellipse_corners_test.dart`：扫描 `lib/` 拦截任何 `RoundedRectangleBorder`、`ClipRRect`、`BoxDecoration(borderRadius:)`、`StadiumBorder`。
   - `ui_layering_test.dart`：确保 `packages/prism_ui` 零业务依赖，`lib/ui/` 不直接读取全局单例。
2. **Rust 核心单元测试（`cargo test`）**：
   - 测试 LRC 解析、多时间戳展开、双语合并与幂等重译；
   - 使用内存生成的合法最小 FLAC 音频帧样本测试 `atomic_writer`：验证 `METADATA_BLOCK_PICTURE` 与 `LYRICS` 写入后回读一致、音频帧 CRC/MD5 不变，以及模拟写入中途失败时原文件 100% 不受损。
3. **Dart / Widget 单元测试（`flutter test`）**：
   - 火山翻译 v4 签名器固定向量测试（验证 `CanonicalRequest` 与 `HMAC-SHA256` 输出与官方标准向量一致）；
   - Liquid Glass 三档降级开关（`Ultra` / `Standard` / `None`）及候选手动选择弹窗的交互状态测试。
