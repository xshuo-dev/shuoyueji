# 视觉基准还原审计（P0）

> 目标：解释「为什么 2026-11-12 原版的自然背景、玻璃质感、空间层次在 UI 2.3 中消失」，并定位造成丢失的真实代码提交。
> 方法：只读 Git 审计，不做任何推测性重绘。基准为用户提供的四张 2026-11-12 真机截图（首页 / 日历 / 我们 / 计划笔记）。

## 1. 基准提交定位

| 项 | 值 |
| --- | --- |
| 截图日期 | 2026-11-12 |
| 当天最后提交 | `dcc8f12 chore(release): bump version to 0.7.0+7000` |
| 其后到稳定基线 | `e981d76 feat(ui21)` → `b9b3010 feat(ui211)` → `227a036 feat(ambient3)` → `36e8fe4 feat(ui22)` → `0f2f4f9`（UI 2.2.1 稳定基线） |
| UI 2.3 分支提交 | `c638885` → `f608e3f` → `ec01495` → `36d2917` → `1641b89` |

结论：截图对应 `dcc8f12`，视觉退化的大部分发生在 `227a036`（ambient3）与 `0f2f4f9` 之间的「全面程序化重绘」阶段，UI 2.3 的 `c638885` 在此基础上继续放大。

## 2. 页面结构差异

| 页面 | 原版（dcc8f12） | UI 2.3（HEAD 前） | 判定 |
| --- | --- | --- | --- |
| 首页 | 场景照片底板 + 照片 hero + 天数卡 + 下一个纪念日 + 2×2 快捷格 + 今日彼此 + 最近的回忆 + 今日心语 + 品牌页脚 | 纯渐变底 + 排版式封面（姓名块 + chip） + 1×4 快捷格 + 无 eyebrow/品牌行 | 氛围与节奏双丢失 |
| 日历 | 月湖山水照片 + 玻璃日历卡 + 胶囊筛选（带彩点） + 近期事项 | 程序化渐变 + 下划线式筛选 + masthead 强制白字 | 山水丢失、筛选退化 |
| 我们 | 银河照片 + 玻璃双人卡 + 「我们的空间 / 共同回忆」2 列磁贴 | 程序化渐变 + 单列 chevron 行 + 「个人资料与管理」合并组 | 星空与分组丢失 |
| 计划笔记 | 枫叶照片（右上）+ 全宽胶囊模式切换 + 计划卡片 | 程序化渐变 + 下划线式模式标签 | 枫叶与切换观感丢失 |

## 3. 根因逐条（含文件与行）

### 3.1 照片底板被程序化绘制替换（背景丢失的主因）

`lib/shared/scenes/romantic_scene_background.dart` 的 `_rasterStaticLayer(bool isDark)`：原版是

```dart
Image.asset(
  SceneArtAssets.pathFor(kind),
  fit: BoxFit.cover,
  alignment: Alignment.topCenter,
  filterQuality: FilterQuality.high,
)
```

并在暗色叠加 `AppTheme.deepNight.withValues(alpha: 0.42)`。`227a036` 起改为纯 `CustomPaint(painter: AmbientSceneArt(kind:, isDark:))`，位图只在 `errorBuilder` 里兜底。

`lib/shared/widgets/dreamy_scene_backdrop.dart:121`（首页与日历走这条路径）同样只画 `AmbientSceneArt`。

四个位图资产始终存在且未改动：`assets/scenes/{home_rose_garden, calendar_moon_lake, notes_autumn_maple, us_milky_way}.webp`（1080×2400，361/284/248/361 KB），`pubspec.yaml:75` 仍声明 `assets/scenes/`。

### 3.2 玻璃卡面被改成不透明纸面

`lib/shared/widgets/page_visual_language.dart` 的 `PageSurfaceCard.build`：

- 注释原文：`Opaque paper, not glass: the scene stays behind the card, the content never sits on a washed-out translucent panel.`
- `fill` 全部取不透明 token（`surface / surfaceMuted / surfaceSunken / nightElevated / nightSurface / ShuoAccents.surfaceTertiaryDark`）；
- `fillOpacity!.clamp(0.85, 1.0)` —— 显式禁止真透明；
- 默认圆角由 `AppTheme.radiusXl`(22) 降为 `tokens.radiusLg`(18)。

原版配方（`dcc8f12`）：primary light `paper@0.72`、secondary light `#FFFAF6@0.66`、tertiary light `warmGray50@0.56`；primary dark `nightSurface@0.68`、secondary dark `nightElevated@0.60`、tertiary dark `#231D1F@0.52`；边框 light `hairline` / `hairline@0.8` / `warmGray200@0.7`，dark `white@0.08 / 0.07 / 0.06`；阴影 light `roseInk@0.04, blur 22, offset (0,12), spread -14`；`fillOpacity.clamp(0.0, 1.0)`。

**注意**：`BackdropFilter` / `ImageFiltered` 在 `dcc8f12`、`0f2f4f9`、HEAD 三个 ref 中均为 **0 处** —— 原版的「玻璃」是半透明卡面叠在照片上，不是高斯模糊。复原时不得引入模糊层。

### 3.3 日历 masthead 与筛选行

- `lib/features/anniversaries/anniversaries_screen.dart:1744` `_CalendarMasthead.build` 硬编码 `onDarkBackground: true`（`dcc8f12` 未传此参数），导致深色文字场景被强制白字；`:1089`（未配对空态）与 `:1253`（`PageSectionHeader`）同样硬编码。
- `_CalendarFilterBar` 的历史实现把原版胶囊（`_FilterChipRow`，`dcc8f12:2416`，`FilterChip` + 5×5 彩点 + `StadiumBorder`）换成了「文字 + 2px 玫瑰下划线」，注释原文：`Serif-free tab: on the moon-lake scene the old cream pill read as a form control pasted onto the artwork.`
- `lib/shared/scenes/scene_config.dart` 的 `SceneConfig.moonLake.hasDarkTop` 为 `true`，与浅色雾山底板不符。

### 3.4 我们页分组与磁贴

- `lib/features/settings/settings_screen.dart` 的原版分组是「我们的空间（纪念日 / 我的资料 / 设置与更多 / 空间状态）→ 共同回忆（时光信箱 / 一起完成的 100 件事 / 我们的时光轴 / 年度报告 / 节日惊喜 / 回忆导出）」。
- UI 2.3 期间被改成「我们的互动（问答 / 计划笔记 / 纪念日）→ 共同回忆（4 项）→ 个人资料与管理（5 项）」，且 `_SpaceModule` 从 2 列 `Wrap` 磁贴改成单列 chevron 行 + `Divider`。

### 3.5 首页 hero、快捷格与 header

- `_HomeHero` 的空封面构成（`_MonogramWatermark` + `add_photo_alternate_outlined` + `coverEmptyTitle` + `coverEmptyHint`）被替换为排版式姓名块 + chip，并与下方签名胶囊的「等待另一半加入」文案重复；`_MonogramWatermark` 类被整体删除。
- `_QuickActions` 由 2×2 改为 1×4。
- `_HomeHeader` 的三段式（`日期 · 我们的空间` eyebrow → 品牌名 + `Between Us` → 品牌口号）被换成「晚上好 / 忙碌的一天也要记得」。

### 3.6 计划笔记模式切换

`_ModeToggle`（原版：`padding 4` 的胶囊壳 + 两个等宽 `_ToggleChip`，激活侧填充玫瑰）被换成两个下划线式标签，注释原文：`The old full-width pill read as a form control and consumed 72dp of every scroll position.`

## 4. 必须保留的工程成果（本次不得回退）

1. 动效硬化提交 `ec01495`：`SceneFrameGate`、`FpsCappedAnimation`、`ElapsedSceneAnimation(cycleSeconds:)`、shader 缓存。
2. 花瓣三层景深、枫叶多形态、流星随机+发光拖尾。
3. `ShuoTokens` / `ScenePalette` / `SceneAccents` / `ShuoAccents` 四层色板与 `copyWith` 补全。
4. `ShuoButton` / `ShuoSwitch` / `ShuoTextField` / `ShuoSegmentedControl` / `ShuoPressable` / `ShuoBottomSheet` / `ShuoSnackBar` / `ShuoEmptyState` 等品牌组件与 48dp 触控规范。
5. 全部业务功能、Supabase 契约、数据库结构与既有数据。
6. 907 项测试与 golden 基准。

## 5. 还原策略（本次执行的边界）

- **只还原视觉构成**（底板、玻璃 alpha、圆角、分组、磁贴形态、胶囊形态），**不还原实现细节**：还原后的胶囊仍是品牌化 `ShuoPressable` 组件而非 stock `FilterChip`；玻璃卡仍走 token 而非 `AppTheme.paper` 字面量。
- 页面结构以 `dcc8f12` 为准，token 与组件以当前设计系统为准。二者冲突时：**观感取 dcc8f12，实现取当前系统**。
