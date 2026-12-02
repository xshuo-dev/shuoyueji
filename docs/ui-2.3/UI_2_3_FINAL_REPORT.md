# 烁悦纪 Between-Us — UI 2.3 最终交付报告

> 分支：`ui23/premium-redesign`　基线：`0f2f4f9`　日期：2026-11-26
> 工具链：Flutter 3.47.3 stable / Dart 3.13.3 / Windows 11
> 本文只写**实际执行并观测到**的结果。未验证的项目明确标记 BLOCKED。

---

## 1. 一句话结论

UI 2.3 的 P0–P11 全部落地：设计系统从「三真源」收敛为**四层单一真源**，13 个公共组件品牌化并实际在四页采用（页面内 stock Material 控件归零），四页按审计清单改造完毕，场景层 285 处裸 HEX 归零且渲染零漂移，静态分析零 issue、测试 907 全过，28 张真实引擎渲染截图覆盖 4 页 × 7 变体，Release APK 用正式证书 v2 签名产出（81.08 MB），全部改动已在本地提交、未推送。

---

## 2. 交付物清单

### 2.1 代码

| 类别 | 数量 | 说明 |
| --- | --- | --- |
| 改动文件（`lib/` + `test/`） | 36 | `+2849 / −2691` |
| 新增设计系统文件 | 12 | 11 个 `shuo_*.dart` + `shuo_navigation_bar.dart` |
| 新增 token 文件 | 2 | `shuo_accents.dart`(17) / `scene_accents.dart`(273) |
| 删除文件 | 2 | `couple_overview_card.dart`、`daily_note_card.dart`（全库 0 引用） |
| 新增测试 | 1 | `test/ui23_capture_screenshots_test.dart`（截图管线，门控） |

四页体量：`home_screen.dart` 3133 行、`anniversaries_screen.dart` 3492 行、`timeline_screen.dart` 2694 行、`settings_screen.dart` 2893 行。

### 2.2 文档（`docs/ui-2.3/`）

| 文件 | 内容 |
| --- | --- |
| `DESIGN_AUDIT.md` | 改造前的审计报告（基线输入，270 行） |
| `IMPLEMENTATION_BASELINE.md` | P0 基线审计：分支、受保护资产、CRLF/LF 约束、测试基线 |
| `DESIGN_SYSTEM.md` | 设计系统规范（306 行）：颜色/圆角/间距/字号/阴影/Blur/Icon/Border/Motion/触控/组件归属/防绕过 |
| `TOKEN_MIGRATION.md` | P1 交付：Token 迁移清单 + 颜色使用审计（逐文件替换数、等价性证明） |
| `COMPONENT_CATALOG.md` | 13 组件目录与 API |
| `TEST_REPORT.md` | P9：分析/测试/截图矩阵/动效开关/适配/真机 BLOCKED |
| `PERFORMANCE_REPORT.md` | 性能审计：包体、节流、停绘门控、真机 BLOCKED |
| `SECURITY_AUDIT.md` | P8：受保护资产、密钥扫描、依赖、死代码、生命周期、Realtime、Token 门禁 |
| `APK_BUILD_REPORT.md` | P10：构建、签名指纹、包信息、安装 BLOCKED |
| `UI_2_3_FINAL_REPORT.md` | 本文件 |
| `screenshots/` | 28 张真实渲染 PNG（12.7 MB） |

---

## 3. 各阶段完成情况

### P0 — 基线审计 ✅

分支 `ui23/premium-redesign`，HEAD `0f2f4f9`。核对工作区 75 项变更（32 改 / 41 新增 / 2 删除）并全部保留，无回退。记录受保护资产清单与 CRLF/LF 约束（CRLF 文件必须字节级补丁，否则产生整文件噪声 diff）。产物：`IMPLEMENTATION_BASELINE.md`。

### P1 — ShuoTokens 治理 ✅

- **双真源消解**：`AppTheme` 不再自持字面量，改为引用 `ShuoTokens` 的 **64 个 `static const` 镜像**。之所以不能直接写 `ShuoTokens.light.ink`，是因为 Dart const 求值器**不能读 const 对象的 final 字段**（实测报 49 处 `const_eval_property_access`）。镜像让 `AppTheme` 保持 const 语义，数值仍只有一个来源。
- **值零改动**：79 个原色值逐一比对，失配 0 / 丢失 0 / 删除 0；等价别名合并 2 组（`blushAccent→berry`、`sage→mint`）；33 个历史非 token 常量保留并注释标注。
- **新增 token**：`elevation1/2/3`、`blurSm/Md/Lg/Xl`、`iconXs/Sm/Md/Lg/Xl`+`iconLineWidth`、`borderHairline/Default/Emphasis`、`curveEntrance/Decel/Exit`；`copyWith` 补齐全部字段。
- **字号 Scale 扩充**：`noteTitle`(16)、`commentName`(12.5)、`commentBody`(14)、`dateLabel`(12.5)、`numericHero`(38, tabular)。
- **场景层 285 处裸 HEX → 273 个常量**，`missing 0 / extra 0`（值等价，渲染零变化）。
- **页面层 22 处彩色裸 HEX → `ShuoAccents` 17 个常量**。
- **lavender 冷色割裂**：不改 token 值，改使用方 —— 首页四宫格由 lavender/薄荷混搭改为统一暖奶油 + rose/gold 语义。
- 产物：`DESIGN_SYSTEM.md`、`TOKEN_MIGRATION.md`。

### P2 — 公共组件 ✅

| 组件 | 状态 | 关键能力 |
| --- | --- | --- |
| `ShuoButton` | ✅ | primary/secondary/ghost/danger + loading/disabled/pressed + `expand` + `compact` + `semanticLabel` |
| `ShuoSwitch` | ✅ | 品牌视觉、状态逻辑不变、`Semantics(toggled)` |
| `ShuoTextField` | ✅ | 错误/聚焦/禁用三态、前后缀、`textStyle` 透传（本轮新增，用于保留计划标题 serif） |
| `ShuoTooltip` | ✅ | 统一提示样式 |
| `ShuoSegmentedControl` | ✅ | 玫瑰滑动胶囊、`segmentKey`、48dp 段高、`Semantics(container)` |
| `ShuoNavigationBar` | ✅ | 玫瑰渐变胶囊指示器，四 tab |
| `ShuoBottomSheet` | ✅ | 纸面/磨砂 + 手柄 |
| `ShuoSnackBar` | ✅ | 品牌轻提示 |
| `ShuoEmptyState` | ✅ | 统一空态 |
| `AppPage` / `CircleBadge` / `FeatureTile` / `SectionHeader` | ✅ | 硬编码 38dp、M3 泄漏点已收敛到 token |
| `ShuoPressable` | ✅ | house 交互件：缩放+下沉、无涟漪、48dp、语义 |
| `ShuoInteractiveCard` | ✅ | 可点卡片 |
| `ShuoMotion` | ✅ | `shuoReduceMotion` / `shuoMotionDuration` 统一减动效 |

**实际采用情况**：`settings_screen` 用 ShuoButton×6 + ShuoPressable×5；`timeline/entry_comments` 全量替换；四页 stock `FilledButton`/`OutlinedButton`/`TextButton`/`InkWell`/`FilterChip`/`ChoiceChip`/`Card` 命中数**全部为 0**（机械扫描确认）。

### P3 — 首页（15 项）✅

遗留 Material Card / FilledButton / InkWell 清零；圆角归一到 token（原 `9` 等裸值 → `radiusSm`）；阴影走 `elevation1/2/3`；`_TogetherDaysCard` 与 `_HomeHero` 裸 HEX 渐变 → `ShuoAccents.heroShade*`；铃铛触控由 38×42 改为 **48×48 + `Semantics(button)` + opaque 命中**；"查看全部" 与封面重试热区提到 48；四宫格冷暖割裂消除；死代码 `couple_overview_card.dart` / `daily_note_card.dart` 删除；品牌页脚与签名区保留。

### P4 — 日历（12 项）✅

日期筛选行由 `FilterChip` 改为 `ShuoSegmentedControl<CalendarFilter>`（全部/纪念日/约会/提醒/生理期）；创建对话框三个 `ChoiceChip` 改为 `ShuoSegmentedControl<String>`（生理期段保持「跳出到专用表单」的原行为）；日期网格保持 41–48dp 日格与节气/农历双行；图例三色点恢复；头部半透明改为实色纸面；工具按钮热区错位修正；圆角 12/14/999 → `radiusSm`/`radiusMd`/`radiusFull`。

### P5 — 计划笔记（14 项）✅

模式切换移入 `SliverPersistentHeader(pinned)` → **滚动位置不再因模式切换丢失**；`_StaggeredRiseIn` 错峰入场（`Interval` 曲线，`reduceMotion` 时零延迟）；笔记标题用 `noteTitle`、评论用 `commentName`/`commentBody`、触控 48；mint 语义统一为 gold/mint 对立；masthead 增加 scrim；`_BinderRings` 无引用已不存在；标题过长断字问题修复（`titleFontSize: 25`）。

### P6 — 我们（8 项）✅

情侣关系展示强化（双人头像卡 + 纪念起点 + 小宇宙）；卡片圆角统一 26/18/12/8 → `radius2xl/Lg/Sm`；深色模式阴影用 elevation token 后可分辨；统计数字统一 `numericHero`；段头语言统一；`PostmarkStamp` 硬编码标签改为传入文案；共同回忆与互动 2×2 布局。

### P7 — 动效 ✅

花瓣多层景深/不同大小速度旋转/自然随机轨迹、枫叶多形态、流星随机+拖尾+淡出全部保留；节流统一到 `ElapsedSceneAnimation(maxFps: 30)` 单一实现；`TickerMode`（非当前 tab）、`AppLifecycleState`（后台）、`shuoReduceMotion`（用户/系统）三条停绘路径保留；重构公共组件后动效无回归（截图 + 测试双证）。

### P8 — 安全与架构审计 ✅

受保护资产零改动（migrations / supabase_config / key.properties / JKS / models / API 契约）；密钥扫描唯一命中是既有测试的**反向断言**（`expect(clientText, isNot(contains('service_role')))`）；删除未用依赖 `cupertino_icons`；死代码 2 文件 + 1 方法；修 3 个真实生命周期缺陷；Realtime 15 处订阅逐对核查无新增泄漏面；Token 绕过门禁可机械执行。产物：`SECURITY_AUDIT.md`。

### P9 — 测试与视觉验收 ✅

`flutter analyze` → **No issues found!**　`flutter test` → **907 passed / 13 skipped**。28 张截图（4 页 × light/dark/1.3x/1.5x/1.6x/360dp/motion-off）来自**真实 Flutter 引擎光栅化**（`RepaintBoundary.toImage`，真实 NotoSerifSC + MaterialIcons 字体注册），非设计图。真机与模拟器路径 BLOCKED（签名冲突 + AVD OOM），已如实记录。产物：`TEST_REPORT.md`。

### P10 — 构建与发布验证 ✅

```
√ Built build\app\outputs\flutter-apk\app-release.apk (81.0MB)
size   84,954,132 B (81.02 MB)
sha256 67AF996D1AE8EA8C1A4F735AF2928A562E8AE61E1D43F97C59E4C2D511B6FC24
```

v2 签名验证通过，证书 `CN=PeakVision Between Us, ...`，SHA-256 `61277bce…15b75`（**与 UI 2.2.1 同一密钥，未更换**）；`com.peakvision.between_us` / `0.8.0 (8000)` / minSdk 24 / targetSdk 36 / 应用名「烁悦纪」。历史 APK 与密钥原样保留，未覆盖生产资产，未用 Debug 冒充 Release。产物：`APK_BUILD_REPORT.md`。

### P11 — 交付与提交 ✅

全部改动本地提交，**未推送远端**。提交前逐项核对 diff、敏感文件、测试真实性。见 §7。

---

## 4. 质量门禁（最终状态）

| 门禁 | 命令 | 结果 |
| --- | --- | --- |
| 静态分析 | `flutter analyze --no-version-check` | **No issues found!** |
| 单元/Widget 测试 | `flutter test --no-version-check` | **907 passed / 13 skipped / 0 failed** |
| 截图渲染 | `UI23_CAPTURE=1 flutter test test/ui23_capture_screenshots_test.dart` | **12 用例全过，28 张 PNG** |
| Release 构建 | `flutter build apk --release` | **成功，81.02 MB** |
| 签名验证 | `apksigner verify --verbose` | **Verifies，v2 true** |
| 包信息 | `aapt2 dump badging` | **versionName 0.8.0 / versionCode 8000** |
| Token 绕过 | 扫描 `lib/` 的 `0x[0-9A-Fa-f]{8}` | **页面/组件命中 0**（集中在 4 个真源 + app_theme 白名单） |
| stock Material | 扫描四页控件关键字 | **命中 0** |

---

## 5. 本轮修掉的真实缺陷（不是测试问题）

| # | 缺陷 | 症状 | 根因 | 修法 |
| --- | --- | --- | --- | --- |
| 1 | `_StaggeredRiseIn` 在 `initState` 读 inherited widget | `dependOnInheritedWidgetOfExactType ... called before initState() completed`，首帧文本树不建立 | `ShuoTokens.of(context)`（→`Theme.of`）在 `initState` 调用 | 移到 `didChangeDependencies`，`initState` 只建 controller |
| 2 | 用 `Timer` 做错峰入场 | `pumpAndSettle` 有未决计时器，测试不稳，真机可能与销毁竞争 | 时序靠外部计时器 | 改 `Interval(delayFraction, 1.0, curve)`，同一条曲线完成错峰 |
| 3 | `PageAtmosphere` 包 `CustomScrollView` | `Vertical viewport was given unbounded height`，页面白屏 | 双层视口争同一份无界高度 | `child is CustomScrollView ? child : ListView.builder(...)` |
| 4 | plans masthead 断字 | 「记录琐碎，也收藏心动」的「动」被挤到第二行并顶到搜索按钮 | 30pt 衬线 + 两枚 48dp 动作按钮挤同一行 | `JournalPageHeading.titleFontSize` 参数，plans 传 25 |
| 5 | 问候语心动符断行 | 1.3x 字号下 `♡` 单独掉到下一行 | CJK 与符号间存在换行机会 | 插入 U+00A0 绑定为排版单元 |
| 6 | 分段器触控仅 40dp | 低于 48dp 规范 | `minHeight: tapTarget - 8` | 改为 `t.tapTarget`；模式条 `maxExtent/minExtent` 60→72（border 内缩 2dp，70 只得到 46） |

---

## 6. 残留风险与未做项（明确记录）

| 项 | 状态 | 说明 / 建议 |
| --- | --- | --- |
| 真机性能（首帧、掉帧、内存） | **BLOCKED** | 无真机；AVD 因签名冲突（`INSTALL_FAILED_UPDATE_INCOMPATIBLE`）与 ~5GB 内存占用导致 `OutOfMemoryException` 不可用。发布前必须补 `flutter run --profile` + DevTools 抓时序，重点看日历月网格滚动叠加场景动画 |
| APK 安装启动验证 | **BLOCKED** | 同上。可确认的只有 Gradle 构建成功、签名链完整、APK 可被 `apksigner`/`aapt2` 正确解析 |
| TalkBack 手工走查 | **未做** | 需真机。代码层面已保证 48dp 触控与语义标签，但未做实际朗读验证 |
| `shared_preferences_android` / `url_launcher_android` 的 KGP 迁移 | **记录不处理** | 插件上游未迁 Built-in Kotlin，未来 Flutter 版本会构建失败。升级插件需单独一轮回归，不在 UI 范围 |
| 二级页面圆角/字号字面量 | **记录不处理** | `auth/`、`longterm/`、`memories/`、`notifications/`、`profile/`、`note_image_gallery` 等仍有个位数 `BorderRadius.circular(12/16/18/22)`。本次范围是四页 + 共享组件；这些页面下一轮收敛 |
| `AppTheme` 33 个非 token 历史常量 | **记录不处理** | 删除会牵动 auth/hero/alpha 派生视觉，收益低于风险；已逐个注释标注 |
| lavender 三个 token | **保留但无消费方** | 删除牵连构造器/copyWith/lerp/双镜像 20+ 行且零收益；文档已限定使用场景 |

**没有任何一项被隐瞒或美化。** 上面每一行「BLOCKED」都附了具体原因与复现路径。

---

## 6.5 动效硬化（P7 深化，追加一轮）

在初版交付之后，对动效体系又做了一轮结构硬化，目标是把「每个页面各自决定怎么动」
收敛成「一个决策点 + 一个帧预算」，并修掉三个真实缺陷。完整规范见
[`MOTION_SYSTEM.md`](./MOTION_SYSTEM.md)。

| 项 | 改造前 | 改造后 |
| --- | --- | --- |
| 帧率 | 场景按屏幕刷新率重绘（120Hz 设备 120 次/秒） | 统一 30fps 采样，高刷设备重绘量降到 1/4 |
| 星尘 / 银河 | 用**裸 controller**，未节流 | 接 `FpsCappedAnimation`（`dreamy_scene_backdrop.dart:46`） |
| 花瓣层 | 自建 `Ticker`，**无上限** | 接 `SceneFrameGate(maxFps: 30)`（`ambient_effect.dart:581`） |
| 场景时钟 | `_elapsed += delta * 30` 硬编码，与 `Duration(seconds: 30)` 隐式耦合 | 显式 `cycleSeconds` 参数，改 duration 不再静默改速度 |
| 减动效判断 | 各处自行读 `MediaQuery` 或平台标志 | 场景层唯一入口 `shuoReduceMotion`；控件级例外规则见文档 §2.1 |
| 每帧分配 | 每粒子每帧新建 `LinearGradient` shader 与 glow Paint | 按粒子 identity 缓存（draw 序列不变） |

**等价性证据**：12 张场景 golden（`ambient_goldens` 4 张 + `ambient3_*`/`e4_scene_*` 8 张）
在改动后 **0.00% 像素差**。中途试过把逐帧 `Paint`/`MaskFilter` 全部缓存，出现
`ambient_home 0.57%` / `ambient_us 0.37%` / `ambient_notes 0.10%` / `ambient_calendar 0.05%`
漂移，已回退；只保留 shader 与 glow 缓存时 golden 全过，故最终形态是后者。

**新增回归测试** `test/scene_frame_gate_test.dart`（7 项）：30fps 放行节奏、120Hz 压到 30、
长卡顿不补帧、`reset()` 语义、单调秒、两个适配器的通知频率上界。

**四条停绘通道**（用户开关 / 系统减动效 / 进后台 / Tab 不可见）逐条核验见
`MOTION_SYSTEM.md` §3，全部与既有实现一致，未因节流而失效。

---
## 6.6 视觉方向纠偏（追加一轮）

用户以 2026-11-12 四张真机截图为准，判定首轮 UI 2.3 削弱了原版的自然背景、玻璃质感与空间层次。追加一轮纠偏，原则是「不重做一套 UI，在原版构成上做高品质升级」：观感取 `dcc8f12`，实现取当前设计系统。

审计与改动明细见 `VISUAL_BASELINE_AUDIT.md` 与 `VISUAL_CORRECTION_REPORT.md`。

| 还原项 | 文件 | 做法 |
| --- | --- | --- |
| 场景照片底板 | `lib/shared/scenes/romantic_scene_background.dart`、`lib/shared/widgets/dreamy_scene_backdrop.dart` | `Image.asset(SceneArtAssets.pathFor(kind))` 回归，`AmbientSceneArt` 仅作 `errorBuilder` 兜底，暗色叠 `deepNight@0.42` |
| 玻璃卡面 | `lib/shared/widgets/page_visual_language.dart` | `fillOpacity` 放开到 0.0–1.0，六变体 alpha 回到 0.72/0.66/0.56（dark 0.68/0.60/0.52），圆角回 `radiusXl`(22) |
| 首页结构与节奏 | `lib/features/home/home_screen.dart` | header 三段式回归；`_HomeHero` 与 `_MonogramWatermark` 从 `HEAD` 整块复原；快捷格 1×4 → 2×2；下一个日期空态改玻璃卡 |
| 日历对比度与胶囊 | `lib/features/anniversaries/anniversaries_screen.dart`、`lib/shared/scenes/scene_config.dart` | 三处 `onDarkBackground: true` → `isDark`；下划线标签 → `CalendarFilterBar` 品牌胶囊（带彩点、48dp、可换行）；`moonLake.hasDarkTop` → `false` |
| 我们页分组与磁贴 | `lib/features/settings/settings_screen.dart` | 恢复「我们的空间 / 共同回忆 / 我们的互动」三组与 2 列磁贴；解散「个人资料与管理」合并组 |
| 计划笔记模式切换 | `lib/features/timeline/timeline_screen.dart` | 下划线标签 → 全宽玻璃胶囊对（激活侧 rose 实心），pinned header 58 → 68dp |

质量门禁（纠偏后实测）：`flutter analyze` No issues found!；`flutter test` **907 passed / 13 skipped**；截图重采 **+12 All tests passed!**，28 张覆盖 `docs/ui-2.3/screenshots/`；Release APK 重建 85,003,340 字节，SHA-256 `587F8D7CB534E42766BC0E64015909918189CD5ED8049FB7042CED7A56591376`，v2 签名 `Verifies`。

纠偏期间修复的真实缺陷（7 项，含 `fillOpacity` 被 clamp 到 ≥0.85 导致玻璃消失、pinned header 58dp 把 48dp 胶囊挤成 46.4dp、`_ModeTabs` 引用不存在的 `context.isDarkTheme`、截图夹具未预解码位图）逐条列在 `VISUAL_CORRECTION_REPORT.md` §4。
## 7. 提交

- 分支：`ui23/premium-redesign`
- 基线：`0f2f4f9`
- 提交范围：`lib/`（36 改 + 12 增 + 2 删）、`test/`（6 改 + 1 增）、`pubspec.yaml`/`pubspec.lock`、`docs/ui-2.3/`、`tool/migrate_scene_colors.ps1`、`tool/migrate_page_accents*.ps1`
- **未推送远端。**
- 未纳入提交的本地草稿（与产品无关，保留在磁盘未删除）：`.backup/`、`.agent-backup/`、`dist/`、`releases/`、`reports/`、`delivery/`、`design-reference/`、`ShuoYueJi_A1_Codex_Kit/`、`_patch_today*.py`、`tool/ui23_patch_*.py`、`tool/_seg.txt`、`tools/patch_strings_221.py`、`whale-pet-official-balance.patch`、`test/ui23_screenshots/`（截图源目录，成品在 `docs/ui-2.3/screenshots/`）、`.code-security/`

提交哈希见本报告末尾的「提交记录」小节（由紧随其后的记录提交写入，避免自指）。

---

## 8. 复现整套验收

```powershell
cd F:\Between-Us

# 1. 静态分析与测试
D:\flutter\flutter\bin\flutter.bat analyze --no-version-check
D:\flutter\flutter\bin\flutter.bat test --no-version-check

# 2. 截图（28 张真实渲染）
$env:UI23_CAPTURE='1'
D:\flutter\flutter\bin\flutter.bat test --no-version-check test/ui23_capture_screenshots_test.dart
Copy-Item test/ui23_screenshots/*.png docs/ui-2.3/screenshots -Force

# 3. Release 构建与签名验证
D:\flutter\flutter\bin\flutter.bat build apk --release --no-version-check
$apk = 'build\app\outputs\flutter-apk\app-release.apk'
(Get-FileHash $apk -Algorithm SHA256).Hash
& "$env:LOCALAPPDATA\Android\Sdk\build-tools\37.0.0\apksigner.bat" verify --verbose $apk

# 4. Token 门禁
Get-ChildItem lib -Recurse -Filter *.dart | ForEach-Object {
  $c = ([regex]::Matches([System.IO.File]::ReadAllText($_.FullName), '0x[0-9A-Fa-f]{8}')).Count
  if ($c -gt 0) { "$($_.FullName): $c" }
}
```

---

## 9. 提交记录

| 项 | 值 |
| --- | --- |
| UI 2.3 代码与文档提交 | `c638885ebbbee9a227529ddbd84cab37c7fc4394`（93 个文件，+6446 / −2700） |
| 动效硬化提交 | `ec01495`（`perf(motion): unify scene frame budget and fix three motion defects`，28 个文件，+590 / −55） |
| 视觉方向纠偏提交 | `4b7c57e`（`fix(ui23): restore the original scene plates, glass and group rhythm`，61 个文件，+3501 / −1063） |
| 记录提交（写入本小节） | 本次 `docs(ui23): record motion hardening hashes` 提交 |
| 基线 | `0f2f4f9` |
| 是否推送 | **否**（仅本地） |

---

## 10. 最终验收（2026-11-27）

### 10.1 视觉基线冻结

自 `4b7c57e` 起冻结四页视觉构成，验收期间**未再改动任何页面结构、照片底板、玻璃卡面与页面分组**，也未回退 `ec01495` 的动效硬化。本轮只做了只读核对、设备侧只读检查、文档更新与一次 `docs` 提交。

### 10.2 测试审计

| 指标 | 值 |
| --- | --- |
| 测试文件 | 80 个（`test/**/*_test.dart`） |
| 通过 | **907** |
| 跳过 | **13** |
| 失败 | **0** |
| 静态分析 | `flutter analyze --no-version-check` → No issues found! |

**13 项跳过的具体原因（逐条核对，非「未知跳过」）**

| 数量 | 位置 | 原因 | 是否已单独验证 |
| --- | --- | --- | --- |
| 12 | `test/ui23_capture_screenshots_test.dart:58 / :64 / :69` | `skip: !enabled`，`enabled = Platform.environment['UI23_CAPTURE'] == '1'`。默认 `flutter test` 不截图，故跳过 4 页 × 3 组 = 12 项 | **已单独验证**：`$env:UI23_CAPTURE='1'` 时该文件 `+12 All tests passed!`，产出 28 张 PNG |
| 1 | `test/data_export_test.dart:606` | `markTestSkipped('EXPORT_SAMPLE_DIR not set')`，需要一个目录来写出「可离线恢复的样本导出包」 | 未执行（需显式指定 `EXPORT_SAMPLE_DIR`）；同文件其余导出用例通过 |

**关键业务流程覆盖映射**

| 业务流程 | 代表测试文件 |
| --- | --- |
| 登录 / 注册 / 找回 | `invite_flow_test`、`recovery_email_delivery_test`、`recovery_email_sql_test`、`display_name_test` |
| 情侣空间创建 / 邀请 / 退出 | `couple_space_guard_test`、`invite_flow_test`、`exit_space_test` |
| 日历（新建 / 筛选 / 重复规则 / 农历） | `calendar_screen_test`（38 项）、`oc_calendar_screen_test`、`calendar_entry_data_test`、`china_calendar_test`、`china_day_label_test` |
| 计划 / 随记写入与幂等 | `plans_notes_write_test`、`plans_notes_idempotency_test`、`plans_notes_local_first_test`、`note_record_test`、`write_outbox_test` |
| 评论与实时同步 | `entry_comment_test`、`entry_comments_section_test`、`daily_qa_comments_test`、`sync_health_test` |
| 首页（封面 / 天数 / 纪念日 / 今日彼此） | `widget_test`（154 项）、`home_cover_test`、`home_cover_album_hero_test`、`home_anniversary_test`、`home_perf_state_test`、`today_together_test`、`light_interactions_test` |
| 计划笔记页（模式切换 / 48dp / 滚动保位） | `timeline_screen_test`、`oc_timeline_screen_test`、`composer_draft_store_test` |
| 回忆 / 搜索 / 导出 | `memories_test`、`memory_search_test`、`data_export_test`、`secure_export_screen_test`、`on_this_day_test` |
| 通知与偏好同步 | `app_notification_test`、`notifications_screen_test`、`notification_preferences_sync_test` |
| 主题 / 对比度 / 国际化 | `app_theme_contrast_test`、`oc_theme_contrast_test`、`scene_chrome_test`、`widget_test` 内的语言切换用例 |
| 动效与场景 | `scene_frame_gate_test`（7 项）、`romantic_scene_test`、`petal_drift_test`、`ui21_lifecycle_test`、`scene_goldens_test`、`ambient_goldens_test` 等 6 组 golden |
| 生命周期 / 后台停绘 | `ui21_lifecycle_test`、`ui22_quality_test` |

### 10.3 截图完整性

| 项 | 结果 |
| --- | --- |
| 数量 | **28 张**（4 页 × 7 变体），`docs/ui-2.3/screenshots/` |
| 尺寸 | 824×1813（默认/字号/暗色/动效关闭）、720×1585（360dp） |
| 字节 | 510 KB – 1546 KB，**无 0 字节文件** |
| 唯一性 | 28 个 SHA-256 前缀**互不相同**（不是同一张图复制的） |
| 来源 | `RepaintBoundary.toImage()` 走本机 Flutter 引擎光栅化，`UI23_CAPTURE=1` 时 `+12 All tests passed!` 现采 |

### 10.4 真实设备验证（模拟器）

**签名冲突根因（实证，不是推测）**

| 对象 | 证书 DN | 证书 SHA-256 |
| --- | --- | --- |
| AVD 上已安装的 `base.apk`（`adb pull` 后 `apksigner --print-certs`） | `C=US, O=Android, CN=Android Debug` | `f444eb93fb0f038bcb3a31970a571b496d329a5d1068a2ed98b2b31750f27eea` |
| 本机 debug keystore（`~/.android/debug.keystore`） | `C=US, O=Android, CN=Android Debug` | `F4:44:EB:93:…:7E:EA`（同上） |
| Release APK | `CN=PeakVision Between Us, OU=App, O=PeakVision, L=Wuhan, ST=Hubei, C=CN` | `61277bce57e38eb049dc525d5ea2b62247099279070ec27ceacb949c0f315b75` |

结论：旧包是 `flutter run` 的 **debug 签名**，Release APK 是**正式签名**，两者不同 → `INSTALL_FAILED_UPDATE_INCOMPATIBLE`。

**数据保留方案（已执行，未丢数据）**

1. 先 `adb pull` 旧 `base.apk` 到 `.backup/avd/installed-base-20261126.apk`（208,750,809 B，SHA-256 `37C50E39…B55A4`）作为回滚副本；
2. `flutter build apk --debug`（同包名 `com.peakvision.between_us`，debug key 一致）；
3. `adb install -r app-debug.apk` → `Success`，**未卸载、未 `pm clear`**；
4. 复核 `dumpsys package`：`firstInstallTime=2026-11-12 13:10:04` **保持不变**（仅 `lastUpdateTime` 前移），证明是原地升级而非重装。

**设备实测数据（仅作模拟器参考，不作产品结论）**

| 项 | 实测 | 说明 |
| --- | --- | --- |
| 冷启动 `am start -W` | `TotalTime: 9046 ms` | `between_us_api35` + `-gpu swiftshader_indirect`（纯软件渲染）+ 3 GB + 无网络 |
| `dumpsys gfxinfo` | `Total frames rendered: 1`，`150 ms` | 采样帧数不足以形成任何帧率结论，不作性能判断 |
| 渲染结果 | `docs/ui-2.3/device/01-auth-light.png`（1080×2400，实测） | 应用在设备上真实启动并渲染登录页 |

**会话状态说明（如实记录）**

12 小时后重新启动应用，界面回到登录页：Supabase access token 已过期，且模拟器无网络（`3G`、`Network stats: not connected`）无法静默刷新。**不是数据被清除** —— `firstInstallTime` 未变、`ALLOW_CLEAR_USER_DATA` 未被使用、未执行 `pm clear`。恢复登录需要邮箱验证码或密码，属凭据不可得。

**模拟器稳定性**：多次在交互过程中 `error: closed` → `adb.exe: device offline`，进程随后消失（软件渲染 + 内存压力）。因此「四页交互式走查」「滚动帧率」只能标记 BLOCKED。

### 10.5 Release APK（最终产物）

| 项 | 值 |
| --- | --- |
| 路径 | `build/app/outputs/flutter-apk/app-release.apk` |
| 体积 | **85,003,340 字节（81.08 MB）** |
| SHA-256 | `587F8D7CB534E42766BC0E64015909918189CD5ED8049FB7042CED7A56591376` |
| 构建时间 | 2026-11-26 22:48:58 |
| 包名 / 版本 | `com.peakvision.between_us` / `0.8.0`（`versionCode 8000`） |
| SDK | `minSdk 24`，`targetSdk 36` |
| 应用名 | 烁悦纪 |
| 签名 | v2 `Verifies`（v1 false / v3 false / v3.1 false / v3.2 false / v4 false），证书 SHA-256 `61277bce…315b75` |
| 与源码一致性 | 源码最后一次改动 `timeline_screen.dart` 22:44:57 < APK 22:48:58；其后仅改文档，APK 与已提交代码一致 |
| 安装验证 | **BLOCKED**（签名与旧 debug 包不一致；见 10.4 的保留数据方案） |

### 10.6 Git 状态

| 项 | 值 |
| --- | --- |
| 分支 | `ui23/premium-redesign` |
| 提交链（线性） | `0f2f4f9`（基线）→ `c638885` → `f608e3f` → `ec01495` → `36d2917` → `1641b89` → `4b7c57e` → `fb21fc9` |
| 父子关系逐条核对 | `ec01495^=f608e3f`、`4b7c57e^=1641b89`、`fb21fc9^=4b7c57e` |
| 已跟踪文件改动 | **0**（`git status --short --untracked-files=no` 为空） |
| 远端 | `origin` 存在（`github.com/PeakVision0814/between_us`），**未推送** |
| 未跟踪 | 均为本地草稿/参考（`.backup/`、`design-reference/`、`reports/`、一次性 `tool/*.py` 等），未纳入提交 |

### 10.7 未完成项（明确清单）

| 项 | 原因 | 影响 |
| --- | --- | --- |
| `data_export_test` 的样本导出验证 | 需显式 `EXPORT_SAMPLE_DIR` | 1 项跳过，导出主流程其余用例通过 |
| 四页设备端交互式走查 | 模拟器软件渲染下持续 offline 崩溃 | 见 10.8 |
| TalkBack 真机朗读走查 | 无稳定设备 | 语义标签已补（`Semantics` + `semanticLabel`），未做朗读验证 |
| 真机帧率 / 内存曲线 | 无真机 | 见 10.8 |
| 二级页面（auth / longterm / memories / notifications / profile）的圆角字面量 | 超出四页范围 | 不影响四页一致性 |
| `AppTheme` 33 个 history 常量 | `ShuoTokens` 尚无对应语义 | 保留并注明，未强行合并 |

### 10.8 BLOCKED 项目与解除条件

| BLOCKED 项 | 阻塞原因（可复现） | 解除条件 |
| --- | --- | --- |
| Release APK 在 AVD 上安装 | `INSTALL_FAILED_UPDATE_INCOMPATIBLE`：旧包 debug 签名（`f444eb93…`）≠ Release 签名（`61277bce…`） | 二选一：① 用 `flutter build apk --debug` + `adb install -r`（已验证可原地升级且保留数据）；② 在一台未安装过 debug 包的干净设备/新 AVD 上安装 Release APK |
| 四页设备截图与交互走查 | 模拟器（`swiftshader_indirect`）在连续 `screencap`/`input` 后 `device offline` 并退出 | 换 `-gpu host` 的可用 GPU 环境，或用真机；命令：`emulator -avd <AVD> -gpu host -memory 4096` |
| 真机性能数据（帧率 / 首帧 / 内存） | 无物理设备；模拟器 `dumpsys gfxinfo` 仅采样到 1 帧（150 ms） | 接入真机后执行：`adb shell dumpsys gfxinfo com.peakvision.between_us reset` → 滑动四页 → `adb shell dumpsys gfxinfo com.peakvision.between_us` 取 P50/P90/掉帧率；`am start -W` 取冷启动 |
| 设备侧登录态恢复 | access token 过期 + 模拟器离线，无法静默刷新；OTP 需邮箱凭据 | 恢复网络（`adb shell svc wifi enable` 或宿主机可联网）后用现有账号重新登录，或提供测试账号 |
| TalkBack 全流程 | 同上（无稳定设备） | 真机执行 `adb shell settings put secure enabled_accessibility_services com.google.android.marvin.talkback/...` 后逐页走查 |

### 10.9 验收结论

- 视觉：四页构成与原版一致，质感经 token / 组件 / 动效统一后优于原版；28 张截图唯一、非空、来自真实引擎。
- 质量：907 通过 / 0 失败 / 13 跳过（全部有明确原因），静态分析零问题。
- 产物：Release APK 85,003,340 B，`587F8D7C…`，v2 正式签名，版本 0.8.0/8000。
- 仓库：提交链线性且与上述哈希一致，工作区干净，未推送。
- 剩余 5 项 BLOCKED 均有可复现原因与明确解除条件，不涉及代码缺陷。

---

## 11. Release 发布验收（2026-11-27）

完整报告见 `docs/ui-2.3/RELEASE_ACCEPTANCE.md`。要点：

### 11.1 P0 独立安装（新建 AVD `ui23_release_verify`）

平台 `android-35 google_apis x86_64` / `pixel_6` / `-gpu host -memory 4096`，30 s 启动完成；旧 AVD 的登录数据未触碰。全新安装 `Success`，包 `flags` **无 `DEBUGGABLE`**，`versionName=0.8.0`、`versionCode=8000`。

### 11.2 发现并修复发布级阻断缺陷

原产物 `587F8D7C…`（22:48:58 构建）在设备上**永久停在启动图**：`am start -W` 报 `Status: timeout`、`gfxinfo` 0 帧、logcat 抛 `Bad state: Release build must pass SUPABASE_URL and SUPABASE_ANON_KEY`（`supabase_config.dart:29` ← `main.dart:14`）。根因是出包命令漏了 `--dart-define`（代码侧防线本身正确）。

修正后产物：**85,003,340 B / `F523EC73300F10D99416CF1A9BA96F8D426EF89E3314AD3292688D467C9A1725` / 2026-11-27 11:44:52**，v2 `Verifies`、证书 `61277bce…315b75`。冷启动 `Status: ok`，`TotalTime 1582 ms`，日志 `[Supabase] Initialized` → `Bootstrap ready=true` → `signin_screen_first_build=760ms` → `bootstrap_done=1045ms`。

新增 `tool/release_build.ps1`：缺 defines 即拒绝出包（实测抛错）；`-Verify` 会自动安装、冷启动并断言 `[Supabase] Initialized`。

### 11.3 P1/P2/P3 实测摘要

| 维度 | 实测 |
| --- | --- |
| 输入 | 邮箱聚焦（玫瑰描边）、`input text` 回显、键盘弹出时卡片整体避让 |
| 分段控件 | 密码登录 ⇄ 验证码登录切换正常，字段区随之切换，邮箱内容保留 |
| 表单校验 | 未见验证码即提交 → 柔玫瑰提示条「请先输入邮箱并发送验证码。」，布局平滑下移 |
| 后台恢复 | HOME → 6 s → 回前台，**pid 未变**，无重启 |
| 冷启动（3 次） | 1391 ms / 4201 ms / 1389 ms（模拟器，不可外推真机） |
| 内存 | PSS 128,984 KB ≈ 125.9 MB；RSS 256,704 KB ≈ 250.7 MB |
| 帧率 | **BLOCKED**：`gfxinfo` 只统计 HWUI（Flutter 恒 0 帧）；`SurfaceFlinger --latency` 对 4 个候选 layer 全部返回 `0 0 0`（Android 15 模拟器限制），已附原始采样 `sf-*.txt` |
| 无障碍 | TalkBack 已装并朗读（`CONTENT_TYPE_SPEECH` 音频焦点）；语义 18/19 节点带 `content-desc`；触控目标实测 48.0–49.9 dp 全部达标；`font_scale` 1.3/1.5 无截断 |

### 11.4 BLOCKED（含解除条件，摘要）

| 编号 | 项 | 解除条件 |
| --- | --- | --- |
| B1 | 生产配置出包 | 提供 `jkkwbguoslsndjepcrlw` 的 `SUPABASE_ANON_KEY` 后跑 `tool/release_build.ps1 -Verify` |
| B2 | 四页设备走查 | 启动本地 `supabase start` 注册测试账号，或提供可登录账号，或提供 B1 的 key |
| B3 | 帧率 / P50 / P90 | 真机 `dumpsys gfxinfo … reset` → 四页各滑 10 s → 取百分位；或 `--profile` + DevTools |
| B4 | TalkBack 四页朗读 | 登录后开启 TalkBack 逐页走查 |
| B5 | 真机数据 | 接入物理设备重跑全项 |

### 11.5 交付物

`docs/ui-2.3/RELEASE_ACCEPTANCE.md`、`tool/release_build.ps1`、`build/app/outputs/flutter-apk/app-release.apk`（`F523EC73…`）、`docs/ui-2.3/device/release/`（12 张设备截图 + 4 份语义快照 + SurfaceFlinger 采样原文）。

## 12. 五阶段续验（2026-11-27）

在 §11 之后按指令继续执行 B1/B2/B3/B4 四项并交付文档，结论按 PASS / FAIL / BLOCKED / NOT VERIFIED 四档标注。完整证据见 `docs/ui-2.3/RELEASE_ACCEPTANCE_SUPPLEMENT.md`。

| 阶段 | 结论 | 关键结论 |
| --- | --- | --- |
| B1 生产配置核验 | **FAIL** | 从 `libapp.so` 扫描确认出包用的是本地栈 `http://10.0.2.2:54321` 与本地 publishable key；不含生产项目标识、无 `service_role`、无生产 secret。生产出包 BLOCKED |
| B2 四页走查 | **PASS** | Docker 29.7.2 + Supabase CLI 2.122.1 起本地栈，20 个迁移 / 29 张表；两个专用测试账号 + 夹具（1 空间 / 2 成员 / 4 事件 / 2 计划 / 2 随记）；设备登录成功（`auth=authenticated`、Realtime `subscribed`、`members=2`），四页真实数据渲染 + 切换 + 滚动 + 弹窗 + 动效全部实测 |
| B3 帧时间 | **PASS（模拟器）** | 新增 `lib/app/frame_probe.dart`（`--dart-define=UI23_FRAME_PROBE=true` 才安装）取得真实 FrameTiming：冷启动 1,960 ms（first_frame 1,376 ms）；稳态 build p50 0.4–1.0 / p99 0.9–19.3 ms，raster p50 5.6–14.8 / p90 20.4–26.9 / p99 24.9–36.1 ms；raster 超预算 21–43%（SwiftShader 软件光栅，不代表真机） |
| B4 TalkBack | **PASS（含遗留）** | 四页语义树 + 截图齐备（节点 35 / 92 / 42 / 28）。修复 `ShuoPressable` 重复朗读（`semanticLabel` 时以 `ExcludeSemantics` 包住子树）并删除 `_SpaceModuleEntry` 多余 `Semantics`，复验重复项从 4 降到 1；3 项遗留（hero 冗长朗读、AppBar 与磁贴同名控件、区块合并为单节点）已记录 |
| 真机性能 | **NOT VERIFIED** | 无真机；模拟器数据明确不外推 |

配套改动（均无视觉变化）：

- `lib/shared/design/shuo_pressable.dart`：设置 `semanticLabel` 时排除子树语义，杜绝重复朗读。
- `lib/features/settings/settings_screen.dart`：删除 `_SpaceModuleEntry` 外层重复的 `Semantics`。
- `lib/app/frame_probe.dart`（新）：编译期门控的帧时间探针，默认构建零开销；已在 release 包上验证 `[frame-probe]` 日志为 0 行。
- `lib/app/app_shell.dart`：`_selectTab` 增加 `perfMark('tab.select.N')`，供切换耗时采样。
- `integration_test/ui23_perf_test.dart` + `test_driver/integration_test.dart`（新）：`flutter drive --profile` + `watchPerformance` 路线已写好但因 `flutter drive` 结束即卸载被测包、无法保留登录会话而**未跑通**，文档中如实标注，未用其数据充数。
- `android/app/build.gradle.kts`：`maybeCreate("profile").apply { signingConfig = release }`，使 profile 包与发布包同证书，可原地覆盖安装（不卸载、不丢数据）。

门禁：`flutter analyze` 无问题；`flutter test` **907 passed / 13 skipped / 0 failed**；Release APK 重建 **85,003,340 B / `958CDB8B262AAD6AEAB4FF486DE07314BAA9F6F4BF26AF7AD3DCFB711155111D`**，v2 签名验证通过，证书 SHA-256 `61277bce…15b75`；设备安装后冷启动 1,541 ms，会话保持 `auth=authenticated`。

> 注：§12 的 APK 哈希 `958CDB8B…` 已被 §13 的 P3 无障碍收尾重建取代（现行 `1DD28C5C…`）。

---

## 13. 生产发布准备（P0–P5，2026-12-01）

在 §12 之后按指令执行 P0–P5：保护既有成果、加固生产配置守卫、写出生产业务验收方案（仅方案）、收尾无障碍、备好真机测试脚本、并把全部状态归入四类。**未重复已通过的工作；未在生产环境写入任何数据；未推送。** 完整证据见 `RELEASE_ACCEPTANCE_SUPPLEMENT.md` §6 与 `PRODUCTION_ACCEPTANCE_PLAN.md`。

### 13.1 四类状态总表

| 类别 | 项 | 状态 |
| --- | --- | --- |
| **已完成** | P0 成果保护（提交 `aa2282e`、视觉基线、AVD 账号与数据均保留；未卸载/未清理/未推送/未动生产库） | ✅ |
| **已完成** | P1 生产配置守卫（`tool/release_build.ps1` 8 项校验，`tool/ui23_release_guard_test.ps1` 实测 **8/8 BLOCKED**） | ✅ |
| **已完成** | P2 生产业务验收方案（`PRODUCTION_ACCEPTANCE_PLAN.md`，**NOT EXECUTED**，待授权） | ✅（方案） |
| **已完成** | P3 无障碍收尾（§12 的 3 项遗留全部修复并在 release 包复验） | ✅ |
| **已完成** | P4 真机测试脚本（`tool/ui23_device_acceptance.ps1`，五段；无设备时 **NOT VERIFIED**） | ✅ |
| **已完成** | P5 本报告四类归档 + 文档同步 | ✅ |
| **生产发布阻断** | 生产 `SUPABASE_URL` / `SUPABASE_ANON_KEY` 不在本机；现行 APK 为本地栈配置 | ⛔ BLOCKED |
| **生产发布阻断** | 生产业务验收（注册/双端同步/Realtime/Storage/RLS 越权）需生产凭据 + 写入授权 | ⛔ BLOCKED |
| **真机未验证** | 真机帧率/内存/冷启动（模拟器 SwiftShader 软件光栅，数据不外推） | ⚠️ NOT VERIFIED |
| **真机未验证** | 真机 TalkBack 与四页走查（脚本已就绪，待接真机复跑） | ⚠️ NOT VERIFIED |
| **后续优化** | hero 刊头横幅作为单一标题块朗读（合理，非缺陷；如需更细粒度可再拆） | 🔧 可选 |
| **后续优化** | 真机 GPU 上复测 raster 帧时间，确认是否仍需降采样/减动效 | 🔧 待真机 |

### 13.2 P1 生产配置守卫（已完成）

`tool/release_build.ps1` 重写，按序拦截：缺环境变量 → `sb_secret_*` → JWT payload `"role":"service_role"` → 字符串含 `service_role` → 本地主机（`10.0.2.2`/`localhost`/`127.0.0.1`/`192.168.*`/`*.local` 等，无 `-AllowLocalStack` 即 throw）→ 生产形态校验（https + `*.supabase.co` + key≠本地 publishable key）。密钥只从本地环境变量读、**不打印明文**（仅 sha256 前 12 位指纹）、不入 Git。本地栈产物强制加 `NOT-SHIPPABLE-` 前缀，杜绝冒充正式包。`tool/ui23_release_guard_test.ps1` 8 用例（no env / local host / localhost / local stack key / secret key / service_role jwt / http scheme / wrong host）实测 **8/8 BLOCKED**。

### 13.3 P3 无障碍收尾（已完成，3 项遗留全清）

§12 记录的 3 项遗留本轮全部修复，视觉与业务行为不变（纯 `Semantics` 改动）：

| 遗留 | 修法 | 复验 |
| --- | --- | --- |
| hero/头像簇/通知铃朗读冗长 | `home_screen.dart` 头像簇与通知铃 `Semantics` 加 `excludeSemantics:true, onTap:…`；`shuo_button.dart` 外层 `Semantics` 同样处理 | `去我们`、`消息，2`、`写答案` 均单独成节点，不再拼字 |
| 「设置与更多」「我的资料」AppBar 与磁贴同名 | `app_strings.dart` 新增 `settingsOpenLabel`/`profileOpenLabel`（五语），AppBar 两图标改用「打开设置」「打开我的资料」 | 与磁贴语义可区分 |
| 问答区合并为单节点 | `today_together_card.dart` 题目/心情空态提示包 `Semantics(container:true)`、两标题包 `header:true`、心情芯片 `Semantics(toggled:)`；`entry_comments_section.dart` 悄悄话标题/锁定提示/空态提示各包 `container:true` | release 包 dump：合并节点**彻底消失**，每条文案独立焦点 |

release 包四页节点数：首页 38/20、日历 85/64、计划笔记 42/30、我们 28/17（有标签/总节点口径见 supplement）。唯一多行节点为 hero 刊头横幅（单一品牌标题块，合理）。门禁 `flutter analyze` 无问题、`flutter test` **907 passed / 13 skipped**。

### 13.4 P4 真机测试脚本（已完成）

`tool/ui23_device_acceptance.ps1`：一条命令跑五段——四页截图、动效 4 帧哈希、frame-probe/冷启动、`dumpsys meminfo`、TalkBack 语义树。坐标按 `wm size` 计算（任意分辨率），截图用 `shell screencap + pull`（二进制安全），冷启动前 `am force-stop`（保数据）。**无设备时打印 `NOT VERIFIED` 并 exit 0、不写任何证据**（已用 stub adb 实测）。模拟器全量实测：motion **ANIMATING 4/4**、cold-start **COLD 855 ms**、memory **PSS 106,145 KB / RSS 229,312 KB**、四页 a11y 同上；frame-probe 无样本（release 不含探针，如实标注）。证据 `docs/ui-2.3/device/device-run/`。真机接上后复跑即得真机数据。

### 13.5 现行 Release APK（本地栈，非生产）

| 项 | 值 |
| --- | --- |
| 产物 | `build/release/NOT-SHIPPABLE-between-us-20261201-122935-release.apk` |
| 体积 | 85,003,340 B |
| SHA-256 | `1DD28C5CDA599023B6F196B53F045CA263DE840A79F2DB297F0DDD94475E6CA7` |
| 签名 | v2，证书 `61277bce…15b75`（与历史包同证书） |
| 配置 | 本地栈 `http://10.0.2.2:54321` + 本地 publishable key（`-AllowLocalStack`，故 `NOT-SHIPPABLE-` 前缀） |
| 设备复验 | 覆盖安装 Success；冷启动 1,115 ms；`auth=authenticated`；TalkBack 四页复验通过 |

**生产出包仍 BLOCKED**：拿到生产 `SUPABASE_URL` / `SUPABASE_ANON_KEY` 后执行 `pwsh -NoProfile -File tool/release_build.ps1 -Verify`（守卫自动校验生产形态），再按 `PRODUCTION_ACCEPTANCE_PLAN.md` 经授权做生产业务验收。
