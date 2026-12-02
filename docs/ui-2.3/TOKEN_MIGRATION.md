# UI 2.3 — Token 迁移清单与颜色使用审计

> 基线 `0f2f4f9` → 分支 `ui23/premium-redesign`。本文回答两件事：**改了哪些色、为什么这么改**，以及**现在还能不能绕过 token**。

---

## 1. 三真源问题的收敛结果

审计（`DESIGN_AUDIT.md` §1.1）指出同一批颜色同时存在于三处：`AppTheme` 扁平常量、`ShuoTokens` 主题角色、场景层内联裸 HEX。UI 2.3 之后的分工是：

| 层 | 文件 | 数量 | 谁可以引用 |
| --- | --- | --- | --- |
| 主题角色（浅/暗双值） | `lib/shared/design/shuo_tokens.dart` | 32 个 `Color` 字段 + 64 个镜像常量 | 页面、组件、文字、边框、表面 |
| 主题镜像（`static const`） | `lib/shared/design/shuo_tokens.dart` | 64（`light*` 33 / `dark*` 33，含 2 个别名合并） | `AppTheme` 的常量层 |
| 页面美术色 | `lib/shared/design/shuo_accents.dart` | 17 | 仅 painter / 插画 / 背景 |
| 场景明度阶梯 | `lib/shared/scenes/scene_accents.dart` | 273 | 仅场景 painter |
| 场景语义角色 | `lib/shared/scenes/scene_kind.dart` (`ScenePalette`) | 26 | 仅场景 painter |

**AppTheme 与 ShuoTokens 的双真源已经消解**：`AppTheme` 不再自持字面量，改为引用 `ShuoTokens` 的 `static const` 镜像。之所以需要镜像而不是直接 `ShuoTokens.light.x`，是因为 Dart 的 const 求值器**不能读 const 对象的 final 字段**——`static const Color a = ShuoTokens.light.ink;` 会报 `const_eval_property_access`（实测 49 处）。镜像常量让 `AppTheme` 保持 const 语义，同时数值只有一个来源。

**值零改动**：79 个原有色值逐一比对，失配 0 / 丢失 0 / 删除 0。等价别名合并 2 组：`blushAccent → berry`、`sage → mint`。33 个不在 `ShuoTokens` 语义里的历史常量（`berry`/`mint`/`fog`/`peach`/`warmGray200`/`warmGray400`/`nightCard`/`wineDeep`/`darkPeach`/`darkSage`/`warmWhite25` 等，含 hero 专用色、alpha 混合描边色、`authAccentCircle`）保留为 AppTheme-only 字面量，并在原处注释标注「非 token，勿扩散」。

---

## 2. 场景层裸 HEX 迁移（285 处）

审计点名场景层 200+ 处裸 HEX。实际扫描出 **285 处**，分布在 5 个文件 + 1 个光栅文件：

| 文件 | 迁移前裸 HEX | 迁移后 |
| --- | --- | --- |
| `lib/shared/scenes/ambient_scene_art.dart` | 111 | 0 |
| `lib/shared/scenes/art/maple_galaxy_accents.dart` | 106 | 0 |
| `lib/shared/scenes/scene_static_painters.dart` | 31 | 0 |
| `lib/shared/scenes/art/rose_moon_accents.dart` | 21 | 0 |
| `lib/shared/scenes/scene_animated_painters.dart` | 15 | 0 |
| `lib/shared/scenes/raster_scene_animations.dart` | 1 | 0 |

**为什么不能做全局替换**：这些色值是渐变 stop，同一色相在不同场景里承担不同明度角色。全局替换成单个语义名会把 56 级琥珀压成一个值，渐变直接断层。做法是把它们按「色族 + 明度」编号建阶梯（`amber01…amber56`、`rose01…rose25`、`sky01…sky11` 等 273 个常量），**值逐个保留**，只把「写在 painter 里的数字」换成「有名字的数字」。

**等价性证明**：脚本从 `git show HEAD:<file>` 提取迁移前的全部唯一色值（273 个），与 `SceneAccents` 的 273 个常量比对，结果 `missing 0 / extra 0`。因此渲染像素零变化 —— 这也解释了为什么截图对比里场景层没有任何视觉漂移。

可复跑脚本：`tool/migrate_scene_colors.ps1`（HSV 判族：`s<0.14 → neutral`；`h≥330|h<12 → rose/wine`；`<30 → sand/clay`；`<50 → amber`；`<70 → gold`；`<160 → sage`；`<200 → lake`；`<250 → sky`；`<290 → lilac/violet`；其余 `plum`）。

---

## 3. 页面级彩色裸 HEX 迁移（22 处）

场景层清零后，页面层还剩 22 处。这些不是「场景伴生色」，也不是主题语义——它们是**某张插画的具体色**（hero 暗渐变、通知页背景端点、花瓣色、纸面 wash），因此收进新文件 `shuo_accents.dart`：

| 文件 | 位置 | 原值 | 现引用 |
| --- | --- | --- | --- |
| `lib/features/home/home_screen.dart` | hero 暗渐变三停 | `#2A2225` / `#251D20` / `#211B1D` | `ShuoAccents.heroShadeTop/Mid/Bottom` |
| `lib/features/notifications/notifications_screen.dart` | 背景渐变端点 | `#211B21` / `#F6EAE8` | `notificationNightEnd` / `notificationCreamEnd` |
| `lib/shared/widgets/ambient_effect.dart` | 花瓣 tint 五色 + 落影三色 | `#E8B3BF` `#F2C9D2` `#F7E3DF` `#B98190` `#D8BA93` `#7A3543` `#6E3442` | `petalRose` `petalMist` `petalCream` `roseDust` `champagneWarm` `roseDeepInk` `roseDeepShade` |
| `lib/shared/widgets/journal_empty_illustration.dart` | 暗色信封 | `#5E424B` | `envelopeFillDark` |
| `lib/shared/widgets/page_visual_language.dart` | tertiary 暗表面 | `#231D1F` | `surfaceTertiaryDark` |
| `lib/shared/widgets/paper_atmosphere.dart` | 纸面 wash 三段 | `#8A6A5C` `#B07C7C` `#C6A177` | `paperWarmBrown` `paperRose` `paperGold` |
| `lib/shared/widgets/petal_drift.dart` | 花瓣基色 | `#E8B3BF` | `petalRose`（与 ambient_effect 去重） |

---

## 4. 迁移后全库裸 HEX 分布（`lib/`）

| 文件 | 剩余 | 性质 |
| --- | --- | --- |
| `lib/shared/design/shuo_tokens.dart` | 71 | **真源**：32 个角色 × 浅/暗 + 镜像 |
| `lib/shared/scenes/scene_accents.dart` | 273 | **真源**：场景阶梯定义 |
| `lib/app/app_theme.dart` | 118 | 33 个 AppTheme-only 历史常量 + hero/alpha 派生（已注释标注） |
| `lib/shared/scenes/scene_kind.dart` | 26 | **真源**：`ScenePalette` 语义角色 |
| `lib/shared/design/shuo_accents.dart` | 17 | **真源**：页面美术色 |
| `lib/features/notifications/local_notification_service.dart` | 3 | 非颜色：FNV-1a 哈希种子（`0x811c9dc5` / `0x01000193` / `0x7fffffff`） |

**结论：`lib/` 下已无「页面或组件里内联的彩色字面量」。** 除 `app_theme.dart` 的 33 个历史常量（保留并标注，不做本轮扩散式重构）外，所有颜色字面量都集中在 4 个真源文件里。

---

## 5. lavender 冷色割裂的处理

审计 §1.3 指出 `lavender`（`#DCD6F0`）与暖玫瑰主调冲突，且仅用于首页快捷动作两格。

处理方式：**不改 token 值，改使用方**。首页 `_QuickActions` 的四格由 lavender/薄荷混搭改为统一暖奶油 + `rose`/`gold` 图标语义，冷暖割裂消失。`lavender`/`lavenderSoft`/`lavenderDeep` 三个 token 保留在 `ShuoTokens` 中（含浅/暗值、`copyWith`、`lerp`），当前**无页面消费方**，作为场景冷色对照的备用位；`DESIGN_SYSTEM.md` §1.4 已明确「仅在确实需要冷色对比的极少数场景使用」。

保留而非删除的理由：删除要连带改 `ShuoTokens` 的构造器、`copyWith`、`lerp`、浅/暗两套镜像共 20+ 行，而无消费方时零收益；保留零风险，且语义位仍在文档里。

---

## 6. 防绕过机制

1. **取用纪律**：组件与页面统一 `final t = ShuoTokens.of(context);`，禁止字面量。
2. **明暗双值**：每个角色 token 都提供浅/暗两值，`t.scheme` 自动适配。
3. **新增 token 流程**：先加字段（浅/暗 + `copyWith` + `lerp` + 双镜像），再在组件引用；禁止组件内定义局部色板。
4. **三层边界**：`ShuoTokens`（可交互面）/ `SceneAccents`（场景阶梯）/ `ShuoAccents`（插画关键色）不得交叉引用。
5. **审查门禁**：新增代码若出现 `Color(0x`、裸圆角/间距/字号，视为绕过 token，需返工 —— 本轮把这条门禁从「文档约定」变成「可机械检查」：扫描 `lib/` 的 `0x[0-9A-Fa-f]{8}` 命中数，除 4 个真源文件与 `app_theme.dart`（白名单 + 注释）外必须为 0。

---

## 7. 本次改动规模

`git diff --numstat 0f2f4f9 -- lib test docs`：36 个文件，+2808 / −2641。

单文件最大的五处：

| 文件 | + | − |
| --- | --- | --- |
| `lib/shared/design/shuo_tokens.dart` | 423 | 150 |
| `lib/features/timeline/timeline_screen.dart` | 386 | 432 |
| `lib/features/settings/settings_screen.dart` | 294 | 184 |
| `lib/features/home/home_screen.dart` | 261 | 114 |
| `lib/features/home/today_together_card.dart` | 248 | 255 |

`shuo_tokens.dart` 的净增主要来自 64 个镜像常量与新增的 elevation / blur / iconography / border / motion 字段（见 `DESIGN_SYSTEM.md` §5–§9）。
