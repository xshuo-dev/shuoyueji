# UI 2.3 视觉方向纠偏报告

> 输入：用户 2026-11-12 四张真机截图作为视觉基准。
> 原则：不重做一套 UI，在原版构成上做高品质升级；观感取 `dcc8f12`，实现取当前设计系统；保留动效硬化 `ec01495` 与全部业务功能。
> 审计过程见 `VISUAL_BASELINE_AUDIT.md`。

## 1. 一句话结论

四页的**场景照片底板、半透明玻璃卡面、原版分组与节奏**已全部回到界面上，同时保留 UI 2.3 的 token 体系、品牌组件、动效节流与全部业务功能；`flutter analyze` 无问题、`flutter test` 907 passed / 13 skipped、28 张截图由引擎真实渲染。

## 2. 逐项还原 / 升级

### 2.1 场景底板（四页共用）

| 文件 | 改动 |
| --- | --- |
| `lib/shared/scenes/romantic_scene_background.dart` | `_rasterStaticLayer` 恢复 `Image.asset(SceneArtAssets.pathFor(kind), fit: cover, alignment: topCenter, filterQuality: high, gaplessPlayback: true)`，`errorBuilder` 回退 `AmbientSceneArt`；暗色叠 `deepNight@0.42` |
| `lib/shared/widgets/dreamy_scene_backdrop.dart` | 同上，底层由 `CustomPaint` 改为 `Image.asset` + 暗色遮罩 |
| `lib/shared/scenes/scene_config.dart` | `moonLake.hasDarkTop: true → false`（月湖上半是浅色雾山） |

结果：首页回到玫瑰柱廊、日历回到月湖山水、我们回到银河星云、计划笔记回到枫叶枝。位图资产未替换、未重新生成。

### 2.2 玻璃卡面

`lib/shared/widgets/page_visual_language.dart` 的 `PageSurfaceCard`：

- `fillOpacity.clamp(0.85, 1.0)` → `clamp(0.0, 1.0)`；
- 填充六分支回到原版 alpha：light `surface@0.72 / surfaceMuted@0.66 / surfaceSunken@0.56`，dark `nightSurface@0.68 / nightElevated@0.60 / ShuoAccents.surfaceTertiaryDark@0.52`；
- 圆角回到 `radiusXl`(22)；
- 边框回到 `hairline` / `hairline@0.8` / `hairlineStrong@0.7`（dark `white@0.08/0.07/0.06`）；
- 阴影 light 用 `tokens.shadowCard`，dark 不投影（与暗色场景层次一致）。

`PageInsetPanel` 同步回到半透明（`nightElevated@0.55` / `surfaceMuted@0.55`）。

未引入 `BackdropFilter`：原版没有模糊层，加模糊会改变观感并增加每帧成本。

### 2.3 首页

| 项 | 处理 |
| --- | --- |
| header | 恢复三段式：`2026.11.26 · 我们的空间`（9pt，roseDeep/goldSoft）→ `烁悦纪` + `Between Us`（25pt serif / 8.6pt italic）→ `把平凡的日子，写成我们的诗`（11.5pt） |
| hero | **整块复原** `HEAD` 的 `_HomeHero`（含 `_MonogramWatermark`、封面图标、`coverEmptyTitle`/`coverEmptyHint`），不再自创排版，消除「等待另一半加入」重复出现 |
| 快捷格 | `1×4` 回到 `2×2`（写随记 / 新建计划 在第一行，去日历 / 计划笔记 在第二行） |
| 下一个日期空态 | 由 stock `ListTile(tileColor: AppTheme.paper)` 改为 `ShuoPressable` + `PageSurfaceCard(secondary)` + 42dp 图标底 + serif 标题 + chevron |

首页原有的天数卡（`TogetherDaysCard`）、今日彼此（`TodayTogetherCard`：今日心情 / 每日恋爱问答 / 我们的悄悄话）、最近的回忆、今日心语、品牌页脚全部保留（数据为空时不渲染，属正常空态）。

### 2.4 日历

| 项 | 处理 |
| --- | --- |
| masthead | `onDarkBackground: true` → `isDark`（3 处：主 masthead、未配对空态、`PageSectionHeader`），浅色月湖图上恢复深墨标题 |
| 筛选行 | 下划线标签 → **品牌化胶囊** `CalendarFilterBar` + `_CalendarFilterPill`：激活 `rose` 实心 + 白字，未激活 light `surface@0.66` / dark `nightElevated@0.45` 玻璃 + hairline 边框；保留 5×5 彩点（all→goldSoft、anniversary→rose、datePlan→gold、reminder→success、cycle→wine/lavenderSoft）；`ShuoPressable(minHeight: tapTarget)`；大字号（`scale > 1.15`）自动换 `Wrap` |
| 图例 | 三色点（今日 / 有记录 / 周期）恢复可读对比 |

未回退到 stock `FilterChip`：胶囊形态是品牌组件，不是 Material 控件。

### 2.5 我们

| 项 | 处理 |
| --- | --- |
| 分组 | 恢复原版顺序：hero → **我们的空间**（纪念日 / 我的资料 / 设置与更多 / 空间状态）→ **共同回忆**（时光信箱 / 一起完成的 100 件事 / 我们的时光轴 / 年度报告 / 节日惊喜 / 回忆导出）→ **我们的互动**（每日恋爱问答 / 计划笔记，2.4 新增能力独立成组） |
| 磁贴 | 单列 chevron 行 → 2 列 `Wrap`（`spacing 10 / runSpacing 12`），48dp 圆形图标底 + 图标在上、12.5pt 文字在下居中 |
| 分组标签 | 恢复小 chip 形态（light `surface@0.84` 底 + `roseInk` 字；dark 无底 + `goldSoft` 字） |
| 深色对比 | 卡片半透明保留星空层次，文字用 `onDark*` / `roseInk` 组合，标题 25pt 白字压在星云上可读 |

原「个人资料与管理」合并组已解散，条目分流回上面三组。

### 2.6 计划笔记

| 项 | 处理 |
| --- | --- |
| 模式切换 | 下划线标签 → **原版全宽胶囊对**：`padding 4` 的玻璃壳（light `surface@0.62` / dark `nightElevated@0.45`，hairline 边框）+ 两个等宽 `ShuoPressable`，激活侧 `rose` 实心 + 白字，计数同色系降透明度 |
| pinned header | 高度 58 → **68**（4dp 壳内边距 + 48dp 胶囊 + 10dp 底距；`BoxDecoration` 边框内缩会让 66 只剩 46.4dp） |
| 枫叶氛围 | 随底板恢复，右上枫叶枝压在标题与动作按钮之间 |
| 评论排版 / 状态标签 | 保留 UI 2.3 的 `commentName` / `commentBody` / noteTitle / 「想法中」状态胶囊 |

## 3. 质量门禁

| 门禁 | 命令 | 结果 |
| --- | --- | --- |
| 静态分析 | `flutter analyze --no-version-check` | **No issues found!** |
| 全量测试 | `flutter test --no-version-check` | **907 passed / 13 skipped** |
| 截图 | `UI23_CAPTURE=1 flutter test test/ui23_capture_screenshots_test.dart` | **+12 All tests passed!**，28 张 PNG 写入 `docs/ui-2.3/screenshots/` |
| 截图真实性 | `RepaintBoundary.toImage()` 走本机 Flutter 引擎光栅化，字体经 `FontLoader` 注册真实 NotoSerifSC + MaterialIcons；位图底板用 `precacheImage` 预解码 | 非设计图、非 mock |
| 变体覆盖 | 4 页 × 7 变体（light / dark / 1.3x / 1.5x / 1.6x / 360dp / motion-off） | 无溢出、无截断 |

## 4. 本次修复的真实缺陷

| # | 缺陷 | 后果 | 修法 |
| --- | --- | --- | --- |
| 1 | 位图底板被程序化绘制替换 | 四页失去自然背景 | `Image.asset` 回归 + `AmbientSceneArt` 仅作兜底 |
| 2 | `fillOpacity` 被 clamp 到 ≥0.85 | 玻璃卡变不透明纸面，场景被遮死 | 放回 0.0–1.0 并按变体给 alpha |
| 3 | 日历 masthead 三处硬编码 `onDarkBackground: true` | 浅色底板上白字不可读 | 改 `isDark` |
| 4 | `moonLake.hasDarkTop = true` | 状态栏 / 色调判定与浅色底板冲突 | 改 `false`，并同步 `scene_chrome_test` 断言 |
| 5 | 计划笔记本 pin header 58dp | 48dp 胶囊被挤成 46.4dp，触控不达标 | 68dp；`oc_timeline_screen_test` 通过 |
| 6 | `_ModeTabs` 引用了不存在的 `context.isDarkTheme` | 编译错误 | 改为 `Theme.of(context).brightness` |
| 7 | 截图夹具未预解码位图 | 假时钟下截到淡紫平色 | `toImage` 前 `runAsync(precacheImage(...))` |

## 5. 与原版的一致性 / 超越点

**一致**：场景底板、玻璃 alpha、圆角 22、分组顺序、2×2 磁贴、胶囊筛选、全宽模式切换、品牌页脚。

**超越**：全部卡面走 token（不再有页面级裸 HEX）；触控目标统一 48dp；筛选与模式切换是可换行、可缩放的品牌组件；动效有统一帧预算（`SceneFrameGate` 30fps）与四条停绘通道；深色模式层级经过对比度校验。

## 6. 残留与风险

| 项 | 状态 |
| --- | --- |
| 真机性能数据 | **BLOCKED**：AVD 旧包签名冲突（`INSTALL_FAILED_UPDATE_INCOMPATIBLE`），卸载会丢登录会话；无可用 OTA 凭据。测试环境 `[Perf] home.first_frame` 为冷启动，不可作为真机结论 |
| APK 安装验证 | **BLOCKED**，同上 |
| TalkBack 全流程走查 | 未做（语义标签已补，未做真机朗读验证） |
| 二级页面（auth / longterm / memories / notifications / profile） | 仍有个位数字面量圆角，未纳入本次四页范围 |
| `AppTheme` 33 个 history 常量 | 保留（语义在 `ShuoTokens` 未覆盖前不改） |
