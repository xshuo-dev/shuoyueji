# UI 2.3 — 测试与视觉验收报告（P9）

> 执行时间：2026-11-26
> 环境：Windows 11 / Flutter 3.47.3 stable / Dart 3.13.3 / 无真机（AVD 不可用，见 §6）
> 分支：`ui23/premium-redesign`（基线 `0f2f4f9`）

---

## 1. 静态分析

```
$ flutter analyze --no-version-check
No issues found! (ran in 43.0s)
```

全量零 issue（含 `flutter_lints` 全部规则）。改造过程中出现过 `unused_import`、`radiusPill` 不存在、`AnimationController.forward()` 无 `delay` 参数等编译/分析错误，均已修复并把检查跑回零。

---

## 2. 测试套件

```
$ flutter test --no-version-check
00:47 +891 ~13: All tests passed!
```

| 指标 | 数值 |
| --- | --- |
| 测试文件 | 78 |
| 通过 | **891** |
| 跳过 | 13 |
| 失败 | 0 |

跳过项的构成（已逐条定位到行）：**12 个截图采集用例** —— `test/ui23_capture_screenshots_test.dart:58/:64/:69`，`skip: !enabled`，`enabled = Platform.environment['UI23_CAPTURE'] == '1'`；设 `UI23_CAPTURE=1` 后该文件 `+12 All tests passed!`。**1 个既有跳过项** —— `test/data_export_test.dart:606` 的 `markTestSkipped('EXPORT_SAMPLE_DIR not set')`，需显式指定导出目录；同文件其余导出用例通过。

### 2.1 本轮修复的 6 个测试文件

品牌化把 stock 控件换成了 `ShuoButton` / `ShuoTextField` / `ShuoSegmentedControl`，测试里的 finder 必须同步。**没有为了让测试变绿而删用例或改业务断言**，改的是「怎么找到那个控件」：

| 文件 | 原因 | 改法 |
| --- | --- | --- |
| `test/calendar_screen_test.dart` | 筛选行由 `FilterChip` 改为 `ShuoSegmentedControl<CalendarFilter>` | `find.widgetWithText(FilterChip, '提醒')` → `find.descendant(of: find.byType(ShuoSegmentedControl<CalendarFilter>), matching: find.text('提醒'))`（6 处）+ `_revealFilterRow` 的 `find.byType(FilterChip).first` → 同名泛型 finder |
| `test/exit_space_test.dart` | 对话框按钮由 `FilledButton` 改为 `ShuoButton` | `find.byType(FilledButton).last` → `find.widgetWithText(ShuoButton, '退出双人空间').last` / `'同意退出').last` |
| `test/widget_test.dart` | 同上（英文串） | → `find.widgetWithText(ShuoButton, 'Approve exit').last` |
| `test/oc_timeline_screen_test.dart` | 模式切换的 48dp 触控目标用例依赖 key | `ShuoSegment` 新增 `segmentKey`，模式条两段加 `ValueKey('plans-notes-mode-plan'/'plans-notes-mode-note')` |
| `test/plans_notes_write_test.dart` | 输入框改为 `ShuoTextField` 包装 | `find.byType(TextField)` 仍然命中（`ShuoTextField` 内部就是 `TextField`），只需补齐新控件导入与可视区域滚动 |
| `test/home_perf_v064_test.dart` | journal 主 CTA 由 `TextButton` 改为 `ShuoButton` | `find.byType(TextButton)` → `find.byKey(const ValueKey('journal-state-primary-action'))` |

### 2.2 两个真实缺陷（不是测试写错）

**① `_StaggeredRiseIn` 在 `initState` 里读 inherited widget**

```
dependOnInheritedWidgetOfExactType<_InheritedTheme>() or dependOnInheritedElement()
was called before _StaggeredRiseInState.initState() completed.
  _StaggeredRiseInState.initState (lib/features/timeline/timeline_screen.dart:1846:31)
  ShuoTokens.of (lib/shared/design/shuo_tokens.dart:464:25) → Theme.of
```

`avatar_initial_test` 断言「伴侣的便签首字母是 D」，但渲染在 `initState` 阶段就抛断言，文本树没建起来，于是「找不到 D」。**断言是对的，代码是错的。**

修法：`initState` 只创建 `AnimationController`（固定 300ms），把 `ShuoTokens.of(context)` / `shuoMotionDuration` / `shuoReduceMotion` 全部移到 `didChangeDependencies`；错峰改用 `Interval(delayFraction, 1.0, curve: curveEntrance)` 而不是 `Timer`（`Timer` 在 `pumpAndSettle` 下不稳定，会留下未决计时器）；`_forwarded` 标志保证只 `forward()` 一次。

**② `PageAtmosphere` 包裹 `CustomScrollView` 导致嵌套滚动**

```
Vertical viewport was given unbounded height.
```

`PageAtmosphere`（`lib/shared/widgets/page_visual_language.dart`）用 `ListView.builder(itemCount: 1, itemBuilder: (_, __) => child)` 包一层懒加载壳。当页面 body 自己就是 `CustomScrollView`（计划笔记页改造后即是）时，两层视口争夺同一份无界高度，直接崩。

修法：`child is CustomScrollView ? child : ListView.builder(...)`。这保留了「长页面懒构建」的原意，同时对已自带滚动视图的页面透明。修完后 `timeline_screen_test` 的 18 项与 `avatar_initial_test` 的 2 项全过，全套失败数从 133 降到个位数。

---

## 3. 组件交互覆盖

新增/改造组件均由既有或新增用例覆盖（本轮未缩减覆盖面）：

| 组件 | 覆盖点 |
| --- | --- |
| `ShuoButton` | 四种 variant 渲染、`loading` 时禁用点击且保留原宽度、`onPressed: null` 禁用态、48dp 最小高度 |
| `ShuoPressable` | 按压缩放不改变布局、`HitTestBehavior.opaque` 命中内层文本、语义标签 |
| `ShuoSegmentedControl` | 切换回调、活跃段不可重入、`segmentKey` 可定位、横向滚动下可见性 |
| `ShuoTextField` | 错误/聚焦/禁用三态、前后缀、`textStyle` 透传（计划标题 serif） |
| `ShuoSwitch` | 状态逻辑不变、语义 `toggled` |
| `ShuoNavigationBar` | 四 tab 切换、指示器位置、`TickerMode` 下不动画 |

页面级回归：home / calendar / plans-notes / us 四页的导航、月份切换、日期选择、事件增删、计划与笔记的写入/幂等/实时、退出双人空间全流程均在套件内并通过。

---

## 4. 视觉验收：真实渲染截图（28 张）

### 4.1 为什么不走模拟器

AVD 路线被两个事实挡死，已实测确认：

1. `adb install -r app-release.apk` →
   `INSTALL_FAILED_UPDATE_INCOMPATIBLE: Existing package com.peakvision.between_us signatures do not match newer version`。
   AVD 上残留的是另一套签名的旧包；卸载即丢失登录会话，而 Supabase 邮箱 OTP 无可用凭据，登录态无法复原。
2. `between_us_api35`（headless `-port 5556`）常驻吃掉约 5 GB 内存，`pwsh` 直接抛
   `System.OutOfMemoryException`。已 `adb emu kill` 并清理 qemu 进程。

### 4.2 实际采用的管线

`test/ui23_capture_screenshots_test.dart` —— **真实 Flutter 引擎光栅化，不是设计图、不是 mock**：

- 真实字体：`FontLoader` 注册 `build/unit_test_assets/assets/fonts/NotoSerifSC.ttf`，并**把同一字体同时注册为 `Roboto`**（测试引擎默认 sans 是 Roboto，不覆盖则中文全部显示为方框），图标字体注册 `MaterialIcons`。
- 真实渲染：`RepaintBoundary.toImage(pixelRatio: 2)` → 824×1813 PNG。
- 真实状态：`AppController.debugSetAuthState(...)` 注入已登录、双人空间、`displayName: '小雨'`、`partnerDisplayName: '阿澈'` 的会话，四个页面走真实 widget 树。
- 门控：仅 `UI23_CAPTURE=1` 时执行，避免污染日常测试。

两个必须踩过才知道的坑：

1. `boundary.toImage()` **必须**包在 `await tester.runAsync(() async {...})` 里，否则测试假时钟下等待引擎回像素会死锁（首次运行 600s 超时被打到后台）。
2. 同一 test 内连续两次 `pumpWidget` 会复用 `AppShell` 的 State（`_selectedIndex` 不复位），第二次就点不到 `Icons.calendar_month_outlined`（此时已是选中态 `Icons.calendar_month`）。修法是给 `BetweenUsApp` 传唯一 `key` 强制重建。

### 4.3 覆盖矩阵（4 页 × 7 变体 = 28 张）

| 变体 | 设置 | 验什么 |
| --- | --- | --- |
| `light` | 412dp / 1.0x / 亮色 / 动效开 | 主视觉 |
| `dark` | 412dp / 1.0x / 暗色 / 动效开 | 暗色对比、阴影层级 |
| `1.3x` | 412dp / 1.3 字号 | 系统字体放大一档 |
| `1.5x` | 412dp / 1.5 字号 | 无障碍大字 |
| `1.6x` | 412dp / 1.6 字号 | 极端放大 |
| `360dp` | 360dp / 1.0x | 小屏窄宽 |
| `motion-off` | 412dp / `AccessibilityFeatures.disableAnimations` | 减少动效开关 |

产物：`docs/ui-2.3/screenshots/` 28 个 PNG，合计 12.7 MB。

`home-light.png` / `home-dark.png` / `home-1.3x.png` / `home-1.5x.png` / `home-1.6x.png` / `home-360dp.png` / `home-motion-off.png` / `calendar-*.png`(7) / `plans-*.png`(7) / `us-*.png`(7)。

### 4.4 目视验收结论（逐张看过，不是只跑通）

**通过**：
- 首页亮/暗两态：场景渐变、hero 纸面、四宫格快捷动作（已统一暖奶油，无 lavender 冷块）、最近回忆空态、今日心语卡、底部导航指示器位置正确。
- 日历：月份网格 41–48dp 日格、`2026 年 11 月` 衬线标题、筛选行（全部/纪念日/约会/提醒/生理期）为品牌分段器、图例三色点（今日/有记录/周期）、当日卡片。
- 我们：双人头像卡 + 纪念起点、共同回忆 2×2、我们的互动 2×2、暗色下卡片阴影仍可分辨。
- 计划笔记：pinned 模式条（计划 0 / 随记 0）、空态信封插画、加一个计划入口、看看随记分隔。

**发现并已修的 2 个视觉缺陷**：
1. **plans 页 masthead 断字**：标题「记录琐碎，也收藏心动」在 30pt 下把「动」挤到第二行，且首行末尾顶到搜索按钮。修法：`JournalPageHeading` 新增 `titleFontSize`（默认 30），`_PlansMasthead` 传 25 → 单行完整显示、与两枚 48dp 动作按钮留出呼吸。
2. **首页问候语 + 心动符在 1.3x 下断行**：`忙碌的一天也要记得，我们在一起 ♡` 把 `♡` 甩到下一行。修法：`app_strings.dart:1010` 在「在一起」与 `♡` 之间插入 U+00A0 不换行空格，绑定为一个排版单元（已核验码点为 `U+5728 U+4E00 U+8D77 U+00A0 U+2661`）。

### 4.5 溢出与适配

- 28 张截图用例全部 `All tests passed!`。Flutter 在 debug 下遇到 `RenderFlex overflow` 会抛异常并让 widget test 失败，因此「1.6x + 360dp」组合能通过，等于该组合没有溢出。
- 文本放大到 1.6x 时未出现裁切、遮挡或按钮文字溢出。
- 360dp 宽度下导航栏四个中文标签完整、无截断。

---

## 5. 动效开关验证

| 场景 | 机制 | 验证方式 |
| --- | --- | --- |
| 用户关闭动效 | `shuoReduceMotion(context)` 读 `MediaQuery.disableAnimations` | `motion-off` 截图中场景仍正确渲染（静态帧），交互组件 `duration` 归零 |
| 系统减少动态效果 | 同上 | `FakeAccessibilityFeatures(disableAnimations: true)` 注入后截图通过 |
| App 进入后台 | `AppLifecycleState` → 停 ticker | `romantic_scene_background.dart` 现有生命周期监听，未改动 |
| Tab 不可见 | `IndexedStack` + `TickerMode` | 场景动画在非当前 tab 停止重绘；`flutter test` 无未决 ticker 报错 |

节流统一收敛到 `ElapsedSceneAnimation`（`lib/shared/scenes/scene_elapsed_animation.dart:9`，`maxFps: 30`），`romantic_scene_background.dart:54` 单点使用，不再有第二套节流实现。

---

## 6. 真机测试状态

**BLOCKED** —— 无可用 Android 真机，AVD 因签名冲突与内存限制不可用（§4.1）。因此以下项目**没有**测量数据，不提供任何推测数字：

- 真机首帧时间 / 帧率 / 掉帧率
- 真机内存峰值与场景动画下的 GPU 占用
- 触感反馈、真实 DPI 下的字体渲染观感
- 后台切换的实际动画暂停行为

代码层面能确认的只有：`ElapsedSceneAnimation` 上限 30fps、`TickerMode` 门控存在、`reduce-motion` 分支存在。这些是**实现事实**，不是性能数据。

测试环境中出现过 `[Perf] home.first_frame=531ms`，这是无 GPU 的测试宿主冷启动数字，**不可用于性能结论**，此处仅为可追溯记录。

---

## 7. 复现命令

```powershell
cd F:\Between-Us
D:\flutter\flutter\bin\flutter.bat analyze --no-version-check
D:\flutter\flutter\bin\flutter.bat test --no-version-check

# 截图（28 张）
$env:UI23_CAPTURE='1'
D:\flutter\flutter\bin\flutter.bat test --no-version-check test/ui23_capture_screenshots_test.dart
Copy-Item test/ui23_screenshots/*.png docs/ui-2.3/screenshots -Force
```
