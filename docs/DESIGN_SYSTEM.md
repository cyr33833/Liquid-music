# DESIGN_SYSTEM.md — Liquid Glass 视觉语言、表面层级与动效设计系统

> 本文档提炼自参考仓库 `FlClash`（含 `AGENTS.md`、`.agents/surfaces.md`、`.agents/rules.md`、`.agents/architecture.md`、`.agents/ios-measurements.md` 及 `plugins/prism_ui`），并针对**本地无损音乐播放器（Liquid Player）**的封面动态取色、迷你播放条、全屏播放页、双语歌词滚动视图与候选检索弹窗进行专项适配。

---

## 一、核心设计哲学

1. **以明度层级构建结构，以色彩表达状态（Structure with Fills, Color for State）**
   - 界面层次通过填充色的明度步进（`SurfaceLevel`）自然区分，**严禁依赖结构性边框（Border）或大面积高饱和度色块（如 `primaryContainer`）划分卡片与列表**。
   - 主题色（`primary`）仅出现在**当前选中态、播放激活态、开关开启态、焦点环与页面的核心主操作按钮**上。
2. **全量连续曲率圆角（Superellipse / Squircle Everywhere）**
   - 所有圆角、胶囊按钮、封面缩略图、弹窗、进度条滑轨均采用 iOS 连续曲率超椭圆（`RoundedSuperellipseBorder` / `ClipRSuperellipse` / `drawRSuperellipse`），消除传统圆弧与直线切点处的曲率突变。
3. **单次离屏捕获的液态玻璃（Single-Pass Atlas Liquid Glass）与三级性能降级**
   - 液态玻璃仅用于**悬浮于内容之上的交互层**（底部悬浮导航栏、悬浮迷你播放条、顶部操作按钮组、搜索胶囊、弹出菜单、确认弹窗、全屏播放页浮层控件），通过顶层 `LiquidGlassHost` 在每帧合成前统一降采样捕获背景，严禁在滚动列表的每个单元格上叠加 `BackdropFilter`。
   - 内置 **`Ultra`（极致光学折射）/ `Standard`（标准毛玻璃）/ `None`（低性能纯色降级）** 三档开关，兼顾旗舰设备视觉质感与低端/省电设备流畅度。
4. **120 Hz 满帧预算（8 ms UI Frame Budget）**
   - 页面推入/弹出、Bottom Sheet 拖拽、歌词滚动与菜单展开在运动过程中**零掉帧**（启动首帧最多允许 1 次 vsync 容差，运动帧 UI + Raster 耗时严格控制在 `8 ms` 内）。

---

## 二、表面层级系统（Surface Hierarchy）

### 2.1 四级深度模型（`SurfaceLevel`）

通过 `SurfaceScope` 在组件树中向下传递深度，子容器自动调用 `context.raisedSurfaceLevel` 获取比父容器深一级的填充色，严禁在业务组件内通过 `if (isInBottomSheet)` 硬编码背景色：

| 层级 (`SurfaceLevel`) | Light 模式角色 | Light 明度 (Tone) | Dark 模式角色 | Dark 明度 (Tone) | 音乐播放器承载内容 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **`page`** | `surfaceContainer` | Tone 94（暖灰纸底） | `surface` | Tone 6（纯黑模式为 0） | 页面 Scaffold 主背景、Bottom Sheet 基础底色 |
| **`card`** | `surfaceBright` | Tone 98（柔白，防刺眼） | `surfaceContainer` | Tone 15 | 分组歌曲列表卡片、专辑/歌手网格卡片、统计概览卡片、Light 模式悬浮层 |
| **`block`** | `surfaceContainer` | Tone 94 | `surfaceContainerHigh` | Tone 21 | 卡片内的内嵌单元格、未选中的分段控制器槽位、歌词候选卡片、Dark 模式悬浮层 |
| **`inset`** | `surfaceContainerHighest` | Tone 90 | `surfaceContainerHighest` | Tone 27 | 最底层微构件：40 dp 图标底槽、无损音质徽标（`FLAC 24/96`）、进度条底轨 |

- **Light 模式交替律**：灰底（`page` Tone 94）上放置柔白卡片（`card` Tone 98），卡片内嵌灰槽（`block` Tone 94）。不使用纯白 `#FFFFFF` 作为页面底色，避免柔白卡片与灰底并置时产生眩光或显得灰底肮脏。
- **Dark 模式单调递增律**：暗色模式下更暗的色块在视觉上会像“破洞”而非“浮层”，因此从 `page` 到 `inset` 明度严格递增（`6 -> 15 -> 21 -> 27`），步进跨度约为 Light 模式的 2.3 倍，确保即使开启 **OLED 纯黑模式（`toPureBlack`）** 卡片依然层次分明。
- **深色模式弹窗抬升（`ElevatedSurfaceTheme`）**：暗色模式下蒙层（Scrim）对深色背景压暗有限，因此所有 Bottom Sheet（如播放队列 Sheet、歌曲元数据编辑 Sheet、候选检索 Sheet）统一包裹 `ElevatedSurfaceTheme`，将整套 `SurfaceLevel` 向上平移一级（Sheet 底色取 `card` 的 Tone 15，内部卡片取 `block` 的 Tone 21）。
- **深度封顶原则**：`inset` 是最深层级，其内部不再嵌套更深的容器；若布局需要第五层，必须减少外层容器包裹。

### 2.2 状态着色与保留边框规范

- **列表/卡片选中态与当前播放态**：
  - 歌曲行或专辑卡片保持其所在 `SurfaceLevel` 的中性底色，**绝不使用 `primaryContainer` 涂满整行**。
  - 当前正在播放的曲目通过左侧动态音频律动图标（`PlayingEqGlyph`）与主色标题/徽标（`SelectionBadge` / `SelectionCheck`）标识；多选编辑模式使用圆形复选框标识。
- **分段选择器（Connected Segment / 双语歌词模式切换 `原文 | 译文 | 双语`）**：
  - 仅当前激活的分段使用实心 `primary` 填充 + `onPrimary` 文字/图标，其余分段保持 `block` 层级填充。
- **语义状态色（固定色板，不受封面种子色污染）**：
  - `success`（绿色 `#4CAF50` 衍生）、`warning`（橙色 `#FF9800` 衍生）、`error`（Material 错误色）、`destructive`（iOS 系统红 Light `#FF383C` / Dark `#FF4245`）。
  - 用于标识**候选歌词/元数据的时长偏差**（$\Delta \le 2\text{ s}$ 为 `success`，$\Delta \le 5\text{ s}$ 为 `warning`，$\Delta > 5\text{ s}$ 为 `error`）、火山翻译 API 连通性状态及 FLAC 写入校验状态。
  - 状态色仅作用于文字、图标或小型胶囊徽标（Container Chroma 上限设为 `16`），不涂满整张大卡片。
- **全应用唯一允许的三类边框**：
  1. **键盘/遥控器焦点环（`FocusRing`）**：仅当焦点由键盘方向键/Tab 移动（`FocusMovedByKey`）时绘制 `2 dp` 的 `primary` 描边。
  2. **独立输入框（`AppInputBorder`）**：表单分组行内的输入框（`FormRowTextField`）无边框；独立于页面上的输入框使用连续圆角描边且仅在聚焦时高亮。
  3. **桌面窗口分割线（Window Chrome Divider）**：桌面端侧边导航栏内侧与自定义标题栏底边绘制 `1 物理像素`（或 `1 dp`）分割线，颜色固定为 `Divider.colorOf`（`onSurface` 的 `14%` 透明度，禁用带主题色偏的 `outlineVariant`）。

---

## 三、HCT 种子配色与专辑封面动态取色（Dynamic Color System）

### 3.1 `seededColorScheme` 四种色彩风格

基于 HCT（Hue-Chroma-Tone）色彩空间构建全局 `ColorScheme`，提供 4 种主题风格：

| 风格 (`ColorStyle`) | Primary 主色策略 | 中性表面 (`surface*`) 策略 | 适用场景 |
| :--- | :--- | :--- | :--- |
| **`vivid`（鲜明，默认）** | 锁定种子色相与高色度（Light Tone 35–60，Dark 抬升 3 Tone 限制在 50–75） | 近乎纯中性灰（Chroma 上限 $\le 3.0$，纸底 $\le 1.5$） | 突出专辑封面主色，同时保持曲库列表干净不偏色 |
| **`tinted`（浸染）** | 同 `vivid` | 表面带入种子色相的 $\frac{1}{6}$ 色度（Chroma 上限 $\le 10.0$） | 全屏播放页与喜欢沉浸式氛围感的桌面/移动端主题 |
| **`soft`（柔和）** | 采用 Material `tonalSpot` 柔和主色 | 近乎纯中性灰（Chroma $\le 3.0$） | 长时间夜间听歌、低视觉刺激偏好 |
| **`monochrome`（单色）** | 纯黑白高对比主色 | 纯中性灰（Chroma $= 0$） | 极简黑白发烧友风格 |

### 3.2 专辑封面动态取色管线（Album Art Palette Extraction）

1. **取色触发与缓存**：
   - 当切换曲目时，优先查询 SQLite `album_art_themes` 表（以 `album_id` 或封面哈希为键缓存已提取的 `seedColorArgb`、主色、次色）。
   - 若未命中缓存，在后台 Isolate / Rust 线程对封面缩略图（降采样至 $112 \times 112$）执行 QuantizerCelebi + Score 算法提取最具代表性的 HCT 种子色，写入缓存。
2. **平滑过渡**：
   - 顶层 `ThemeManager` 监听当前播放曲目的 `activeSeedColorProvider`，使用 `350 ms` `Curves.easeOutCubic` 对 `ColorScheme` 进行插值过渡，实现切歌时迷你播放条、全屏播放页背景光晕与控件高亮色的无闪烁呼吸切换。

---

## 四、连续圆角规范（Superellipse Corner Tokens）

### 4.1 强制 API 替换表

工程内通过静态检查与 `test/lint/superellipse_corners_test.dart` 强制拦截传统圆弧 API：

| 渲染层级 | 强制使用的超椭圆 API | 严禁使用的传统圆弧 API |
| :--- | :--- | :--- |
| **形状 (`ShapeBorder`)** | `RoundedSuperellipseBorder` (`AppShape.*`) | `RoundedRectangleBorder` / `StadiumBorder` |
| **裁剪 (`Clip`)** | `ClipRSuperellipse` | `ClipRRect` |
| **容器装饰 (`Decoration`)** | `ShapeDecoration(shape: RoundedSuperellipseBorder(...))` | `BoxDecoration(borderRadius: ...)` |
| **画布绘制 (`Canvas`)** | `canvas.drawRSuperellipse(RSuperellipse.fromRectAndRadius(...))` | `canvas.drawRRect(...)` |

### 4.2 圆角 Token 与短边适配法则（Shortest-Side Scale）

所有圆角从 `AppCorner` / `AppRadius` / `AppShape` 读取，禁止在业务代码中手写裸数字：

| Token | 半径 (`dp`) | 组件短边范围 | 播放器典型应用场景 |
| :--- | :--- | :--- | :--- |
| `AppCorner.none` | `0` | - | 直角边缘、分组列表中间行的上下拼接边 |
| `AppCorner.xs` | `4` | 内嵌微块 | 音质采样率徽标（`FLAC`、`Hi-Res`）、歌词时间轴微标签 |
| `AppCorner.sm` | `8` | $\le 48\text{ dp}$ | 歌曲列表行封面缩略图（$44\times 44\text{ dp}$）、筛选 Chip |
| `AppCorner.md` | `16` | $48 \sim 64\text{ dp}$ | 悬浮迷你播放条封面、按钮、右键/长按菜单项、输入框 |
| `AppCorner.lg` | `20` | $64 \sim 180\text{ dp}$ | 专辑/歌手网格卡片、听歌统计卡片、候选检索结果卡片 |
| `AppCorner.xl` | `24` | 通栏组件 (Full-bleed) | 分组列表外框（`generateSection`）、设置分组卡片、顶部通知横幅 |
| `AppCorner.xxl` | `28` | $> 200\text{ dp}$ | 全屏播放页大封面容器、桌面端表单 Sheet |
| `AppCorner.alert` | `34` | 弹窗专用 | `AlertDialog` 确认弹窗（对标 iOS 27 `UIAlertController`） |
| `AppCorner.full` | `1000` | 胶囊与正圆 | 悬浮导航栏（Dock）、搜索胶囊、播放/暂停圆形主按钮、进度条与音量轨 |

- **动态短边推导**：对于由 `LayoutBuilder` 决定尺寸的动态封面或响应式卡片，调用 `AppCorner.fit(shortestSide)`，自动吸附到不超过短边 $\frac{1}{3}$ 的最大 Token。
- **同心嵌套圆角公式**：外层容器包裹带圆角的内层元素时，必须遵循 $R_{\text{outer}} = R_{\text{inner}} + \text{padding}$，保持内外曲率平行。

---

## 五、Liquid Glass 液态玻璃架构与三级降级策略

### 5.1 离屏单次捕获架构（`LiquidGlassHost` & `LiquidGlassGroup`）

- **痛点规避**：Flutter 默认的 `BackdropFilter` 会打断当前 Render Pass 并触发高昂的全分辨率离屏高斯模糊，当页面同时存在顶部栏按钮、迷你播放条、底部导航栏时会导致帧耗时飙升。
- **解决方案**：
  1. 在 App 根部挂载单一 `LiquidGlassHost`。每帧合成前，`LiquidGlassHost` 将所有可见 `LiquidGlassPane` 覆盖区域的背景图层绘制到一张**降采样纹理图集（Atlas Image）**中（根据模糊半径 $\sigma$ 动态降采样，最高 8:1 缩减像素面积），由引擎完成一次高斯模糊。
  2. 每个 `LiquidGlassPane` 使用自定义 Fragment Shader（`shaders/liquid_glass.frag`）采样该图集，在单次普通绘制指令中完成**边缘折射（Bevel Refraction）、色散（Chromatic Dispersion）、饱和度增强、自适应对比度压暗/提亮（Contrast）与超椭圆高光边缘（`LiquidGlassRim`）**。
  3. 同一浮层内的多个玻璃组件（如顶部按钮组、迷你播放条与底部导航栏）包裹在同一个 `LiquidGlassGroup` 中，遵循“玻璃不采样玻璃”原则，共享同一层级背景采样。
  4. 弹窗与菜单在入场/退场动画期间开启 `hold` / `steadyFrost` 锁定背景快照，避免在弹簧缩放过程中每帧重新捕获背景。

### 5.2 预设玻璃材质参数（`LiquidGlassStyle`）

| 材质类型 | 模糊与雾化 (`blur` / `haze`) | 光学折射与边缘 (`refraction` / `bevel` / `rim`) | Light / Dark 染色与饱和度 | 适用组件 |
| :--- | :--- | :--- | :--- | :--- |
| **`regular`** | `blur: 2.5 dp` | `refraction: 60`, `bevel: 20`, `rim: 0.28`, `rimWidth: 1.2` | Light `#8AFDFDFD` (`sat: 2.08`) / Dark `_darkGlassTint @ 0.62` (`sat: 2.84`) | 顶部栏图标按钮、`TonalButtonGroup`、播放页浮层按钮 |
| **`pill`** | `blur: 0`, `haze: 0.72`, `hazeBlur: 15.6 dp`（28% 清晰 + 72% 宽模糊） | `refraction: 60`, `bevel: 20`, `rim: 0.35` | Light `#93F4F4F4` (`sat: 2.1`) / Dark `_darkGlassTint @ 0.48` (`sat: 1.925`) | 底部悬浮导航栏（Dock）、悬浮迷你播放条、底部停靠搜索框 |
| **`menu`** | `blur: 12 dp` | 由外层 `LiquidGlassRim` 绘制 9 阶奇偶环高光 | Light `surfaceBright @ 0.55` (`sat: 2.0`) / Dark `_darkGlassTint @ 0.63` (`sat: 1.75, contrast: -0.53`) | 弹出菜单（`PopupMenu`）、排序与筛选菜单、上下文菜单 |
| **`alert`** | `blur: 16 dp` | 同 `menu` + `LiquidGlassRim` | 同 `menu`（搭配 `alertScrim`：Light 20% / Dark 48%） | `AlertDialog`、候选匹配预览确认框 |
| **`lens`** | `blur: 0`（全分辨率采样） | `refraction: -4.3`, `bevel: 5.5`, `dispersion: 6.5`（红蓝边缘色散） | 透明底 + Dark 模式亮度增益 `1.33x` | 底部导航栏长按滑动放大镜、Switch 开关按压水滴滑块 |

### 5.3 强制内置的三级性能降级开关（Degradation Tiers）

在“设置 -> 外观与性能 -> 液态玻璃效果”中提供实时生效的三档开关（并通过帧率监测器在连续掉帧时提示用户一键降级）：

| 档位 (`LiquidGlassMode`) | 渲染管线行为 | GPU / 光栅化开销 | 适用设备 |
| :--- | :--- | :--- | :--- |
| **`Ultra`（极致液态玻璃）** | 开启完整 `liquid_glass.frag` 着色器：含双通道 Haze（清晰+模糊混合）、边缘法线折射、红蓝光学色散、Switch/Dock 放大镜扭曲、128 射线 `gooPairOutline` 水滴粘连变形 | 完整光学效果 | 桌面端独显/核显、旗舰 Android 设备（120 Hz） |
| **`Standard`（标准毛玻璃，默认）** | 关闭高开销的清晰通道（Haze 合并为单次最高 8:1 降采样模糊）、关闭边缘红蓝色散与放大镜离屏扭曲拷贝、水滴粘连轮廓降为 64 射线 | 较 `Ultra` 降低约 **35%–50%** 光栅化耗时 | 主流中端手机、轻薄本集成显卡 |
| **`None`（纯色层级降级 / 省电）** | **完全跳过 `LiquidGlassHost` 背景捕获与 Fragment Shader**；所有悬浮层自动回退为 `SurfaceLevel.floatingOf(colorScheme)`（Light 模式 `card` 柔白 / Dark 模式 `block` 抬升灰）+ `drawRSuperellipse` 解析阴影 | **零离屏渲染开销**，满帧运行 | 低性能设备、老旧集显、移动端低电量模式 |

### 5.4 桌面端窗口毛玻璃与 Mica 适配（Windows Desktop Chrome）

- 桌面端侧边栏与自定义标题栏使用 `ColorScheme.chromeSurface`（Light 为 `surfaceContainerHighest`，Dark 为 `surfaceContainerLow`，与页面保持 4 个 Tone 差值）。
- 提供可选的**“桌面窗口半透明材质（Sidebar Mica / Blur）”**开关（默认关闭以保证最高帧率，开启后在 Windows 11 启用原生 DWM **Mica**，Windows 10 启用 **Accent Blur**，保持 `50%` 主题色不透明度；当窗口失焦或系统开启“减少透明度”时自动回退为不透明）。

---

## 六、字体排印与矢量图标系统（Typography & Glyphs）

### 6.1 字体排印标尺（`AppTextStyle`）

全面对齐 Apple iOS Dynamic Type 默认标尺，所有组件通过 `AppTextStyle.<role>.of(context, emphasized: ...)` 获取样式，严禁散落硬编码 `fontSize`：

| 角色 (`AppTextStyle`) | 字号 (`dp`) | 行高 (`dp`) | Regular 字重 | Emphasized 字重 | 播放器使用场景 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `display` | `36` | `42` | `w400` | `w700` | 听歌统计年度总结大数字 |
| `largeTitle` | `34` | `41` | `w400` | `w700` | 专辑详情页/歌单详情页展开大标题 |
| `pageTitle` | `22` | `28` | `w400` | `w700` | 根页面与桌面端顶部栏主标题 |
| `title1` | `28` | `34` | `w400` | `w700` | 全屏播放页当前滚动高亮主歌词（大号模式） |
| `title2` | `22` | `28` | `w400` | `w700` | 全屏播放页歌曲名、弹窗主标题 |
| `title3` | `20` | `25` | `w400` | `w600` | 全屏播放页默认歌词原文、分区大标题 |
| `headline` | `17` | `22` | `w600` | `w700` | 二级页面/Bottom Sheet 顶部标题、分组列表 Header |
| `body` | `17` | `22` | `w400` | `w600` | 歌曲列表主标题、表单输入文字、歌词译文（大号） |
| `callout` | `16` | `21` | `w400` | `w600` | 全屏播放页歌手/专辑副标题、候选列表曲目名 |
| `subheadline` | `15` | `20` | `w400` | `w600` | 歌曲列表副标题（歌手 · 专辑）、设置项当前值、歌词译文（标准） |
| `footnote` | `13` | `18` | `w400` | `w600` | 分组列表 Footer 说明、睡眠定时器倒计时、歌曲时长 |
| `caption1` | `12` | `16` | `w400` | `w500` | 进度条两端时间戳（`01:24 / 04:12`）、来源标签 |
| `caption2` | `11` | `13` | `w400` | `w600` | 无损音质徽标（`FLAC · 24-bit/96kHz`）、时长偏差徽标 |

### 6.2 矢量字形图标系统（`Glyph` & `AnimatedGlyph`）

- 摒弃静态图标字体，所有图标基于 `24 × 24` 网格的矢量形状定义（分为 `body` 填充体、`detail` 镂空细节、`line` 骨架线条三类角色）。
- 支持 `fill` 从 `0.0`（线性描边）到 `1.0`（实心填充+内部镂空）的连续插值动画（`AnimatedGlyph`）：
  - 普通图标按钮默认 `fill: 0.0`；
  - 实心主按钮（如播放/暂停大按钮、`FilledButton`）及底部悬浮导航栏选中项自动平滑过渡至 `fill: 1.0` 并伴随微弹跳。

---

## 七、交互动效、按压反馈与 120 Hz 帧率预算

### 7.1 按压与悬停反馈（`PressSurface` & `ElasticPress`）

1. **列表行与普通卡片（`PressLook.ink`）**：
   - **绝不缩放**。按下时在 `200 ms` 内淡入 `10%` `onSurface` 状态层；在 Android 端同时触发 `617 ms` 的 `InkSparkle` 碎光着色器动画（`shaders/ink_sparkle.frag`）。
   - 桌面端鼠标悬停时叠加 `4%` `onSurface` 极淡高亮并切换手型光标。
   - 卡片内部的子控件（如收藏心形按钮、上下文菜单触发点）拥有独立语义点击域时，父卡片自动跳过按压高亮。
2. **普通按钮（`PressLook.tint`）**：
   - Light 模式下按压透明度降至 `75%`，Dark 模式下混入 `20%` 纯白提亮；松手后以 `250 ms` `Curves.easeInOut` 恢复。
   - 位于滚动视图内时延迟 `150 ms` 响应高亮，确保快速滑动列表时不会误闪按钮。
3. **液态玻璃控件与弹窗（`ElasticPress` & `GooSurface`）**：
   - 顶部玻璃按钮组、底部导航栏、搜索胶囊与 `AlertDialog` 按压时产生弹性膨胀（Swell）与边缘拖拽拉伸（Pull past edges），并在手指落点处亮起 `LiquidGlass.glow` 径向流光。
   - 搜索框展开/收起及顶部按钮弹出菜单采用 **Metaball 水滴粘连动画（`GooSurface` / `gooPairOutline`）**：菜单从按钮中心作为圆润水滴涌出并展开为超椭圆卡片，关闭时内容先模糊淡出，再缩回按钮水滴。

### 7.2 路由、全屏播放 Sheet 与歌词滚动弹簧物理参数

| 动效场景 | 物理模型 / 曲线参数 | 感知时长 / 关键行为 |
| :--- | :--- | :--- |
| **页面 Push / Pop (`CardPageRoute`)** | 临界阻尼弹簧 `response: 0.30s, v0: 9.0` | 底层页面左移 `-0.301W` 并压暗 `10%`；退场页面自动转为 `SnapshotWidget` 静态纹理，避免每帧重绘文字 |
| **全屏播放页 / 底部弹窗 (`SnapSheetRoute`)** | 临界阻尼弹簧 `mass: 3, stiffness: 1000, damping: 500` ($\omega \approx 18.25\text{ rad/s}$) | 支持从底部迷你播放条手势上滑 1:1 跟手展开为全屏播放页；半屏（Medium Detent `9/16`）时自动向内收缩 `8 dp` 呈悬浮大圆角卡片（`38 dp`），全屏（Large Detent）时延展贴边 |
| **确认弹窗 (`AlertDialog`)** | 临界阻尼弹簧 `mass: 1, stiffness: 522.35, damping: 45.71` (`0.275s / 0.404s`) | 缩放 `1.2 -> 1.0` + 透明度 `0 -> 1`（经由 `LiquidGlassFade` 保持毛玻璃实时采样不跳变）；关闭仅淡出不缩放 |
| **双语歌词逐行滚动** | 临界阻尼弹簧 `stiffness: 280, dampingRatio: 0.88` | 当前行放大至 `1.05x`、不透明度 `100%` 并聚焦至视口黄金偏上位置（`35%` 高度处）；非当前行不透明度 `42%` 并可选轻微景深模糊；用户手动滑动歌词时立即暂停自动滚屏并浮现“回到当前播放行”胶囊按钮（`3s` 无操作后恢复同步） |

### 7.3 120 Hz 帧率预算铁律（UI Frame Budget Rules）

1. **按需构建（Build What Is On Screen）**：
   - 歌曲列表、专辑网格、文件夹树、歌词行列表、候选结果列表必须使用 `SliverPrismList` / `PrismListView`（基于 `super_sliver_list` 跳跃估算布局），严禁使用 `ListView(children:)` 或 `Column` 一次性构建数千首歌曲。固定高度行必须显式传入 `itemExtent`。
2. **最小化重绘作用域（Rebuild & Repaint Scopes）**：
   - 播放进度条（每帧或每 `50 ms` 更新的 `positionMs`）、音频频谱/律动图标必须包裹在独立的 `RepaintBoundary` 与细粒度 `Consumer` 中，**严禁让进度更新触发整个播放页或曲库列表 Rebuild**。
   - 列表行使用 `MemoBuilder` 或 `ref.watch(provider.select(...))`，修改单首歌曲的收藏状态或元数据仅重绘该行。
3. **转场静默保护（Transition Holds）**：
   - 页面推入或 Sheet 滑动过程中，通过 `ArrivalCacheExtentMixin` 将列表预构建区域（`cacheExtent`）设为 `0`，待动画完全静止后再放开预加载。
   - 后台曲库扫描的流式增量通知在路由动画期间由 `RouteMotionHoldMixin` 暂存，动画结束后合并刷新，杜绝转场掉帧。
   - 非当前活动页面使用 `KeyboardInsetHold` 与 `TickerMode(enabled: false)` 冻结键盘插值与后台动画。
