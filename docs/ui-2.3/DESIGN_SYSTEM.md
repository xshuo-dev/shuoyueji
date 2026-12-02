# Between-Us UI 2.3 — 设计系统规范（DESIGN_SYSTEM）

**分支**：`ui23/premium-redesign`　**基线**：`0f2f4f9`（UI 2.2.1）
**单一真源**：`lib/shared/design/shuo_tokens.dart` → `ShuoTokens`（`ThemeExtension`）

---

## 0. 总则：单一真源纪律

UI 2.3 的核心目标是**消灭多真源**。UI 2.2.1 存在三套真源：`AppTheme` 扁平色常量、`ShuoTokens`、场景层裸 HEX。UI 2.3 统一为：

| 层级 | 真源 | 说明 |
| --- | --- | --- |
| 品牌主色 / 圆角 / 间距 / 字体 / 阴影 / 动效 | `ShuoTokens` | 全应用唯一入口，`ShuoTokens.of(context)` |
| 场景伴生色 | `ScenePalette`（`lib/shared/scenes/scene_kind.dart`） | 场景层专用低饱和伴生色，独立于品牌主色 |
| 组件外观 | `lib/shared/design/*` + `lib/shared/widgets/page_visual_language.dart` | 一律读 token，不得内联数值 |

**硬规则**：
1. 新代码**禁止**内联 `Color(0x...)`、裸圆角数字、裸间距数字、裸字号；一律取 token。
2. `AppTheme` 的色常量必须引用 `ShuoTokens`，不得另立一套值。
3. 场景 painter 的伴生色必须引用 `ScenePalette`。
4. 任何组件不得自建第二套色板/圆角/阴影。

---

## 1. 颜色 Token（`ShuoTokens`）

### 1.1 表面与墨色（surfaces / inks）

| Token | 浅色 | 深色 | 语义 |
| --- | --- | --- | --- |
| `canvas` | `#F9F5F0` | `#151113` | 页面底色 |
| `canvasDeep` | `#F5EAE4` | `#191416` | 底色加深 |
| `surface` | `#FFFCFA` | `#1E191B` | 卡片/纸面 |
| `surfaceMuted` | `#FBF3EE` | `#262023` | 次级表面 |
| `surfaceSunken` | `#F4E9E2` | `#322B2E` | 凹陷表面（输入框/分段器槽） |
| `hairline` | `#E9DDDB` | `#3A3134` | 细分隔线 |
| `hairlineStrong` | `#DCC9C4` | `#4A4044` | 强分隔线 |
| `ink` | `#352D30` | `#F3EBE3` | 主文字 |
| `inkSoft` | `#5A4C4F` | `#D5C8C1` | 次级文字 |
| `inkMute` | `#76686B` | `#B7A9A4` | 弱化文字 |
| `onDark` / `onDarkSoft` | `#F3EBE3` / `#B7A9A4` | 同左 | 深色背景上的墨色 |

### 1.2 品牌色（brand）

| Token | 浅色 | 深色 | 语义 |
| --- | --- | --- | --- |
| `rose` | `#9F5A65` | `#D99AA5` | 品牌主玫瑰 |
| `roseDeep` | `#9A4F60` | `#D99AA5` | 强调玫瑰（激活/聚焦） |
| `roseInk` | `#7A3543` | `#F0C3CC` | 玫瑰墨色 |
| `roseMist` | `#F8E7E4` | `#3A262B` | 玫瑰雾面 |
| `roseVeil` | `#F8E1E1` | `#332126` | 玫瑰薄纱 |
| `blush` | `#E7B9B1` | `#4A3036` | 腮红粉（描边/点缀） |
| `gold` | `#C6A177` | `#D7B78C` | 香槟金（金线/日期） |
| `goldSoft` | `#EED7B5` | `#3A3026` | 柔金 |
| `wine` | `#64464B` | `#8F6B72` | 酒红 |
| `brown` | `#76686B` | `#9C8D93` | 暖棕（元信息） |

> **别名收敛**：`roseMist` 与旧 `blushMist` 同值（`#F8E7E4`），统一用 `roseMist`；`brown` 与旧 `warmGray600` 同值，统一用 `brown`；`gold` 与旧 `champagne` 同值，统一用 `gold`。禁止再新增同值别名。

### 1.3 语义色（semantics）

| Token | 浅色 | 深色 | 语义 |
| --- | --- | --- | --- |
| `success` | `#6F8F7F` | `#95B5A5` | 完成/成功（mint 语义唯一来源） |
| `warning` | `#C6A177` | `#DDBF94` | 警示 |
| `danger` | `#A03B43` | `#E39AA0` | 危险/删除 |

> **mint 语义统一**：`mint` 只表示「完成」（实心），不得同时表示「未完成」（描边）。未完成态用 `blush`/`gold` 描边。

### 1.4 冷色收敛（lavender）

`lavender`（`#DCD6F0`）为冷紫，与暖玫瑰主调不协调。UI 2.3 起**仅在确实需要冷色对比的极少数场景**使用，快捷动作等暖色区域一律改用 `rose`/`gold` 语义，消除冷暖割裂。

### 1.5 场景伴生色（`ScenePalette` + `SceneAccents`）

场景层（`lib/shared/scenes/`）使用独立低饱和伴生色板，不与品牌主色混用，分两层：

**第一层 `ScenePalette`（语义角色）** — `lib/shared/scenes/scene_kind.dart`，四组场景各一组具名角色：

- **roseGarden**：`roseCream` `#F8F3EF`、`roseMist` `#EAD7DC`、`roseSoft` `#E6AEBB`、`roseMid` `#D997A7`、`roseChampagne` `#EACCB2`、`roseInkVignette` `#B98190`
- **moonLake**：`nightSky` `#AEB9CC`、`nightSkyDeep` `#8D9AB2`、`moonWhite` `#FFF8E9`、`moonGlow` `#F3EDD9`、`lakeBlue` `#93A6B7`、`lakeDeep` `#7C8FA2`、`lakeShine` `#F4EEDC`、`lilac` `#CCC4D2`
- **autumnMaple**：`autumnCream` `#FBF3EA`、`autumnGlow` `#F3D9C4`、`mapleRose` `#A56366`、`mapleClay` `#B77E67`、`mapleGold` `#D8AD88`、`branchBrown` `#86625F`、`paperFade` `#FFFAF4`
- **milkyWay**：`galaxyDeep` `#2B2F4A`、`galaxyMid` `#5C5872`、`galaxyLilac` `#A9A5B8`、`galaxyRose` `#D1A9C2`、`starWarm` `#FFF7EA`

**第二层 `SceneAccents`（明度阶梯）** — `lib/shared/scenes/scene_accents.dart`，**273 个 `static const Color`**。painter 里大量渐变 stop 只是同一色族的明度阶梯，没有独立语义，因此按色族 + 明度编号统一收口：

| 前缀 | 数量 | 色族 |
| --- | --- | --- |
| `rose01…rose25` | 25 | 玫瑰（暖粉主色族） |
| `amber01…amber56` | 56 | 琥珀/秋叶（最大族，枫叶与夜空过渡） |
| `sky01…sky11` | 11 | 夜天蓝紫 |
| `neutral01…` | 若干 | 低饱和中性（`s < 0.14`） |
| `gold` / `lilac` / `plum` / `sand` / `clay` / `wine` / `lake` / `sage` / `violet` | 若干 | 其余具名族 |

`01` 恒为最暗的一档，编号越大越亮。新增场景色时：先判断能否复用已有族值，确实需要新值时**按同一规则追加编号**，禁止回到内联 `Color(0x…)`。

**迁移已完成的文件**（裸 HEX 归零，渲染零变化 —— 273 个常量与迁移前 `git show HEAD` 提取的 273 个唯一值逐一比对，missing 0 / extra 0）：

| 文件 | 替换数 |
| --- | --- |
| `lib/shared/scenes/ambient_scene_art.dart` | 111 |
| `lib/shared/scenes/art/maple_galaxy_accents.dart` | 106 |
| `lib/shared/scenes/scene_static_painters.dart` | 31 |
| `lib/shared/scenes/art/rose_moon_accents.dart` | 21 |
| `lib/shared/scenes/scene_animated_painters.dart` | 15 |
| `lib/shared/scenes/raster_scene_animations.dart` | 1 |
| **合计** | **285** |

可复跑脚本：`tool/migrate_scene_colors.ps1`（按 HSV 自动判定色族并替换）。

### 1.6 页面美术色（`ShuoAccents`）

`lib/shared/design/shuo_accents.dart` 收纳**不属于主题语义**的页面级美术色 —— 它们描述的是某张插画的具体色相，而不是 UI 含义：

| 常量 | 值 | 用途 |
| --- | --- | --- |
| `heroShadeTop` / `heroShadeMid` / `heroShadeBottom` | `#2A2225` / `#251D20` / `#211B1D` | 首页 hero 暗色渐变三段 |
| `notificationNightEnd` / `notificationCreamEnd` | `#211B21` / `#F6EAE8` | 通知页背景渐变端点 |
| `petalRose` / `petalMist` / `petalCream` | `#E8B3BF` / `#F2C9D2` / `#F7E3DF` | 花瓣主色 / 雾粉 / 奶油粉 |
| `roseDust` / `champagneWarm` | `#B98190` / `#D8BA93` | 花瓣伴生玫瑰 / 香槟暖金 |
| `roseDeepInk` / `roseDeepShade` | `#7A3543` / `#6E3442` | 花瓣与光晕的落影 |
| `envelopeFillDark` | `#5E424B` | 空态信封（暗色） |
| `surfaceTertiaryDark` | `#231D1F` | `PageSurfaceVariant.tertiary` 暗值 |
| `paperWarmBrown` / `paperRose` / `paperGold` | `#8A6A5C` / `#B07C7C` / `#C6A177` | 长文纸面 wash 三段 |

**边界**：`ShuoAccents` 只允许被 painter / 插画 / 背景装饰引用；任何「可交互控件、文字、边框、表面」都必须走 `ShuoTokens`。

`01` 编号与 `ShuoAccents` 的分工：**同一色相在一张插画里做明度阶梯 → `SceneAccents`；一张插画里的少数关键色 → `ShuoAccents`。**

---

## 2. 圆角 Token（shape）

| Token | 值 | 用途 |
| --- | --- | --- |
| `radiusXs` | 6 | 小标签、徽章 |
| `radiusSm` | 10 | 小卡片、输入框 |
| `radiusMd` | 14 | 内容卡、评论卡 |
| `radiusLg` | 18 | 主卡片（统一主档） |
| `radiusXl` | 22 | 大面板/hero |
| `radiusPill` | 999 | 胶囊/分段器 |

**规范**：内容卡**只用 `radiusLg`(18) 与 `radiusMd`(14) 两档**，取消 stadium 用于内容卡。旧 28/26/24/20/12/8 等裸值一律归一到上表档位。

---

## 3. 间距 Token（rhythm）

| Token | 值 | 用途 |
| --- | --- | --- |
| `spaceXs` | 4 | 紧凑间隙 |
| `spaceSm` | 8 | 元素内间隙 |
| `spaceMd` | 12 | 元素间 |
| `spaceLg` | 16 | 区块内 |
| `spaceXl` | 20 | 区块间 |
| `space2xl` | 24 | 大区块间 |
| `space3xl` | 32 | 页面级留白 |
| `gutter` | 20 | 页面左右边距 |
| `cardPadding` | 20 | 卡片内边距 |

**规范**：区块间距统一走 `spaceXl`/`space2xl`，卡片外边距统一 `spaceSm`(8)，消除 5/10/32/40 等随手值造成的节奏断裂。

---

## 4. 字体与字号 Scale（`ShuoType`）

衬线（`NotoSerifSC`）承载品牌叙事，无衬线承载数据。

| Token | 字号 | 字重 | 用途 |
| --- | --- | --- | --- |
| `display` | 30 | w600 | 页面主标题 |
| `displaySmall` | 24 | w600 | 次级大标题 |
| `section` | 19 | w600 | 段头标题 |
| `cardTitle` | 16.5 | w600 | 卡片标题 |
| `noteTitle` | 16 | w600 | 笔记标题（UI 2.3 新增） |
| `body` | 15 | 400 | 正文 |
| `bodySmall` | 13 | 400 | 次级正文 |
| `caption` | 12 | 400 | 说明（正文下限） |
| `overline` | 10.5 | w600 | 全大写标签（仅装饰性小标签） |
| `numeric` | 28 | w600 | 统计数字（tabular） |
| `numericHero` | 38 | w600 | 大统计数字（tabular，UI 2.3 令牌化） |
| `bodyEmphasis` | 15 | w600 | 强调正文 |
| `interactiveLabel` | 12 | w600 | 按钮/交互标签 |
| `commentName` | 12.5 | w600 | 评论署名（UI 2.3 新增） |
| `commentBody` | 14 | 400 | 评论正文（UI 2.3 新增） |
| `dateLabel` | 12.5 | 400 | 日期元信息（UI 2.3 新增） |

**规范**：正文下限 12px；评论署名/日期元信息 ≥12.5；统计数字统一 `numeric`/`numericHero` 并启用 tabular figures。禁止 8/8.6/9/9.5/10.5/11/11.5 等散乱字号。

---

## 5. 阴影与 Elevation

| Token | 说明 |
| --- | --- |
| `elevation1`（别名 `shadowCard`） | 卡片阴影（浅色 `#0A3E2A30` 偏移 8/模糊 22/spread −16；深色 `#24000000`） |
| `elevation2`（别名 `shadowFloating`） | 悬浮阴影 |
| `elevation3`（别名 `shadowHero`） | hero 阴影 |

**规范**：
- 浅色卡片统一 `elevation1`。
- **深色卡片不得为 `null`**，统一补 `elevation1`（`nightElevated → deepNight` 的深度差），修复深色层级塌陷。
- 删除各页手写的 `_polaroid`、`_TogetherDaysCard`、`_usPaper` 等自定义阴影，统一走 token。

---

## 6. Blur / Glass Token

| Token | 值 | 用途 |
| --- | --- | --- |
| `blurSm` | 6 | 轻毛玻璃 |
| `blurMd` | 12 | 卡片磨砂 |
| `blurLg` | 20 | 覆盖层磨砂 |
| `blurXl` | 40 | 强模糊 |

派生角色：`glassCard` = surface + `blurMd`；`glassOverlay` = surface + `blurLg`（供 `ShuoBottomSheet` 等使用）。

---

## 7. Iconography Token

| Token | 值 | 用途 |
| --- | --- | --- |
| `iconXs` | 12 | 极小图标 |
| `iconSm` | 16 | 行内小图标 |
| `iconMd` | 20 | 常规图标 |
| `iconLg` | 24 | 强调图标 |
| `iconXl` | 32 | 大图标 |
| `iconLineWidth` | 1.6 | 图标线宽 |

**规范**：`CircleBadge` 等组件的尺寸必须走 iconography token，禁止硬编码 38dp 等裸值。

---

## 8. Border Token

| Token | 值 | 用途 |
| --- | --- | --- |
| `borderHairline` | 0.6 | 细分隔 |
| `borderDefault` | 1.0 | 常规描边 |
| `borderEmphasis` | 1.4 | 强调描边 |

卡片描边统一 `borderDefault`，alpha 口径统一（浅色 `blush` 0.42 / 深色 `nightHairline`）。

---

## 9. Motion Token

| Token | 值 | 用途 |
| --- | --- | --- |
| `durationFast` | 140ms | 按压/微交互 |
| `durationBase` | 220ms | 常规过渡 |
| `durationSlow` | 380ms | 入场/展开 |
| `durationPage` | 240ms | 页面切换（派生） |
| `durationDialog` | 280ms | 弹窗（派生） |
| `curveStandard` | easeOutCubic | 常规 |
| `curveEntrance` | easeOutCubic | 入场 |
| `curveDecel` | easeOutQuart | 减速（`curveEmphasized` 别名） |
| `curveExit` | easeInQuad | 退出 |

**统一 reduce-motion**：所有动效表面必须调用 `lib/shared/design/shuo_motion.dart` 的 `shuoReduceMotion(context)` / `shuoMotionDuration(context, duration)`，不得各自实现。需保留：用户主动关闭动画、系统减少动态效果、App 进入后台、Tab 页面不可见时的暂停。

---

## 10. 触控目标规范

| 场景 | 最小值 |
| --- | --- |
| 独立操作按钮 | 48×48 |
| 整行/整卡可点 | minHeight 48 |
| 日格（日历） | 可视区域与命中区域一致 |
| 弹窗关闭/删除按钮 | ≥48×48（由 40×40 提升） |

统一由 `ShuoPressable`（48dp 命中、无涟漪、语义）承载。

---

## 11. 组件清单与归属

| 组件 | 文件 | 职责 |
| --- | --- | --- |
| `ShuoPressable` | `shuo_pressable.dart` | house 交互件（缩放+下沉、无涟漪、48dp、语义） |
| `ShuoButton` | `shuo_button.dart` | 品牌按钮 primary/secondary/ghost/danger，加载/禁用/按压 |
| `ShuoSwitch` | `shuo_switch.dart` | 品牌开关 |
| `ShuoTextField` | `shuo_text_field.dart` | 品牌输入框（错误/聚焦/禁用/前后缀） |
| `ShuoTooltip` | `shuo_tooltip.dart` | 统一提示 |
| `ShuoSegmentedControl` | `shuo_segmented_control.dart` | 品牌分段选择（滑动玫瑰胶囊） |
| `ShuoInteractiveCard` | `shuo_interactive_card.dart` | 品牌可点卡片 |
| `ShuoBottomSheet` | `shuo_bottom_sheet.dart` | 品牌底部弹层（纸面/磨砂+手柄） |
| `ShuoSnackBar` | `shuo_snack_bar.dart` | 品牌轻提示 |
| `ShuoEmptyState` | `shuo_empty_state.dart` | 统一空态 |
| `ShuoNavigationBar` | `lib/shared/widgets/shuo_navigation_bar.dart` | 品牌化导航栏（rose 渐变胶囊指示器） |
| `PageSurfaceCard` / `PageSectionHeader` / `PageListItem` | `lib/shared/widgets/page_visual_language.dart` | 页面纸面骨架与段头 |

**规范**：禁止在品牌面使用 stock `FilledButton`/`OutlinedButton`/`TextButton`/`InkWell`/`Card`/`FilterChip`；段头统一 `PageSectionHeader`（金线+衬线标题），废除自绘 cream chip 与 `DialogFieldLabel` 段头用法。

---

## 12. 使用规范（防绕过）

1. **取 token**：组件与页面一律 `final t = ShuoTokens.of(context);`，禁止硬编码。
2. **明暗双主题**：每个颜色 token 已提供浅/暗两值，组件须按 `t.scheme` 自动适配，不得写死单一主题值。
3. **新增 token 流程**：需要新语义时，先在 `ShuoTokens` 增加字段（含浅/暗值、`copyWith`、`lerp`），再在组件引用；不得在组件内定义局部色板。
4. **色板三层边界**：品牌语义色走 `ShuoTokens`（可交互面），场景明度阶梯走 `SceneAccents`，插画关键色走 `ShuoAccents`；三者不得交叉引用。
5. **审查门禁**：新增代码若出现 `Color(0x`、裸圆角/间距/字号，视为绕过 token，需返工。
