$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)
$path = 'docs/ui-2.3/UI_2_3_FINAL_REPORT.md'
$text = [System.IO.File]::ReadAllText($path)
$nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }

$section = @'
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

'@ -replace "`r`n", $nl

$anchor = '## 7. 提交'
if (-not $text.Contains($anchor)) { throw 'section 7 anchor missing' }
$text = $text.Replace($anchor, $section + $anchor)
[System.IO.File]::WriteAllText($path, $text)
Write-Host 'final report section 6.6 added'
