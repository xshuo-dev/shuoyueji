# UI 2.3 — 实施基线记录（P0）

**记录时间**：2026-11-25
**项目**：`F:\Between-Us`（烁悦纪 Between-Us，Flutter，Android-first）

---

## 1. Git 状态

| 项 | 值 |
| --- | --- |
| 当前分支 | `ui23/premium-redesign` |
| 基线提交（UI 2.2.1 冻结） | `0f2f4f9 feat(ui): refine touch targets and accessibility for 2.2.1` |
| 上一级提交 | `36e8fe4 feat(ui22): premium quality upgrade across the four main tabs` |
| 上一级提交 | `227a036 feat(ambient3): rebuild four layered scene backgrounds` |
| 工作区 | 干净起点（分支创建于 `0f2f4f9`），本轮改动未提交 |
| 远端 | 未推送（按任务要求，本次只做本地提交） |

未提交改动统计（本轮结束时）：

```
18 files changed, 1084 insertions(+), 963 deletions(-)
+ 11 个新增组件文件（lib/shared/design/*.dart、lib/shared/widgets/shuo_navigation_bar.dart）
+ 2 个删除文件（lib/features/home/widgets/couple_overview_card.dart、daily_note_card.dart）
+ docs/ui-2.3/（本目录）
+ tool/ui23_shots/（截图取证装置）
```

## 2. 受保护资产（本轮未触碰）

| 资产 | 状态 |
| --- | --- |
| `supabase/migrations/` | 未改动 |
| RPC / RLS 定义 | 未改动 |
| `lib/app/supabase_config.dart` | 未改动 |
| `android/app/key.properties`、JKS | 未读取、未修改 |
| `build/app/outputs/**/0.8.0` 既有 APK | 未覆盖 |
| 业务模型与仓储（`lib/data/`） | 未改动 |

## 3. 工具链

| 项 | 版本 |
| --- | --- |
| Flutter | 3.47.3（stable） |
| Dart | 3.13.3 |
| 字体资源 | `assets/fonts/NotoSerifSC.ttf`（衬线主字体） |

## 4. 主题与设计系统现状（实施前）

- `lib/app/app_theme.dart`：Material 3 `ThemeData`（明/暗），扁平色常量 + 明暗色板 + 字体 + 组件主题；`splashFactory: NoSplash.splashFactory`（全局无涟漪）。
- `lib/shared/design/shuo_tokens.dart`：`ShuoTokens extends ThemeExtension`，UI 2.1 引入的设计令牌单一真源。
- `lib/shared/design/shuo_pressable.dart`：house 交互件（缩放 0.97 + 下沉 1px、48dp 目标、无涟漪、聚焦环、语义）。
- 场景层：`lib/shared/scenes/*`（`ambient_scene_art.dart`、`scene_static_painters.dart`、`scene_elapsed_animation.dart` 等）。

## 5. 四个主页面文件

| 页面 | 文件 | 行数（实施前） | 行尾 |
| --- | --- | --- | --- |
| 首页 | `lib/features/home/home_screen.dart` | 2934 | CRLF |
| 首页（今日心语） | `lib/features/home/today_together_card.dart` | 1142 | CRLF |
| 日历 | `lib/features/anniversaries/anniversaries_screen.dart` | 3595 | CRLF |
| 计划笔记 | `lib/features/timeline/timeline_screen.dart` | 2740 | 混合 |
| 计划笔记（评论） | `lib/features/timeline/entry_comments_section.dart` | 763 | LF |
| 我们 | `lib/features/settings/settings_screen.dart` | 2783 | CRLF |
| 我们（资料） | `lib/features/settings/profile_screen.dart` | 680 | LF |

> 行尾差异是硬约束：CRLF 文件必须用字节级补丁修改，否则整文件换行符改写会产生数百行噪声 diff。

## 6. 审计基线

设计审计见 [`DESIGN_AUDIT.md`](./DESIGN_AUDIT.md)：首页 15 项、日历 12 项、计划笔记 14 项、我们 8 项，外加共享设计系统 5 类核心缺口。本轮实施以该清单为验收对象。

## 7. 测试基线

| 项 | 实施前 |
| --- | --- |
| `flutter test` | 891 passed / 1 skipped |
| `flutter analyze` | No issues found |
| 适配门禁 | 360/393/412dp × 1.0/1.3/1.5/1.6x 全部无溢出 |
| 动效取证 | Ambient Background 3.0 装置（`docs/ambient-background-3/`） |
