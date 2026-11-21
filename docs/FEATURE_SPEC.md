# FEATURE_SPEC.md — 功能规格说明书与核心交互流程

> 本文档对标参考仓库 `PixelPlayerOSS` 的离线播放器功能矩阵与架构实践，并结合用户专属需求（**FlClash Liquid Glass 视觉适配、LRCLIB / MusicBrainz 候选列表手动选择机制、火山引擎翻译 API 双语歌词管线、Rust `lofty` FLAC 原子级封面/双语歌词安全注入**）制定完整的功能与交互规范。

---

## 一、功能全景矩阵（Feature Matrix）

| 模块分类 | 核心子功能 | 优先级 / 交付阶段 | 对标与技术实现要点 |
| :--- | :--- | :--- | :--- |
| **1. 本地曲库与浏览** | 多格式无损/有损扫描（`FLAC`, `WAV`, `MP3`, `AAC`, `M4A`, `OGG`, `Opus`） | P0 / Phase 2 | Rust `lofty` + `walkdir`/`ignore` 多线程并发扫描，提取采样率、位深、码率、时长、内嵌歌词与封面哈希 |
| | 多维度分类视图：歌曲、专辑、歌手、流派、文件夹树 | P0 / Phase 2–3 | 支持多歌手分隔符解析（`/`、`;`、`feat.`）、专辑艺术家归并、文件夹层级浏览与目录黑名单过滤 |
| | 自建歌单（Playlists）、M3U 导入导出、我的收藏（Favorites） | P0 / Phase 3 | SQLite 触发器同步收藏状态，歌单支持拖拽排序与封面拼贴（Collage） |
| | 最近播放（Recently Played）、听歌统计与回顾（Stats & Recap） | P1 / Phase 3 | 记录完播次数、累计听歌时长、按日/周/月/全部时间维度的 Top 歌曲/歌手/专辑排行 |
| | 全文极速检索（Full-Text Search） | P0 / Phase 3 | SQLite FTS5 虚拟表（标题、歌手、专辑、歌词全文索引）+ 分类过滤胶囊 + 搜索历史 |
| **2. 播放控制与音频引擎** | 播放队列管理（拖拽重排、下一首播放、滑动入队、撤销移除、断点持久化） | P0 / Phase 2–3 | 独立队列快照表，重启 App 自动恢复上次队列、播放索引与毫秒级进度 |
| | 无缝播放（Gapless Playback）与智能淡入淡出（Crossfade） | P0 / Phase 2–3 | Android 原生 Media3 ExoPlayer 预加载双轨缓冲 + 可配置 `0~12s` 交叉淡入淡出；桌面端 `media_kit` 无缝队列 |
| | 循环模式（列表循环/单曲循环/不循环）、随机打乱（Shuffle）、倍速播放 | P0 / Phase 2–3 | 保持原始队列与随机洗牌队列双视图，随时退回原序 |
| | 睡眠定时器（Sleep Timer）与 ReplayGain 响度均衡 | P1 / Phase 3 | 支持定时分钟数及“播完当前曲目后暂停”，支持末尾平缓音量渐隐；读取 Track/Album ReplayGain 标签自动补偿增益 |
| | 专辑封面动态主题色提取（Dynamic HCT Palette） | P0 / Phase 2 | 从当前封面提取 HCT 种子色，驱动全屏播放页光晕、进度条与主题强调色平滑呼吸切换 |
| **3. 歌词展示与双语视图** | 实时滚动同步歌词（Synced LRC / 逐字 Enhanced LRC / 纯文本） | P0 / Phase 3 | 临界阻尼弹簧居中滚动、点击任意歌词行跳转播放进度（Seek to Line）、手动滑动防打断保护 |
| | **三态歌词显示切换：仅原文 / 仅译文 / 双语对照** | P0 / Phase 3 | 播放页与设置页一键切换；双语模式下相同时间戳的“原文+译文”自动聚合成双行主副排版 |
| **4. 合规检索与候选手动选择** | **LRCLIB 开放歌词检索** + 本地 `.lrc` 文件导入 | P0 / Phase 4 | 抽象 `LyricsProvider` 接口，支持智能清洗歌名/罗马音容错检索与手动关键词搜索 |
| | **MusicBrainz + Cover Art Archive 元数据/封面检索** + 本地图片裁剪导入 | P0 / Phase 4 | 抽象 `MetadataProvider` 接口，遵循 MusicBrainz User-Agent 与 `1.1s` 速率限制规范 |
| | **强制候选列表手动选择与预览机制（严禁静默覆盖）** | P0 / Phase 4 | 弹窗展示所有候选结果的**来源、歌名、歌手、专辑、时长偏差徽标、封面缩略图、时间轴类型**，手动选中并预览后才执行写入 |
| **5. 火山翻译双语歌词管线** | 抽象 `TranslationProvider` + 默认 **`VolcengineTranslateProvider`** | P0 / Phase 4 | 标准火山引擎 OpenAPI v4 HMAC-SHA256 签名，支持源语言自动检测与目标语言（默认中文 `zh`）配置 |
| | **安全凭据管理 + 连通性测试按钮** | P0 / Phase 4 | AK/SK 严禁硬编码；设置页提供安全输入框、本地加密存储（Keystore / DPAPI）与一键连通性测试 |
| | 结构化 LRC 时间戳剥离 -> 分批纯文本翻译 -> 行号严格对齐回填 | P0 / Phase 4 | 输出标准同时间戳双行 LRC（`[mm:ss.xx] 原文\n[mm:ss.xx] 译文`），完整保留头部标签与空行时间轴 |
| **6. FLAC 原子级安全写回** | Rust `lofty` 写入 FLAC `METADATA_BLOCK_PICTURE` 与 Vorbis Comment `LYRICS` | P0 / Phase 4 | 支持封面分辨率/体积可选压缩（如限制最大边长 `1200px` / JPEG 质量 `88%`），可选同时导出同名 `.lrc` 文件 |
| | **原子写入铁律：写临时文件 -> `lofty` 回读校验 -> 备份/替换原文件 -> 刷新索引** | P0 / Phase 4 | 任何一步校验失败立即回滚并清理临时文件，100% 保证本地无损音频流零损坏 |
| **7. 自托管曲库扩展（可选）** | 预留 `RemoteLibrarySource` 接口（Navidrome/Subsonic、Jellyfin、WebDAV） | P2 / 扩展预留 | 统一 `SourceType`（`LOCAL=0`, `NAVIDROME=5`, `JELLYFIN=6`, `WEBDAV=7`），支持曲库同步、流式播放与离线缓存下载 |

---

## 二、核心页面与导航结构

### 2.1 响应式导航框架（Desktop vs Mobile）

- **移动端（宽度 $< 640\text{ dp}$）**：
  - 底部采用 **Liquid Glass 悬浮导航栏（`NavigationDock`）**，包含 4 个主目的地：`曲库 (Library)`、`歌单 (Playlists)`、`统计 (Stats)`、`设置 (Settings)`。
  - 悬浮导航栏上方停靠 **Liquid Glass 迷你播放条（`FloatingMiniPlayer`）**：展示圆角封面缩略图（`AppCorner.md`）、滚动歌名/歌手、播放/暂停与下一首按钮，底部边缘内嵌极细播放进度指示线；支持左右滑动切歌、向上拖拽无缝展开为**全屏播放页（`NowPlayingSheet`）**。
- **桌面端（宽度 $\ge 640\text{ dp}$）**：
  - 左侧采用 **Window Chrome 侧边导航栏（`Sidebar`）**（可选开启 Windows 11 Mica / Blur 半透明材质），顶部为无边框自定义窗口标题栏（含折叠侧边栏、全局搜索快捷键 `Ctrl+K`、最小化/最大化/关闭按钮）。
  - 底部或右侧悬浮 **Liquid Glass 播放控制坞（Desktop Player Dock）**，点击封面或歌词按钮以流畅的弹簧动画展开全屏双栏播放视图（左栏大封面+音质徽标+控制区，右栏实时双语滚动歌词/播放队列）。

### 2.2 曲库多维浏览视图（Library Tabs）

曲库页顶部提供可横向滑动的紧凑分段胶囊（`ChoiceChips`）：
1. **歌曲（Songs）**：展示曲库全部曲目，右侧配备快速字母/拼音索引滑块（`ExpressiveScrollBar`），顶部支持按“添加时间 / 歌名 / 歌手 / 专辑 / 时长 / 采样率”排序及“一键随机播放全部”。
2. **专辑（Albums）**：自适应超椭圆网格卡片（`AppCorner.lg`），展示高清专辑封面、专辑名、艺术家与曲目数/年份。
3. **歌手（Artists）**：支持多艺术家智能拆分（例如 `周杰伦 / 费玉清` 自动关联至两位独立歌手详情页，同时保留原曲显示），详情页汇总该歌手的所有专辑与热门单曲。
4. **流派（Genres）**：按流派标签聚合，配备基于流派名称哈希的柔和色彩徽标。
5. **文件夹（Folders）**：真实文件系统层级树浏览，支持在设置中配置“扫描根目录列表”与“排除目录规则（黑名单 / `.nomedia`）”。
6. **收藏与历史（Favorites & Recently Played）**：快速访问红心曲目与按时间轴分组的最近播放记录。

---

## 三、关键业务交互流程详述

### 3.1 合规歌词/封面/元数据检索与“候选列表手动选择”流程

> **核心原则**：绝不后台静默篡改用户的本地音频文件或歌词！所有网络匹配均由用户主动触发，并展示完整的候选对比列表供用户手动挑选、预览和确认。

```mermaid
sequenceDiagram
    actor User as 用户
    participant UI as 播放页 / 标签编辑页
    participant Sheet as 候选检索弹窗 (CandidatePickerSheet)
    participant Engine as 检索协调器 (LookupCoordinator)
    participant LRC as LRCLIB API
    participant MB as MusicBrainz + Cover Art Archive

    User->>UI: 点击「匹配歌词 / 封面 / 元数据」
    UI->>Sheet: 打开检索 Sheet（预填清洗后的 歌名/歌手/专辑，可手动修改）
    Sheet->>Engine: 并发请求 LyricsProvider & MetadataProvider
    par 歌词检索
        Engine->>LRC: GET /api/search?track_name=...&artist_name=...
        LRC-->>Engine: 返回多条候选歌词记录 (含 plainLyrics / syncedLyrics / duration)
    and 元数据与封面检索
        Engine->>MB: GET /ws/2/recording?query=recording:... AND artist:...
        MB-->>Engine: 返回 Recording & Release 列表 (含 MBID, 发行年份, 时长)
        Engine->>MB: 拼接 Cover Art Archive 缩略图 URL (/release/{id}/front-250)
    end
    Engine-->>Sheet: 汇总并按匹配度 & 时长差排序候选列表
    Sheet-->>User: 展示候选结果卡片列表（来源、歌名、歌手、专辑、时长差异 Δ、封面缩略图、是否含时间轴）
    User->>Sheet: 点击某一条候选结果
    Sheet-->>User: 展开预览面板（完整歌词时间轴预览 / 高清封面大图预览 / 字段变更对比）
    opt 用户需要双语歌词
        User->>Sheet: 点击「使用火山翻译生成双语歌词」
        Sheet-->>User: 实时调用火山翻译并预览合并后的 [mm:ss.xx] 原文/译文 双语 LRC
    end
    User->>Sheet: 勾选写入项（封面 / 双语歌词 / 基础标签 / 导出同名 .lrc）并点击「确认写入」
    Sheet->>UI: 调用 Rust lofty 执行 FLAC 原子写入并刷新曲库缓存
```

#### 候选列表卡片必显字段规范：
每一条候选结果卡片（`CandidateResultCard`，采用 `SurfaceLevel.block` 与 `AppCorner.lg`）必须清晰呈现以下 7 项信息：
1. **来源徽标（Source Badge）**：如 `LRCLIB`、`MusicBrainz`、`Cover Art Archive`、`本地导入`。
2. **匹配歌名（Title）** 与版本备注（Disambiguation，如 `Live`、`Remastered`）。
3. **歌手与专辑（Artist · Album）** 及发行年份（如 `2004`）。
4. **时长对比与差异徽标（Duration & Delta Badge）**：
   - 展示格式：`候选时长 (Δ 差值)`，例如 `04:15 (Δ +0.3s)`。
   - 着色规则：
     - $|\Delta| \le 2.0\text{ s}$：绿色 `successContainer`（时间轴高度吻合）；
     - $2.0\text{ s} < |\Delta| \le 5.0\text{ s}$：橙色 `warningContainer`（可能存在前奏/尾奏微小偏移）；
     - $|\Delta| > 5.0\text{ s}$：红色 `errorContainer`（警示版本可能不同）。
5. **封面缩略图（Cover Thumbnail）**：$56 \times 56\text{ dp}$ 超椭圆缩略图，加载完成后标注分辨率或尺寸标签。
6. **歌词时间轴属性徽标（Lyrics Sync Badge）**：
   - `逐字时间轴 (Enhanced LRC)` / `逐行时间轴 (Synced LRC)`（主色高亮徽标）
   - `纯文本歌词 (Plain)`（中性徽标）
   - `无歌词 (仅元数据/封面)`
7. **预览与选择交互**：
   - 点击任意候选行不会直接覆盖文件，而是切换右侧/下方**预览抽屉（Preview Pane）**，展示前 20 行（可展开全部）时间轴歌词或高清封面大图；
   - 用户确认无误后点击底部主按钮 **「应用并写入文件」** 才进入写入流程。

---

### 3.2 火山引擎翻译 API 双语歌词生成与展示流程

#### 1. 凭据安全配置与连通性测试（Settings -> 歌词与翻译服务）
- **配置项**：
  - `AccessKeyId (AK)`（普通无自动纠错文本框 `autocorrect: false`）
  - `SecretAccessKey (SK)`（安全密码框 `FormRowSecretTextField`，默认掩码隐藏）
  - `Region`（默认 `cn-north-1`）
  - `源语言 (Source Language)`（默认 `auto` 自动识别，可选 `en`, `ja`, `ko`, `ru`, `fr` 等）
  - `目标语言 (Target Language)`（默认 `zh` 简体中文，可选 `zh-Hant` 等）
- **安全存储**：AK/SK 经由平台加密存储（Android EncryptedSharedPreferences/Keystore，Windows DPAPI `flutter_secure_storage`）保存，**绝不写入普通 JSON 配置文件、日志或代码仓库**。
- **连通性测试按钮（Test Connection）**：
  - 点击后发送一条极短探测文本（如 `"Hello music"` -> `"zh"`）验证签名与配额；
  - 遵循 `ui-work` 异步反馈规范：最少保持 `600 ms` 加载动画防闪烁，成功时显示绿色 `success` 状态与延迟耗时（如 `连通正常 · 142 ms`），失败时立即中断加载并在 `ErrorBanner` 中明确展示错误码（如 `SignatureDoesNotMatch`、`AccessDenied`、网络超时）。

#### 2. 结构化 LRC 翻译与时间戳对齐管线
1. **解析阶段**：
   - Rust / Dart 解析器将原始 LRC 拆分为：
     - `headerTags`：`[ti:]`, `[ar:]`, `[al:]`, `[by:]`, `[offset:]` 等元信息标签（原样保留，不送翻译）。
     - `timedLines`：按时间排序的 `(lineIndex, timestampMs, rawTimestampPrefix, rawText)` 列表。
   - **过滤免译行**：空白间奏行（如 `[01:15.00]`）、纯符号行（`♪ / ♫ / ...`）、制作人员名单行（如 `作词：...`、`Composed by...`、`by: ...`）以及已经是目标语言（如全中文）的行标记为 `skipTranslate = true`。
2. **分批请求阶段**：
   - 仅提取 `skipTranslate == false` 的纯文本列表 `List<String> sourceTexts`（彻底剥离 `[mm:ss.xx]` 和 `<mm:ss.xx>` 标签，防止机器翻译破坏时间戳格式）。
   - 按火山引擎 `TranslateText` 接口限制（单次请求 `TextList` 最多 16 条且总字符数 $\le 5000$）分批发送请求，批次间包含平滑限流与失败重试（对 `429` / `5xx` 指数退避）。
3. **严格行号对齐与双语合并阶段**：
   - 将返回的 `TranslationList[i].Translation` 按原始 `lineIndex` 一一映射回对应的 `timedLine`。
   - 生成**标准同时间戳双行双语 LRC**：
     ```text
     [ti:Song Title]
     [ar:Artist Name]
     [00:12.34]Here comes the sun
     [00:12.34]太阳升起来了
     [00:16.80]And I say it's all right
     [00:16.80]我说一切都会好起来
     ```
   - 当解析器重新读取该双语 LRC 时，自动将相同时间戳 `[00:12.34]` 的连续两行聚合为单个 `SyncedLine(timeMs: 12340, original: "Here comes the sun", translation: "太阳升起来了")`。
4. **播放器三态显示切换**：
   - 播放页歌词工具栏提供胶囊分段开关：
     - **`双语`（Bilingual）**：主行以 `AppTextStyle.title3(emphasized: true)` 渲染原文，下方紧跟 `AppTextStyle.subheadline`（`onSurfaceVariant` 85% 透明度）渲染译文；
     - **`原文`（Original）**：仅渲染第一行原文；
     - **`译文`（Translation）**：若该行存在译文则以主行字号渲染译文，否则回退显示原文。

---

### 3.3 FLAC 封面与双语歌词安全注入流程（Rust `lofty`）

用户在候选预览或元数据编辑页点击 **「确认写入 FLAC」** 时提供以下可控选项：
- [x] **写入封面至 FLAC `METADATA_BLOCK_PICTURE`**
  - 可选图片优化策略（默认开启 **`智能优化：最大边长 1200px / JPEG 90% 或保持 PNG`**，同时提供 **`原图无损写入`** 选项；若原图超过 `8 MB` 则弹出兼容性提示）。
- [x] **写入双语/同步歌词至 FLAC Vorbis Comment `LYRICS` 字段**
- [ ] **同时在音频同级目录导出同名 `.lrc` 歌词文件**（可选开关，方便外部播放器或车机读取）
- [x] **写入前保留原文件备份（`.bak`）或校验通过后自动清理备份**（默认：原子写入+回读校验成功后自动清理临时文件；若用户开启“保留 `.bak` 备份”则保留原文件副本）。

写回完成后：
1. Rust 返回最新的文件大小、修改时间、封面哈希与解析后的标签快照；
2. Dart 更新 SQLite `songs` 与 `lyrics_entries` 表；
3. 自动清除该曲目的内存图片缓存与颜色缓存，重新提取封面 HCT 主题色并立即刷新播放页 UI。
