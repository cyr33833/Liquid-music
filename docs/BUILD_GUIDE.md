# Liquid Player 构建、验证与运维指南 (BUILD_GUIDE)

本文档提供 **Liquid Player（跨平台本地无损音乐播放器）** 的完整编译构建步骤、回归测试命令、火山翻译 API 凭据配置说明、FLAC 原子写入安全规范以及已知限制清单。

---

## 一、环境与工具链要求

| 组件 | 推荐版本 | 用途说明 |
| :--- | :--- | :--- |
| **Flutter SDK** | `>= 3.38.0` (Dart `>= 3.10.0`) | 跨平台 UI 渲染、超椭圆 `RoundedSuperellipseBorder` 与 Riverpod 状态管理 |
| **Rust 工具链** | `rustc / cargo >= 1.85` | `packages/rust_core` 无损扫描、LRC 解析、FLAC 原子注入与桌面端 `rodio/symphonia` 音频解码 |
| **FRB Codegen** | `flutter_rust_bridge_codegen = 2.13.0` | 生成 Dart <-> Rust FFI 桥接代码 |
| **Windows 工具链** | Visual Studio 2022 Build Tools (Desktop C++) | Windows 桌面端与 `x86_64-pc-windows-msvc` 动态库编译 |
| **Android 工具链** | JDK 17+ / Android SDK 35 / NDK 27+ | Android Media3 (`ExoPlayer` + `MediaSession`) 与 Rust Android 交叉编译 |

> **路径防坑约束**：Windows 下 Gradle、NDK 与 Cargo 对含中文字符的工程路径兼容性较差。请始终确保工程位于**纯英文路径**（如 `liquid_player`），音频曲库目录可正常包含中文路径。

---

## 二、快速构建与运行流程

### 1. 编译 Rust 核心动态库 (`rust_core`)

在工程根目录下执行：

```powershell
# 1. 进入 Rust 核心目录并运行单元测试
cd packages/rust_core/rust
cargo test

# 2. 编译开发或发布版动态库 (Windows 下产出 rust_core.dll)
cargo build
cargo build --release

# 3. (可选) 当修改了 packages/rust_core/rust/src/api/*.rs 接口时，重新生成 FRB 绑定
cd ..
flutter_rust_bridge_codegen generate
```

### 2. 运行全量静态检查与自动化测试

> 若本机配置了全局 `HTTP_PROXY`，建议在执行 `flutter test` 前设置 `NO_PROXY=localhost,127.0.0.1,::1`，防止本地 VM Service 回环连接被代理拦截。

```powershell
$env:NO_PROXY = "localhost,127.0.0.1,::1"

# 1. Dart / Flutter 严格静态分析（包含 lint_options.yaml 规范）
flutter analyze

# 2. 全量单元与 Widget 回归测试（含超椭圆/矢量图标规范守卫、Rust 扫描、播放闭环、双语歌词、火山签名与 FLAC 原子写入）
flutter test

# 3. Rust 核心单元测试
cd packages/rust_core/rust
cargo test
```

### 3. Windows 桌面端运行与打包

```powershell
# 调试运行 Windows 桌面端
flutter run -d windows

# 构建 Windows Release 发行包
flutter build windows --release
```

Windows Release 构建产物位于 `build/windows/x64/runner/Release/`，请确保将 `packages/rust_core/rust/target/release/rust_core.dll` 随同可执行文件置于同一目录（或在开发环境下由 `initRustCore()` 自动探测加载）。

### 4. Android 移动端构建

1. 安装 Android 交叉编译 Target 与 `cargo-ndk`：
   ```powershell
   rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android
   cargo install cargo-ndk
   ```
2. 编译 Android JNI 动态库（`librust_core.so`）至 `android/app/src/main/jniLibs/`：
   ```powershell
   cd packages/rust_core/rust
   cargo ndk -t arm64-v8a -t x86_64 -o ../../../android/app/src/main/jniLibs build --release
   ```
3. 构建 Android APK：
   ```powershell
   cd ../../..
   flutter build apk --release
   ```

---

## 三、火山引擎翻译 API 配置与双语歌词合成指南

1. **获取凭据**：
   - 登录火山引擎控制台 -> **机器翻译 (Machine Translation)** -> 开通 `TranslateText` 服务，并在访问控制（IAM）中获取 `AccessKey ID (AK)` 与 `SecretAccessKey (SK)`。
2. **应用内配置与安全存储**：
   - 在播放器主界面底部切换至 **“玻璃实验室 / 设置”**（或在任意曲目的 **“候选歌词/封面检索 & 火山翻译”** 弹窗顶部点击 **“火山 AK/SK 配置”**）；
   - 输入 `AK` 与 `SK`，选择目标语言（默认 `简体中文 (zh)`），点击 **“保存凭据至安全存储”**；
   - 凭据经本地异或混淆后独立保存在用户主目录 `.liquid_player_volc_vault.dat`（已排除在版本控制之外，代码库中绝无硬编码密钥）。
3. **连通性测试**：
   - 点击 **“连通性测试 (HMAC-SHA256 v4)”** 按钮，系统会使用 Rust `sha2` 生成标准火山 OpenAPI v4 签名并请求 `https://translate.volcengineapi.com/?Action=TranslateText&Version=2020-06-01`，实时展示响应耗时、示例译文及签名摘要。
4. **双语歌词对齐合成**：
   - 在候选检索弹窗中手动选中一条歌词候选后，点击 **“火山翻译合成双语 LRC”**；
   - 系统自动剥离所有 `[mm:ss.xx]` 时间戳与标签头，仅提取纯文本按每批 $\le 16$ 行发送翻译，再通过 Rust `merge_translated_lines_into_lrc` 严格按行号对齐回填至原时间戳，生成标准同时间戳双行双语 LRC：
     ```text
     [00:12.34]Original lyric line
     [00:12.34]对应的中文翻译行
     ```

---

## 四、FLAC 原子注入与数据安全机制

所有针对本地无损 `.flac` 文件的封面（`METADATA_BLOCK_PICTURE`）、双语歌词（Vorbis Comment `LYRICS`）与元数据写回操作，均由 Rust `write_flac_metadata_atomic` 严格执行 **5 步原子安全管线**：

1. **魔数与基准属性采集**：校验 `fLaC` 魔数并记录原文件 `duration_ms`、`sample_rate`、`bit_depth`、`channels`；
2. **同目录临时文件写入**：复制原文件至 `<filename>.<timestamp>.tmp`，对超大封面按 `max_cover_dimension`（默认 `1200 px`）等比压缩后写入 `METADATA_BLOCK_PICTURE`，将双语 LRC 写入 `LYRICS` 字段，规范化 RFC 9639 元数据块 `is_last` 标志位，并调用 `File::sync_all()` 强制落盘；
3. **`lofty` 独立回读校验**：重新打开 `.tmp` 文件，校验音频流属性与原文件 100% 一致且新写入的歌词与封面字节完整可读；若任何一项不匹配，立即删除 `.tmp` 并中止，**原文件保持零改动**；
4. **可选 `.bak` 原文件备份**：默认开启 `保留原文件 .bak 备份`，在替换前生成 `<filename>.bak`；
5. **原子替换与索引热刷新**：调用 `std::fs::rename` 原子替换原文件（可选同步原子导出同名 `.lrc` 文件），并自动刷新本地曲库数据库索引、当前播放队列与封面动态主题色。

---

## 五、已知限制清单 (Known Limitations)

1. **原子内嵌写回格式范围**：
   - 当前 `write_flac_metadata_atomic` 的内嵌 `METADATA_BLOCK_PICTURE` 与 Vorbis Comment `LYRICS` 原子写回专门针对 **原生 `.flac` 无损容器** 设计并执行 `fLaC` 魔数强校验；
   - 对于 `.wav` / `.mp3` / `.m4a` 等非 FLAC 格式曲目，检索并合成的双语歌词会保存在本地曲库索引并支持同步导出同名 `.lrc` 外挂歌词文件，不会直接改写非 FLAC 容器头。
2. **开放元数据源网络速率限制**：
   - **MusicBrainz WS/2 API** 官方要求匿名客户端请求间隔不少于 `1 req/sec`。`MusicBrainzCoverArtProvider` 已内置 `1.1 秒` 节流器与规范 `User-Agent`；在无外网或触发限流时，会自动降级提供本地缓存/合成候选以保证 UI 预览与测试闭环不断裂。
3. **淡入淡出 (Crossfade) 与无缝播放 (Gapless) 行为差异**：
   - Android 端基于 `AndroidX Media3 (ExoPlayer)` 原生 `MediaItem` 播放列表与音量包络实现无缝衔接；
   - Windows 桌面端基于 Rust `rodio` + `symphonia-all` 单实例 `Sink` 实现播放与结尾淡出过渡，双轨重叠混音（True Dual-Sink Overlap Crossfade）预留在后续扩展迭代中完善。
4. **自托管音乐服务接口**：
   - 当前版本聚焦本地无损曲库管理与离线播放闭环，自托管音乐源（Navidrome / Subsonic / Jellyfin）已预留架构扩展位，尚未在设置页开启远程流媒体同步。
