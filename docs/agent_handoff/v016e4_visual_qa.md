# V016-E4「四境浪漫」只读质量审查报告（VisualQA）

- 审查者：teammate `visual-qa`（只读审查，未改任何源码/测试/配置/依赖/数据库）
- 审查时间：2026-10-24 17:43–18:00（Asia/Shanghai）
- 代码快照：`git rev-parse HEAD` = **`88af3c4a6a59f04e17e8bfe091fd1a92da5defd7`**（`perf(e4): sprite-cached petals/leaves and a 30fps scene cap`）。**HEAD 未变，但工作树在审查期间持续变化**：
  - 17:33 `romantic_scene_background.dart` 引入 0.70 FittedBox 缩放（未提交）；
  - **17:55:26 Lead 把两名队友的 accent 层接入 `romantic_scene_background.dart`**（静态层内新增 `SceneAccentPainter`，`lib/shared/scenes/art/*` 三个文件、共 3,100+ 行）；
  - 17:55:55 四张 golden 重新基线（含 accent、含 0.70）；17:56:07 `test/romantic_scene_test.dart` 被改动（层数断言被删除，见 P2-13）；17:56:47 `maple_galaxy_accents.dart` 又有改动。
  - 未跟踪：`integration_test/`、`test_driver/`、`perf_clean/`、`test/scene_*_accents_test.dart`、本报告与 1 张 `qa/` 截图等。
- 行号口径：本报告对 `romantic_scene_background.dart` 的引用以 **17:55:26 版本**（280 行）为准；若 Lead 在 18:00 后继续改动，请以最终文件重定位。
- 只读边界遵守：只创建了本报告与 1 张只读截图 `docs/agent_handoff/v016e4_evidence/qa/current_1749.png`；未执行 install/uninstall/clean/清数据/改模拟器设置/git 写操作；未运行 `flutter test`/`analyze`/build（避免与 Lead 的并行构建和真机验收冲突）。

---

## 0. 结论摘要

| 等级 | 数量 | 摘要 |
|---|---|---|
| **P0** | **0** | 未发现用户数据/业务阻断级风险。E4 改动集中在 `lib/shared/scenes/` + 四页包装，未触及数据模型、网络、RLS、迁移、认证、封面写入（证据：`git show --stat 7bb839a/5f09d87/88af3c4` 仅 UI/测试文件；`git status` 未提交项亦无数据层）。场景层 `IgnorePointer` + `ExcludeSemantics`，无手势/语义/数据副作用。 |
| **P1** | **7** | 四页副标题在场景上对比度全部 <4.5:1（浅色）；「我们」深色模式静态层未适配 isDark（底部变奶油色）；日历「月光→湖面」连续性被不透明 pinned 日历卡截断；App 回前台后动态层可能不恢复；30s 循环接缝导致全部元素同步跳变；性能门槛与证据不成立（23fps/43.8ms，且所谓 perf 测试无断言、无 build/raster 记录）；「我们」页未实现 spec-D 的夜空+浅色标题/状态栏要求。 |
| **P2** | **13** | 0.70 缩放副作用（月亮 55→69dp 实测等）、动态层未分深浅配色、精灵缓存与首帧成本、测试缺口（TickerMode/节流/深色/手势/页面级 golden）、**accent 接入同时删掉了 `romantic_scene_test` 的层数断言**、旧 Ambient 引擎仍在、无切 Tab crossfade、无低性能降级、状态栏硬边、流星确定性、integration test 硬编码凭据等。 |
| **P3** | **10** | 花瓣数量/尺寸层级、枫叶侧脉、月亮位置与屏宽适配、`heroRegion/hasDarkTop/SceneConfig` 死代码、CRLF 整文件 diff、golden 覆盖单尺寸单主题等。 |

视觉状态仍应为 **VISUAL PENDING**：本报告只能证明“机械正确 + 可量化可读性问题”，静态美术审美与真机手感需用户验收；其中 §2 的副标题对比度与 §3 的日历遮挡建议在用户验收前先修。

---

## 1. 审查方法与证据来源

1. 全文精读 DESIGN_SPEC.md、四页实现、`lib/shared/scenes/*`、`page_visual_language.dart`、`app_shell.dart`、`journal_page_heading.dart`、相关测试与 perf 证据（文件:行号引用见各结论）。
2. 当前代码静态画面：读取 **17:55:55 重新基线**（含 accent 接入、含 0.70 缩放）的 `test/goldens/e4_scene_*.png`（393×852，light），用 Pillow 做像素测量（月亮直径、湖面上沿、星河奶油过渡位置等）；并按 `git show HEAD:` 取出提交版 golden 做同口径对比（见 P2-1）。
3. 页面级合成/对比度：读取 `docs/agent_handoff/v016e4_evidence/iter2/*.png`（1080×2400 真机截图，第二轮构建；当前 painter 顶层配色与之相同），逐行取“非文字浅色像素中位数”作为背景，按 WCAG 2.1 计算对比度。accent 接入后重看 17:55 golden（moonLake 新增岸边芦苇/月晕/水汽；autumnMaple 新增右上细枝与叶簇；roseGarden 新增花苞/卷须/角落枝叶；milkyWay 星带更密），均为局部细节、不改变 masthead 区底色，§2 结论仍适用。
4. 性能：读取 `perf_clean/summary.json`，并用 `latency_*.txt`（`dumpsys SurfaceFlinger --latency` 原始时间戳）独立复算均值/p95/超 33ms 占比，交叉验证 summary 口径。
5. 设备事实：`adb shell` 只读取 `dumpsys window`、`wm size/density`、`settings get`、`dumpsys SurfaceFlinger`、包版本与设备时间；**未点击/滑动/安装任何东西**。17:45（设备 UTC 09:45）5554 正在被重新安装新构建，17:48 截图为启动闪屏，故本次未产出新的四页实机截图，避免干扰 Lead 的真机验收会话。

---

## 2. 对比度 / 可读性（清单 1）

### 2.1 实测数据（浅色模式，iter2 截图，文字色取主题 token）

副标题统一为 `AppTheme.brown #76686B`（`journal_page_heading.dart:46`；首页为 `AppTheme.warmGray600 #76686B`，`home_screen.dart:750-751, 796-801`），13px/11px 属 WCAG 小字号文本，门槛 **4.5:1**。

| 页面 | 标题区背景 | 标题对比度（ink #352D30） | 副标题区背景 | 副标题对比度 | 判定 |
|---|---|---|---|---|---|
| 首页 玫瑰花庭 | (239,222,216) | 10.27:1 | (238,220,212) | **3.99:1** | ✗ |
| 日历 月照湖心 | (197,203,215) | 8.22:1 | (197,201,213) | **3.20:1** | ✗ |
| 计划笔记 秋枫手札 | (243,237,230) | 11.51:1 | (240,233,225) | **4.40:1** | ✗（临界） |
| 我们 星河赴约 | (217,214,213) | 9.26:1 | (200,197,201) | **3.10:1** | ✗ |

- 说明：iter2 为第二轮构建截图；当前代码场景顶层配色未变，0.70 缩放使 moonLake 顶部 scrim 由 140→200dp，副标题处只会再亮一点点，不改变“未达 4.5”的结论。
- 结论：**DESIGN_SPEC §4.3「常规正文与底色对比度目标 ≥4.5:1」未满足**；标题 8.2–11.5:1 达标。四页中「我们」「日历」问题最重，浅色模式下副标题发灰。
- 深色模式（仅代码推算，未实机验证）：副标题 `warmWhite60 #B7A9A4` 对深色场景顶 `#30344E`≈5.3:1、对 `#2B2F4A`≈6.9:1，**达标**；但「我们」深色模式另有 P1-2。

### 2.2 其它可读性点

- 日历日期/农历/节气/调休：均在**不透明**卡片（`AppTheme.paper`，`anniversaries_screen.dart:1759`）上，可读性不受场景影响；`_CollapsingMonthView` 的今天/箭头未被场景装饰遮挡。
- 日历下方「这一天有什么」等 `PageSectionHeader`（ink 19px）落在湖面带上：实测湖面顶部色 (137,156,174)，ink 对比度 **4.6:1**，刚过 4.5，属“可读但余量小”；若湖面再加深会跌破。
- 按钮：日历/我们页的 `PageMastheadAction` 为白底圆钮 + 玫瑰图标（未改品牌色），在场景上可识别；`+` 为品牌酒红填充，白字对比正常。
- 首页正文卡片、“我们”卡片均为不透明纸卡，场景不参与文字底，无遮挡式可读性问题。
- 大字号/英文：masthead 会变高，但场景是固定位置绘制；未发现文字被场景遮挡，但英文长标题 + 1.3–1.45× 字号未在设备上验证（见 §5）。

**最小修复建议（P1-1）**：给场景页副标题换深一档的颜色（例如 `#5A4C4F` 级，实测可到 4.9:1），或在 masthead 背后加 60–100dp 的奶油局部渐变（类似 `page_visual_language.dart:72-94` 的 `sceneTopScrim`，但限定在文字块后）；两条路径任选其一，并补一条“场景底 + 主题字色”的对比度单测以防回退。

---

## 3. 动效生命周期（清单 2）

### 3.1 正确的部分（有代码与测试证据）

| 项 | 结论 | 证据 |
|---|---|---|
| 切 Tab 停表 | ✓ 每个页面一个 `AnimationController`，`AppShell` 用 `TickerMode(enabled: i == _selectedIndex)` 包裹 4 页，非当前 Tab 的 ticker 自动静音；同一时刻只有 1 个活动 ticker | `app_shell.dart:92-101`、`romantic_scene_background.dart:36-45` |
| 全局动效开关 | ✓ 四页均传 `animationEnabled`（首页 `petalAnimationEnabled`，其余经 `_ambientEnabled`）；关闭后 `_syncTicker` 停止 | `home_screen.dart:539-542`、`anniversaries_screen.dart:1112-1115`、`timeline_screen.dart:734,794-797`、`settings_screen.dart:350-354`；测试 `ambient_effect_test.dart:708-752` |
| 系统 reduce-motion | ✓ 同时检查 `MediaQuery.disableAnimations` 与 `platformDispatcher.accessibilityFeatures.disableAnimations`；依赖变化会触发 `didChangeDependencies`→停止 | `romantic_scene_background.dart:75-82`；测试 `romantic_scene_test.dart:76-90`（注意层数断言已被删，见 P2-13） |
| App 前后台 | ✓（基本路径）`WidgetsBindingObserver` 在非 `resumed` 时 `_appActive=false`→`stop()`，`resumed`→`repeat()` | `romantic_scene_background.dart:69-73, 84-92` |
| 编辑弹窗暂停 | ✓ 计划/随记编辑器打开即 `_editorOpen=true`→`animationEnabled=false`；关闭恢复 | `timeline_screen.dart:601-623, 794-797`；测试 `ambient_effect_test.dart:664-696` |
| 30fps 上限 | ✓ 已实现（自定义 `_ThrottledSceneAnimation`，controller 30s 周期，按 `1/(30*30)` 步长发射） | `romantic_scene_background.dart:42-45, 222-267`；但见 P1-6/P2-4（无测试、模拟器未达成） |
| IgnorePointer / 语义排除 | ✓ 静态、动态、scrim 都在 `IgnorePointer` + `ExcludeSemantics` 内，不拦手势、不加语义 | `romantic_scene_background.dart:141-161` |
| 双动画系统 | ✓ **旧 Ambient 已不上屏**：四页不再挂载 `AmbientEffectOverlay/PetalDriftOverlay`（首页提交删除了 `PetalDriftOverlay` 与 `SoftLightWash`）；全 lib 仅有 `petal_drift.dart` 内部引用 | `git show 7bb839a -- lib/features/home/home_screen.dart`；`grep` 确认无页面引用；`petal_drift.dart:111-118` 为死代码 |
| 泄漏 | ✓ observer/listener/`ValueNotifier`/controller 均在 `dispose` 释放；单测有 unmount 后 `transientCallbackCount==0` 的旧实现参照，但新实现未覆盖（见 P2-4） | `romantic_scene_background.dart:94-100, 263-266` |
| accent 层位置 | ✓ 17:55 接入的 `SceneAccentPainter` 放在**静态 `RepaintBoundary` 内**（`willChange:false`），工厂返回 `const` 列表、`shouldRepaint` 用 `identical` 比较 → 不会因页面 rebuild 反复重绘，设计正确 | `romantic_scene_background.dart:109-129, 200-207`；`lib/shared/scenes/art/maple_galaxy_accents.dart` 的 `SceneAccentPainter.shouldRepaint` |

### 3.2 生命周期缺陷 P1

**P1-4：`build` 用 `_controller.isAnimating` 门控动态层，但 `_syncTicker` 不 `setState` → 回前台后动态层可能丢失。**
- `romantic_scene_background.dart:130` 只在 `_controller.isAnimating` 时插入动态 `CustomPaint`；而 `_syncTicker()`（`84-92`）只 start/stop，不触发重绘 rebuild。
- 场景：App 退到后台 → `paused` 停表；后台期间任一页面发生重建（例如 AppController 通知：封面上传队列进度、Realtime/数据刷新、认证状态变化等，均会 `notifyListeners` 触发全树 build）→ `build` 读到 `isAnimating=false`，动态层从树中移除 → 回前台 `resumed` 只 `repeat()`，**没有 build**，动态层不会回来，页面此后只剩静态画面，直到下一次无关重建。
- 说明：该 bug 是**条件触发**（后台期间恰好有重建才发生），不是每次切后台必现；封面轮播本身已在 lifecycle 里取消了自动切图 Timer（`cover_carousel.dart:70-80`，做法正确），所以它不是触发源，但其 `_onAlbumChanged` 上传事件仍可能触发重建。首页在 `resumed` 时大概率因 `resumeHomeCover()` 重建而恢复；日历/笔记/我们不一定。
- 影响：用户切出去再回来，四页“浪漫动态”可能静默消失；不涉及数据，但属于验收可见的生命周期 bug。
- 最小修复：把“是否挂载动态层”落成一个字段（如 `_animating`），在 `_syncTicker` 状态变化时 `if (mounted) setState((){})`；或换 `ValueListenableBuilder<bool>` 只在该布尔变化时重建，避免 30fps 全树重建。

**P1-5：30 秒动画循环接缝，全部元素同一帧跳变。**
- controller `duration: 30s` 且 `repeat()` 回绕（`romantic_scene_background.dart:38-41`），所有 painter 用 `t = animation.value * 30.0`（`scene_animated_painters.dart:158/234/306/390`）。回绕时 t 从 30→0，花瓣/枫叶进度、水面正弦、星点闪烁相位全部瞬间跳变（且是**所有元素同步**跳变），违反 DESIGN_SPEC §4「动效可信…不周期性同步闪烁」。
- 最小修复：把驱动时间改为单调累计（例如 controller 周期拉到 24h 并用 `t = value * 86400`，或直接用 `Ticker` 的 elapsed 驱动），粒子的取模各自独立；补一条“跨回绕相邻两帧位置连续”的单测。

---

## 4. 性能风险（清单 3）

### 4.1 证据复核（重要：现有 perf 证据不能证明达标）

`docs/agent_handoff/v016e4_evidence/perf_clean/summary.json`（17:27，晚于 commit 88af3c4）四页：

| 页面 | frames | fps | mean | p95 | >33ms |
|---|---|---|---|---|---|
| home | 118 | 23.0 | 43.84ms | 68.42ms | 75.2% |
| calendar | 124 | 23.6 | 42.79ms | 65.33ms | 69.1% |
| notes | 125 | 23.2 | 43.42ms | 69.39ms | 80.6% |
| us | 119 | 22.3 | 45.21ms | 77.35ms | 77.1% |

- 我用 `perf_clean/latency_*.txt`（SurfaceFlinger 帧时间戳）独立复算 home：n=117，mean 43.84ms，p95 67.20ms，>33ms 76.1%，与 summary 口径一致 → **summary 数据本身可信**，但含义是：**30fps 上限未达成（33.3ms 都超），更未达 60Hz/16.7ms 预算；实测约 22–24fps。**
- 四页帧耗时几乎一样（22.3–23.6fps），而四个 painter 的绘制量差异巨大（notes 6 个精灵 vs calendar 26 条线 vs us 26 个点）→ 瓶颈更像**全屏动态层重绘/合成**而非某个 painter 的绘制指令；需要 build/raster 拆分才能定论，但仓库里**没有该拆分数据**（见下）。
- `integration_test/e4_scene_perf_test.dart` 名为 “four scene pages within frame budget”（`:15`），实际 `_report` 只 `debugPrint`（`:110-141`），**没有任何预算断言**，不是性能门禁；仓库中也搜不到它输出的 `E4_PERF ... build_p95/raster_p95` 行（grep 全仓仅测试源码本身命中）→ 无法证明 `flutter drive --profile` 真的跑过、更无法指出 raster 瓶颈。
- `perf_off/latency_home_off.txt` 只有 5 行 `16666666`（无帧样本）→ “关闭动效 0 帧”的说法**没有数据支撑**。
- tracker 称采样于“软件渲染模拟器/SwiftShader”，但当前两台模拟器 `dumpsys SurfaceFlinger` 均为 `GLES: Google (NVIDIA Corporation), Android Emulator OpenGL ES Translator (NVIDIA GeForce RTX 4060 …)`，且实测 `GPU missed frame count: 499`。若采样时确实用了 `flutter run --enable-software-rendering`，应在报告中写明命令；否则该描述不成立。无论哪种，都不能代表真机性能。

### 4.2 实现风险（需真机/Profile 复核）

- **0.70 FittedBox 缩放（未提交）**：`romantic_scene_background.dart:144-158` 把整棵场景树放进 `SizedBox(0.7W×0.7H)` 再由 `FittedBox(fill)` 放大回满屏。副作用是**所有以 dp 为单位的常量被放大 1/0.7=1.43 倍**；被 `clamp` 的量不同比例。实测对比：HEAD golden 月亮直径 **55dp**（bbox x208..262,y14..67），当前工作树（含 0.70）golden **69dp**（x201..269,y6..74）→ 月亮变大 25%、更贴顶；同理花瓣 18–40→26–57dp、`_readabilityScrim` 140→200dp、线宽 0.9–1.6→1.3–2.3dp。而注释声称“raster 成本约减半”——FittedBox 只是变换层，内容会按放大后的矩阵重新光栅化，**是否真的省 raster 没有证据**；建议删除该层，或改用相同代价的固定像素预算并用 Profile 前后对比证明。
- **精灵缓存**：`SceneSpriteCache` 为静态 `Map<String, ui.Image>`，无淘汰、无 `dispose`（`scene_animated_painters.dart:24-130`）。当前键封闭（3 形状 × 4 tint = 12 花瓣 + 3 枫叶 ≈ 15 张 128²≈1MB），可接受；**若以后新增 tint/形状会无界增长**。首次绘制在 UI 线程 `toImageSync` 最多 12 张（`:128`），有首帧抖动风险（建议预热或首帧后再切动态层）。
- **静态层缓存**：静态 `CustomPaint(isComplex:true, willChange:false)` 包在 `RepaintBoundary` 中、`shouldRepaint` 只在 `isDark` 变化时重绘（`scene_static_painters.dart:432-433` 等）→ 设计正确；17:55 接入的 `SceneAccentPainter` 也被放进同一个静态 `RepaintBoundary`（`romantic_scene_background.dart:109-129`），accent 为 `const` 列表、`shouldRepaint` 用 `identical` → 一次性成本，符合预期。但 4 个 Tab 都常驻 `IndexedStack`，切过的页面各自保留整屏静态 layer，光栅缓存层数/内存需真机 DevTools 复核（待验证项，不是已确认 bug）。
- **深色切换**：主题变化会使 4 个 painter + accent 的 `isDark` 变化 → 一次性整屏重绘，可接受。
- **全屏动态层**：动态层是整屏 `RepaintBoundary`（`romantic_scene_background.dart:130-137`），30fps 下每帧做全屏 alpha 混合；这是最可能的 raster 大头，且模拟器实测 43.8ms。优先优化方向：把动态层限制到场景实际占用的条带（花瓣/星点上 40%，枫叶/水面中段），而不是整屏。
- 内存/图片缓存：场景全部为纯 Canvas 矢量，无网络/本地图片缓存，符合 spec“不得使用来路不明 URL”；无图片缓存无上限问题。

**P1-4 最小修复**：在 `flutter drive --profile` 下重跑并**保存** `E4_PERF ... build_p95/raster_p95/over_33ms` 原始日志；给 perf 测试加断言（如 p95 ≤ 33.3ms 先作为 emulator 代理门禁，真机再收紧到 16.7ms）；必要时先把动态层缩到局部条带再测。

---

## 5. 业务回归风险（清单 4）

### 5.1 结构性风险：低

- E4 三个提交只改四页 + 场景文件 + 测试（`git show --stat 7bb839a` 11 个文件；`5f09d87`、`88af3c4` 仅 scenes/tests/goldens/docs），**未触碰** `lib/data/`、`lib/app/app_controller.dart`、Supabase 迁移/RLS/认证/封面写入。
- 交互安全：场景层 `IgnorePointer` 包裹，`RefreshIndicator`（首页 `home_screen.dart:544`、日历 `anniversaries_screen.dart:1120`）与 `CustomScrollView/ListView` 均在其上层；滚动、下拉刷新、日历筛选、笔记编辑、我们页模块的点击路径未被遮挡（代码层面）。`ExcludeSemantics` 不新增读屏节点。
- `PageAtmosphere` 共享给多个设置页（`page_visual_language.dart:10-99`），未传 `scene` 时回退到原 ColoredBox+渐变+ListView，行为与 E3 相同；只有笔记/我们两页新增了 scene 与顶部 scrim。
- 首页封面轮播的 5s 自动切图 / 手动滑动后 10s 静默在 `cover_carousel.dart:34-94`，由独立 `Timer` 驱动，不受场景重绘影响；场景动画只重绘自己的 layer，不重建页面 widget（`scene_animated_painters.dart:10` 的 `super(repaint: animation)`），不会触发封面图片重载。

### 5.2 现有测试覆盖（可引用）

- 日历：`test/calendar_screen_test.dart`（38 个用例，含事件增删、筛选、日期卡、农历/节气 `china_day_label_test.dart`、`calendar_entry_data_test.dart`、大字号 1.45× `calendar_screen_test.dart:1118`）。
- 计划笔记：`test/plans_notes_write_test.dart`（14）、`test/timeline_screen_test.dart`、编辑暂停 `test/ambient_effect_test.dart:664-696`。
- 我们：`test/widget_test.dart`（142 个用例，含 Us 单/双人结构、语言/主题切换）、`test/memories_test.dart`、`test/longterm_test.dart`。
- 首页封面：`test/cover_carousel_test.dart`、`test/cover_album_test.dart`、`test/home_cover_*_test.dart`。
- 场景接线：`test/ambient_effect_test.dart:634-752`（四页 kind、编辑暂停、一个开关停四页）、`test/romantic_scene_test.dart`（painter 映射、全局开关冻结；**原“静态 1 层/动态 2 层”的层数断言已在 17:56 被删除**，见 P2-13）、`test/scene_goldens_test.dart`（light 静态基线）、`test/scene_*_accents_test.dart`（accent 不抛异常/两种尺寸/isDark，纯 `PictureRecorder`，非视觉基线）。
- 本次**未重跑** `flutter test/analyze`（只读审查、避免与并行构建冲突）；Lead tracker 记录 17:23 时 `flutter test -j 1` 576 PASS、analyze 干净，可作为参考但不是本次独立验证。

### 5.3 残余回归风险（P2）

- 场景与业务测试是“各测各的”：没有页面级“场景存在 + 大字号/英文 + 滚动”的断言；英文长标题 + 1.3–1.45× 字号下 masthead 高度变化会使 168dp 的 `sceneTopScrim` 覆盖比例改变（`page_visual_language.dart:72-94`），需设备补一次 en + 大字号截图。
- `TickerMode` 只静音 animation ticker，不影响 `Timer`；后台仍有 Dart 定时器/回调可能触发页面 rebuild，这正是 P1-4 的触发条件（封面轮播已自行在 lifecycle 暂停，属正确处理）。后台耗电行为与 E3 相同（非本轮回归）。
- 其它三页（日历创建弹窗、首页管理封面弹窗）打开时场景仍在动；spec 只要求笔记编辑暂停，故不算违规，但功耗/视觉上可统一暂停（P3 可选）。

---

## 6. 问题清单与最小修复建议

### P0（0）

无。

### P1（7）

| ID | 问题 | 证据 | 最小修复建议 |
|---|---|---|---|
| P1-1 | 四页副标题在浅色场景上对比度 3.1–4.4:1，全部 <4.5:1 | §2.1 实测表；`journal_page_heading.dart:46`、`home_screen.dart:750-751,796-801` | 场景页副标题加深到 ~#5A4C4F 或加局部奶油渐变；补场景底对比度单测 |
| P1-2 | 「我们」深色模式静态层未适配 isDark：底部约 60% 变成奶油色，深色卡片浮在亮底上 | `scene_static_painters.dart:898-1061`（`paint` 内 0 次使用 isDark，仅构造/shouldRepaint）；`:1044-1060` 固定 `roseCream alpha 0.92` | `MilkyWayStaticPainter.paint` 按 `isDark` 分支（底部用 `AppTheme.deepNight` 渐变）；golden 增加 dark 变体 |
| P1-3 | 日历「月亮→月光→湖面」连续性被不透明 pinned 日历卡截断：header 全宽不透明底覆盖约 15.8%–62% 屏高，湖面上沿 56% 被压到卡下方才可见，光柱中段不可见 | `anniversaries_screen.dart:1735-1777`（`DecoratedBox` 全宽 `pageBackgroundLight/Dark` + 白卡）、`:1630-1652`（maxExtent≈422–482dp）；iter2/calendar.png 实测分带（15.8%–62% 为卡，62%–83% 才见湖） | 把 moonLake 的 `lakeTop` 从 0.56 上调到 0.66–0.70，让湖面落在图钉卡下方可见带；光柱改为在可见带内重绘/渐变收尾；或给日历页单独的 scene config（现在 `heroRegion` 是死代码） |
| P1-4 | 后台期间若发生重建，回前台后动态层不会重新挂载（`isAnimating` 门控 + `_syncTicker` 不 setState），四页可能静默失去动态 | `romantic_scene_background.dart:84-92,130`；条件触发：后台期间 AppController 通知/数据刷新导致重建 | 用 `_animating` 字段 + `setState`（或 ValueListenableBuilder）在状态变化时重建 |
| P1-5 | 30s 循环接缝：全部花瓣/枫叶/水纹/星点同一帧同步跳变 | `romantic_scene_background.dart:38-41`；`scene_animated_painters.dart:158,234,306,390` | 单调累计时间驱动（周期拉长到 24h 或 Ticker elapsed），粒子各自取模；补回绕连续性单测 |
| P1-6 | 性能门槛/证据不成立：现状约 22–24fps、mean 43.8ms、p95 68ms，未达 30fps 上限更未达 16.7ms；“within frame budget”测试无断言、无 build/raster 记录、off 证据为空 | `perf_clean/summary.json`（复算一致）；`integration_test/e4_scene_perf_test.dart:110-141`；`perf_off/latency_home_off.txt` | 重采并保存 `E4_PERF` 原始 build/raster 日志；给 perf 测试加预算断言；动态层先缩到局部条带再优化 |
| P1-7 | 「我们」页未实现 DESIGN_SPEC §D：上方 30–40% 夜空 + 标题/状态栏浅色；实际用 168dp 奶油 scrim + 深色标题，深夜空仅顶部约 0–18%，状态栏区域被 AppShell SafeArea 排除在场景外 | `settings_screen.dart:350-354`、`page_visual_language.dart:72-94`（`!isDark`）、`app_shell.dart:90-102`、`scene_static_painters.dart:908-921`（渐变 stops 0/0.18）；iter2/us.png 顶部实测 ~(230,226,225) | 若要贴合 spec：把场景提升到 AppShell 级（spec §3 SceneShell）使其覆盖状态栏，并按场景亮度切换浅色标题；否则以文字说明“采用奶油 scrim 替代浅色标题”的设计取舍，交用户确认 |

### P2（13）

| ID | 问题 | 证据 | 建议 |
|---|---|---|---|
| P2-1 | 0.70 FittedBox 缩放：收益未证明，副作用确定（月亮 55→69dp、花瓣 18–40→26–57dp、scrim 140→200dp、线宽 ×1.43） | `romantic_scene_background.dart:144-158`；HEAD vs 工作树 golden 像素测量 | 删除缩放层；若保留须用 Profile 前后对比证明并换算所有 dp 常量 |
| P2-2 | 动态层颜色不区分 isDark，深色模式下浅粉花瓣/枫叶与深色静态层风格不一致 | `scene_animated_painters.dart:34-47,55-59,135-151,285-300` | 动态层传入 isDark 换深色 tint，或深色模式降透明度 |
| P2-3 | 精灵缓存无淘汰/无 dispose；首帧 UI 线程 `toImageSync` 最多 12 张 | `scene_animated_painters.dart:25,128` | 加注释说明键封闭；如需扩展改为懒加载 + 首帧后预热 |
| P2-4 | 测试缺口：新引擎无 TickerMode 静音断言、无 30fps 节流测试、无 IgnorePointer/语义断言、无深色 golden、无页面级 golden；`_pumpPage` 的 textScaler 参数从未被使用 | `ambient_effect_test.dart:800-832`（805 行参数无调用方）、`romantic_scene_test.dart`、`scene_goldens_test.dart:10-45`（仅 light、393×852） | 照搬旧 Ambient 的“隐藏 Tab 停表”测试（`ambient_effect_test.dart:482-503`）到新引擎；加 dark golden 与手势/语义测试 |
| P2-5 | 旧 Ambient 引擎仍在 lib 且 3 个测试套件仍在跑（30 用例 + petal_drift + goldens），有被重新挂载成“双动画系统”的风险；`ambient_effect_test.dart` 同时混放新场景接线测试 | `lib/shared/widgets/ambient_effect.dart`、`petal_drift.dart`、`test/ambient_effect_test.dart`、`test/ambient_goldens_test.dart`、`test/petal_drift_test.dart` | 删除或标记 `@Deprecated` 并移出默认测试；把 scene wiring 测试拆到 `romantic_scene_test.dart` |
| P2-6 | 无 Tab 切换 crossfade（spec §4.7 要求 350–650ms）；`revealOnMount` 只在页面挂载时播 620ms，IndexedStack 切 Tab 是瞬时 | `romantic_scene_background.dart:163-170`、`app_shell.dart:92-101` | 接受并记录为设计放弃项，或在 shell 层加 350–650ms 淡入淡出 |
| P2-7 | 无低性能设备自适应降级（spec §4.5），只有 30fps 固定上限/开关/reduce-motion | `romantic_scene_background.dart:44` | 视 FPS 采样或设备分级降级（如降到 20fps/关闭动态层），可后续做 |
| P2-8 | 浅色模式下状态栏条与夜空/月灰蓝顶形成硬边：场景被 AppShell SafeArea 挡在状态栏之下 | `app_shell.dart:90-102`；iter2/calendar.png 顶部 y<120 为 #F9F5F0、y=136 起 #C4CBD7 | 与 P1-7 同一根因；最小改动可在 shell 顶部加与当前场景顶色一致的过渡条 |
| P2-9 | 流星为固定 2 颗/30s（t=5.5s、19.0s），非随机间隔；tracker 写“每 27s”与代码不符 | `scene_animated_painters.dart:422-423,433-436` | 改为单颗 + 随机相位/最小间隔 12s，或明确接受固定节奏并改文档 |
| P2-10 | `integration_test/e4_scene_perf_test.dart` 硬编码 smoke 账号密码、仅中文标签定位，提交前需处理 | `:44,68,73-82`（`smoke.a@example.com`/明文密码） | 改为 `--dart-define` 注入；标签定位兼容 en；未登录/已登录分支显式化 |
| P2-11 | accent 已接入（17:55），位置正确（静态缓存层），但新增 3,100+ 行美术代码：需要复核 accent 的绘制成本、`shouldRepaint` 语义与深色配色；且 `maple_galaxy_accents.dart` 在 golden 重基线（17:55:55）之后仍于 17:56:47 改动 → 需以最终文件重跑 golden | `romantic_scene_background.dart:109-129,200-207`；`lib/shared/scenes/art/{rose_moon,maple_galaxy}_accents.dart`；golden 与 accent 文件 mtime | 最终 accent 定稿后重跑 `scene_goldens_test`、重新截图复核 §2 对比度与 §4 帧耗时；把 accent 的 `isDark` 效果纳入 golden（dark 变体） |
| P2-12 | 场景动画在日历/首页弹窗打开时仍运行（只有笔记编辑器暂停），与“能耗最低”的体验预期有差 | `timeline_screen.dart:794-797` 仅此处暂停；首页/日历弹窗无暂停 | 可作为后续统一：弹窗/键盘出现即暂停（可选） |
| P2-13 | **测试弱化**：17:56 为配合 accent 增加 `CustomPaint` 而删除 `romantic_scene_test` 的层数断言——“静态层默认只画 1 层”“动态层存在时画 2 层”“冻结后回到 1 层”全部被替换成 `find.byKey(...)` 恒真断言，现在即使动态层消失/冻结帧残留也不会失败（正好掩盖 P1-4 一类回归） | 工作树 `git diff test/romantic_scene_test.dart`（删除 `scenePaintCount`；当前第 76-90/93-109/111-129 行只剩 key 断言）；旧断言见 `git show HEAD:test/romantic_scene_test.dart` | 改按 painter 类型计数：`CustomPaint` where `painter is SceneAnimatedPainter` / `SceneAccentPainter`，恢复“冻结=无动态 painter、正常=有”的断言 |

### P3（10，略述）

1. 首页花瓣 12 片 > spec「约 6–10 片」；尺寸连续随机而非「2–3 个大小层级」（`scene_animated_painters.dart:135-152`）。
2. 枫叶动态精灵只有茎线、无侧脉（`scene_animated_painters.dart:52-67,117-127`；静态叶有中线 `scene_static_painters.dart:836-844`），与 spec「带叶脉」有差距。
3. 月亮 x=0.60 屏宽（居中偏右），且 `clamp(24,32)` 在 0.70 缩放下使屏宽 <653dp 时视觉直径固定 ≈69dp，与 spec「按屏宽适配」不符（`scene_static_painters.dart:467-468`）。
4. `SceneKind.heroRegion` / `hasDarkTop` 无任何引用（死代码，`scene_kind.dart:11-19`）；spec 提到的 `SceneConfig` 未实现。
5. 行尾不统一：`page_visual_language.dart` 在 `7bb839a` 中从 LF 950 行整体重写为 CRLF 997 行（`+997/−950`，其中大部分是行尾改动），审查噪音大；建议 `.gitattributes` 统一行尾。
6. golden 只有 393×852 单一尺寸 + light 单主题，无 360dp 小屏/平板/深色基线（`scene_goldens_test.dart:10-45`）。
7. `scene_goldens_test.dart` 注释声称 reduced-motion on，但 harness 未显式设 `disableAnimations`，依赖测试环境默认；建议显式设置避免 golden 含义漂移。
8. 首页/日历的场景接线是手写 Stack（`home_screen.dart:536-543`、`anniversaries_screen.dart:1109-1116`），而笔记/我们走 `PageAtmosphere(scene:)`，同一件事两种入口，后续易改漏。
9. `perf_off/latency_home_off.txt` 无有效帧数据（仅 5 行预算值），建议删除或补采。
10. `_ThrottledSceneAnimation._step` 硬编码 30s controller 周期（`romantic_scene_background.dart:238`），与 `duration: 30s` 隐式耦合，改周期会静默破坏 30fps 上限。

---

## 7. 局限、待验证与后续动作

1. **并行工作区（最重要）**：审查基于 HEAD `88af3c4` + 未提交改动；期间 17:55:26 Lead 已把 accent 接入 `romantic_scene_background.dart` 并重生成 golden，17:56:07 又改了 `romantic_scene_test.dart`（层数断言被删，见 P2-13），17:56:47 `maple_galaxy_accents.dart` 仍有改动。**最终定稿后必须**：`flutter test test/scene_goldens_test.dart`（确认 golden 与最终 accent 一致）、重跑 §2 对比度截图、重跑 §4 Profile 帧耗时、并恢复 P2-13 的层数断言。
2. **深色模式未实机验证**：本次设备 `ui_night_mode=1`、font_scale=1.0，且 17:45 新构建正在安装、17:48 仅能截到启动闪屏（`docs/agent_handoff/v016e4_evidence/qa/current_1749.png`），未进行会干扰 Lead 验收会话的点击。P1-2 来自代码+tokens，建议 Lead 在暗色模式补四页截图后再定稿。
3. **性能结论仅针对模拟器**：设备为 1080×2400@420dpi（411×914dp），GLES 为 NVIDIA 主机 GPU 翻译，且 `GPU missed frame count: 499`；真机（尤其 60Hz 中低端机）必须用 Profile 复测后才能关闭 perf 门禁。当前证据只能得出“此环境不可接受/不可证明”。
4. **未运行** `flutter analyze`、`flutter test`、`flutter build/drive`；Lead tracker 的 576 PASS/analyze 干净为引用，不是本次独立验证。accent 接入 + 测试弱化之后，需要 Lead 独立重跑全量测试再宣布门禁。
5. 建议在用户审美验收前完成：P1-1（对比度）、P1-2（深色 Us）、P1-3（日历湖面连续性）、P1-4（回前台动效丢失）、P1-5（30s 接缝）、P2-13（恢复层数断言）；P1-6/P1-7 与用户确认性能期望和“我们页夜空是否必须浅色标题”后再定。

---

## 附录：本次新增/使用的证据

- `docs/agent_handoff/v016e4_evidence/qa/current_1749.png`（17:48 只读截图：5554 正处新构建启动闪屏）
- `test/goldens/e4_scene_*.png`（**17:55:55** 工作树基线，已含 accent + 0.70；与 `git show HEAD:...` 的 HEAD 版月亮直径 55dp vs 69dp 对比见 P2-1）
- `docs/agent_handoff/v016e4_evidence/iter2/{home,calendar,notes,us}.png`（页面级对比度/遮挡测量来源）
- `docs/agent_handoff/v016e4_evidence/perf_clean/{summary.json,latency_*.txt}`（独立复算校验）
- `integration_test/e4_scene_perf_test.dart`（无断言的 perf “测试”）
- 设备只读事实：`wm size=1080x2400`、`density=420`、`font_scale=1.0`、`ui_night_mode=1`、包 `com.peakvision.between_us` versionCode 4007 / versionName 0.1.6、设备时区 UTC（09:48 对应 CST 17:48）、`GLES: NVIDIA RTX 4060 translator`。
