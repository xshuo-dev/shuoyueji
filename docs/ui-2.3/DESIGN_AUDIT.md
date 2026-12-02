# Between-Us UI 2.3 — 设计审计报告

**分支**：`ui23/premium-redesign`
**基线**：`0f2f4f9`（UI 2.2.1）
**审计时间**：2026-11-25

---

## 一、设计系统现状评估

### 1.1 已有的强项

**视觉语言高度统一且有辨识度**：奶油玫瑰 + 信纸/邮票母题，非模板化。衬线字体（NotoSerifSC）+ 金线分隔 + 花枝/邮戳装饰，气质一致。

**ShuoPressable 是规范的 house 交互件**：AnimatedScale 0.97 + AnimatedSlide 下沉、roseDeep 聚焦环 1.4、FocusableActionDetector、Semantics button/label、minHeight 48、NoSplash——无 ink ripple，语义完整，符合 house pressable 最佳实践。

**场景动画引擎工程化程度高**：
- 精灵缓存（`SceneSpriteCache`，128px 预渲染避免逐帧 tessellate）
- RepaintBoundary 隔离
- FPS 封顶 30（`ElapsedSceneAnimation`）
- 生命周期暂停（后台 / reduce-motion / TickerMode）
- 带状裁剪（`animatedBand`，只动画化顶部区域，避开阅读区）
- 确定性种子可复现

**PageAtmosphere 提供页面级统一骨架**：场景底图 + 奶油/香槟渐变 + PaperAtmosphereOverlay + 可选 sceneVeilColor/sceneTopScrim 径向渐变 + ListView.builder 懒加载。

**Design Tokens 结构完整**：`ShuoTokens extends ThemeExtension`，单一真源，分组齐全（scheme/surfaces/inks/brand/night/semantics/shape/rhythm/motion/depth/typography），明暗双色板，UI 2.2 派生角色（durationPage/durationDialog/curveEmphasized/shadowFloating/cardSheen）。

### 1.2 核心缺口（Premium 升级最大障碍）

**双真源问题**：
- `AppTheme`（`lib/app/app_theme.dart`）的扁平色常量、明暗色板、渐变、spacing/radius/shadow 与 `ShuoTokens` 的值大量重叠，形成两套真源。
- 场景层是第三真源：`ambient_scene_art.dart`（61 处）、`maple_galaxy_accents.dart`（69 处）、`rose_moon_accents.dart`（18 处）、`scene_kind.dart`（26 处）、`scene_static_painters.dart`（23 处）等约 **200+ 处硬编码 `Color(0x...)` 绕过 token**，1:1 token 纪律被打破。

**ShuoTokens.copyWith 字段不全**：只处理 5 个字段，而 `lerp` 是全量，后续加 token 时 copyWith 会静默丢字段。

**Token 缺失**：
- 无 elevation 分级（只有 shadowCard/shadowHero 两档）
- 无 blur / glass / backdrop 令牌
- motion 只有两档缓动，缺 entrance/decel/exit 曲线
- 无 iconography 令牌（图标尺寸/线宽/网格无规范）
- 无 border-weight 语义令牌

**M3 原生控件泄漏**：
- `page_states.dart:45` — `FilledButton.tonalIcon`
- `page_visual_language.dart:709` — `DialogPickerRow` 用原生 `InkWell`
- `feature_tile.dart:21` — 原生 `Card` + `titleMedium`
- `app_page.dart:10` — 裸 `ListView`，不走 atmosphere
- `circle_badge.dart:11` — 硬编码 38dp
- `section_header.dart:12` — 裸 `titleLarge`，与 `PageSectionHeader` 职责重叠

**遗留组件未收敛**：AppPage / CircleBadge / FeatureTile / SectionHeader 各走各的，未接入 atmosphere 与 token。

---

## 二、四页现状问题分析

### 2.1 首页（Home）

**布局结构**：三层 Stack（背景 DreamySceneBackdrop + 氛围 AmbientEffectOverlay + 内容 ListView），11 个区块从"情感封面"到"信息尾部"叙事清晰。但上半屏（hero+签名+快捷+今日+天数）密集堆叠，下半屏（近期+金句+落款）稀疏，整体密度不均。

**15 项视觉问题**：

1. **遗留 Material Card**：`home_screen.dart:2142`（天数空态）、`couple_overview_card.dart:15`、`daily_note_card.dart:15`，违反"品牌面拒绝 stock Card"。
2. **遗留 stock FilledButton**：`today_together_card.dart:315,609,971`、`daily_note_card.dart:52`，带涟漪，与 ShuoPressable 体系割裂。
3. **遗留 stock InkWell**：`today_together_card.dart:255,348,704,772,1065`，应走 ShuoPressable。
4. **死代码**：`CoupleOverviewCard`、`DailyNoteCard` 全仓库无引用，且是 generic Material 风格，应删除。
5. **圆角 off-token**：28（`:2102`）、24（`:2236`）、20（`:1134,2677`）不在 token 体系内。
6. **阴影四套未统一**：shadowCardLight / shadowCard / _polaroid 自定义 / _TogetherDaysCard 自定义。
7. **字号无统一 scale**：几乎每区块不同（8/8.6/9/10/10.5/11/11.5/13/15.5/19/20.5/21.5/22/25/32/34/54），ShuoType 形同虚设。
8. **间距节奏断裂**：尾部 32/40（`:1165,1171`）vs 中段 10/12，上半屏拥挤下半屏稀疏。
9. **触控目标不足**：铃铛 38×42（`:1420`）、查看全部 36（`:2579`）、封面重试小胶囊（`:1755`）均低于 48dp。
10. **_TogetherDaysCard 渐变裸 hex**（`:2233–2234` `0xCC4A3439, 0x99372A2F`），且重色块视觉权重偏高。
11. **& 徽章 8pt**（`:1390`）过小，辨识度低。
12. **_HomeLoadingBlock 高度不统一**：64（`:1126`）vs 96（`:2590`）。
13. **对比度风险**：_TogetherDaysCard since-date white 0.72 对比偏弱；_PartnerActivityBanner champagne #C6A177 对比偏低。
14. **hero 与天数卡叠加拥挤**：`_overlapDays`（`:2116–2168`）窄屏易重叠。
15. **签名胶囊随列表滚动**：`Align` 居中胶囊在 ListView 内会滚走，而非固定于封面，情感锚点丢失。

**首页色彩问题**：
- 色板重复别名：roseMist == blushMist（#F8E7E4）、brown == warmGray600（#76686B）、champagne == gold（#C6A177）。
- mint #7E9B8C 绿色越界，仅出现在遗留 couple_overview_card.dart:30。
- lavender 冷紫与暖玫瑰主调不协调，仅用于快捷动作两格，冷暖割裂。
- 裸 hex：_TogetherDaysCard 渐变、_HomeHero 暗色渐变、AmbientEffectOverlay tint 色板。

**首页关键 widget 行号**：`build` `:867–1180`；`_HomeHeader` `:1197–1413`；`_HomeNotificationBell` `:1415–1517`（38×42 触控不足）；`_PartnerActivityBanner` `:1519–1613`；`_HomeHero` `:1773–2231`（暗渐变裸 hex、相框 28 圆角）；`_polaroid` `:2098–2114`；`_overlapDays` `:2116–2168`（空态遗留 Card `:2142`）；`_TogetherDaysCard` `:2225–2314`（渐变裸 hex `:2233`）；`_QuickActions` `:2318–2375`（lavender 冷色）；`_DreamyQuickTile` `:2377–2437`；`_NextDateCard` `:2441–2541`；`_RecentSection` `:2545–2662`（查看全部 36 触控）；`_HomeLoadingBlock` `:2664–2692`（20 圆角、高度 64/96 不统一）；`_RecentRow` `:2694–2786`；`_DailyQuoteCard` `:2814–2891`；`_BrandFooter` `:2893–2934`；死代码 `couple_overview_card.dart` / `daily_note_card.dart`。

### 2.2 日历（Calendar）

**布局结构**：月网格藏在钉住的 `_CalendarHeaderDelegate` 内，内容 sliver 下滚。"头固定 + 内容下滚"布局。

**12 项视觉问题**：

1. **网格拥挤**（`anniversaries_screen.dart:1710`）：`rowGap=4` 过紧；日格可视仅 30×30，水平 padding 仅 2；数字 + 收藏图标 + 周期条同格堆叠，缺乏呼吸。
2. **事件层级弱**：当日详情、周期卡、事件卡、待办卡四类内容视觉几乎等价，标题字号 16.5/17/16 混用，主次无法区分。
3. **卡片样式不统一**：事件卡边框 `blush.4`、周期卡与待办卡用 `hairline`；阴影 `roseInk.04` vs `roseInk.035` vs 无；只有详情卡走共享 `PageSurfaceCard`，其余三张手写。
4. **通用感强**：大量用标准 `FilterChip`、`FilledButton`、`TextButton`，没有品牌化替换。
5. **触控目标不达标**：卡片内删除按钮与弹窗关闭按钮 40×40，低于 44×44 最小值。
6. **工具按钮可视/热区错位**：min 48 但可视 34×34，点起来比看起来大。
7. **排版混用衬线/无衬线**：标题用 displaySerif，但当日标题与待办事件标题用 titleSmall w700，同层级两种字体族。
8. **小字过小**：星期行 10.5px、倒计时 9.5px、MetaChip 11.5px，低于 12px 正文下限。
9. **图例退化**：6 个 8×8 圆点，默认状态无文字、对比弱、信息不可读。
10. **头部卡片半透明假象**：`_CalendarHeaderDelegate` alpha .96/.98 近全不透明，与"纸面透出场景"理念不一致。
11. **垂直节奏缺失**：内容卡外边距仅 5，区块间仅 SizedBox(10)。
12. **装饰价值低**：空态 BotanicalSprig opacity .32，纯装饰未承担信息或品牌强化。

### 2.3 计划笔记（Plans & Notes）

**14 项视觉问题**：

1. **模式切换滚动消失**：toggle 不在 sticky 位置，滚动后唯一切换控制消失。
2. **_BinderRings 死装饰**：7 个静态 pill，无信息、无动画，被误认为进度条。
3. **Masthead 模式盲**：plans/notes 标题相同，title 参数被忽略。
4. **计划/笔记卡片框架相同**：仅靠内部内容区分，无框架差异化。
5. **同族卡片三套圆角**：18（卡片）/14（评论）/stadium（chip），边框 alpha 0.40/0.28/0.42 不统一。
6. **评论排版过度缩小**：name 10.5、time 9、initial 9.5，全部低于 12.5 正文下限。
7. **评论触控目标低于 44px**：回复/删除行无 min-height，点击区约 20px。
8. **mint 语义混乱**：同卡上 mint 同时表示 done（实心）和 not-done（描边）。
9. **状态徽章语义冲突**：徽章 not-done = blush/champagne，toggle not-done = mint。
10. **列表每次 Realtime 更新重播入场动画**：SoftRiseIn 无 stagger，每次流事件整个列表闪烁。
11. **Masthead 无 scrim**：30pt 标题直接压在枫叶天空上，对比度风险。
12. **笔记无标题**：笔记卡片无标题元素，首行正文当标题用 15.5，与计划标题 17 混级。
13. **brown 是唯一"off"色**：所有日期/元信息都是 brown，无 gold/champagne 用于日期。
14. **通用 Material chrome**：FilterChip + OutlinedButton + AlertDialog 全默认 Material。

### 2.4 我们（Us / Settings）

**8 项视觉问题**：

1. **关系展示薄弱**：Hero 仅"双头像 + 姓名 + 天数"三行，缺关系温度、互动频率、共同记忆等信号。
2. **设置列表泛化**：`SettingsMoreScreen` 是标准 PageListItem 堆叠，与 Us 屏模块化卡片两套列表语言并存。
3. **卡片样式不一致**：`_usPaper`、`PageSurfaceCard`、`_SpaceModuleEntry`、`_HeroRelationshipAvatar`、`_SoftAvatar` 各自重复实现渐变/描边/阴影，同屏圆角 26/18/12/8、阴影三套、描边 alpha 0.40/0.55/0.62/0.32 口径不一。
4. **统计呈现差**：天数数字用临时 44 号衬线，未用 numericHero 令牌、无 tabular、无副数据层级。
5. **段头语言三套并存**：Us 屏自绘 cream chip、设置页用 DialogFieldLabel、资料页用 PageSectionHeader。
6. **深色无阴影致层级塌陷**：所有卡片深色模式阴影为 null，仅靠描边区分，悬浮感消失。
7. **PostmarkStamp 标签硬编码**：`'SHUO 路 YUE'`，"路"字语义不明。
8. **花瓣开关命名与效果错位**：设置页开关名"花瓣动画"但实际驱动 Us 屏银河场景。

---

## 三、UI 2.3 设计规范升级方案

### 3.1 Design Tokens 升级

**补全 copyWith**：补全所有字段，消除静默丢字段风险。

**新增 token 分组**：

```
Elevation:  elevation1 (shadowCard) / elevation2 (shadowFloating) / elevation3 (shadowHero)
Blur:         blurSm (6) / blurMd (12) / blurLg (20) / blurXl (40)
Glass:        glassCard (surface + blurMd) / glassOverlay (surface + blurLg)
Motion Curves: curveEntrance (easeOutCubic) / curveDecel (easeOutQuart) / curveExit (easeInQuad)
Iconography:  iconXs (12) / iconSm (16) / iconMd (20) / iconLg (24) / iconXl (32) / iconLineWidth (1.6)
Border:       borderHairline (0.6) / borderDefault (1.0) / borderEmphasis (1.4)
```

**统一真源**：AppTheme 所有颜色/尺寸改为引用 ShuoTokens，场景层 200+ 处硬编码色逐步收敛到 ScenePalette token 或 ShuoTokens brand 角色。

### 3.2 字体层级规范

保持 ShuoType 现有层级，补充：
- `noteTitle 16`（笔记标题，当前笔记缺标题）
- `commentName 12.5` / `commentBody 14`（提升评论排版）
- `dateLabel 12.5`（日期元信息统一）

### 3.3 卡片规范

**统一卡片族**：
- 圆角：仅 `radiusLg`(18) 和 `radiusMd`(14) 两档，取消 stadium 用于内容卡
- 边框：统一 `hairline` alpha 0.40（浅色）/ `nightHairline`（深色）
- 阴影：浅色 `shadowCard`；**深色补 `elevation1`**（nightElevated → deepNight 的深度差），不再为 null
- 内容卡外间距：统一 8

### 3.4 段头语言收敛

统一为 `PageSectionHeader`（金线 + 衬线标题），废除 Us 屏自绘 cream chip 和 DialogFieldLabel 用于段头。

### 3.5 触控目标规范

- 独立操作按钮：48×48（提升 40×40 到 48×48）
- 整行/整卡：默认 minHeight 48
- 日格：可视区域与命中区域一致，不再"热区大、可视小"

---

## 四、UI 2.3 组件升级清单

| 优先级 | 组件 | 现状 | UI 2.3 目标 |
|--------|------|------|------------|
| P0 | House Button | 缺失，用 M3 FilledButton/OutlinedButton/TextButton | 统一封装 `ShuoButton`（primary/secondary/ghost 三变体），纸面质感，ShuoPressable 交互 |
| P0 | House Switch | 缺失，设置页用原生 Switch | `ShuoSwitch`，品牌按压反馈，与 ShuoPressable 风格一致 |
| P0 | House TextField | 缺失 | `ShuoTextField`，纸面底、blush 描边、品牌聚焦环 |
| P1 | House Tooltip | 缺失，各组件手写 Tooltip | 统一 `ShuoTooltip`，控制显示时长和样式 |
| P1 | House SegmentedControl | 缺失，计划笔记用自绘 _ToggleChip | `ShuoSegmentedControl`，sticky 定位，roseDeep 激活态 |
| P1 | NavigationBar | 原生 NavigationBar + 主题覆盖 indicator | 品牌化自绘指示器：rose 渐变胶囊 + 激活光晕 + 场景联动配色 |
| P1 | House BottomSheet | 缺失，用默认 Material | `ShuoBottomSheet`，纸面/磨砂底，品牌手柄 |
| P2 | House SnackBar | 缺失，用默认 Material | `ShuoSnackBar`，纸面底，暖色调 |
| P2 | House EmptyState | 分散，各页手写 | 统一 `ShuoEmptyState`，接入 journal_empty_illustration |
| P2 | AppPage | 裸 ListView | 接入 PageAtmosphere 或直接由 PageAtmosphere 取代 |
| P2 | CircleBadge | 硬编码 38dp | 接入 ShuoTokens iconography |
| P2 | FeatureTile | 原生 Card | 接入 PageSurfaceCard / ShuoInteractiveCard |
| P2 | SectionHeader | 裸 titleLarge | 合并到 PageSectionHeader |

---

## 五、动效升级方案

### 5.1 保留（不得删除）

- 首页日落花海 + 分层花瓣
- 日历月夜湖面 + 月光 + 波光 + 星点
- 计划笔记秋日枫叶 + 纸片 + 光点
- 我们页面星空 + 短时流星
- 全局浪漫花瓣动效开关
- App 后台暂停 / Tab 切换暂停 / 系统减少动态效果停止
- 动效关闭后页面静态稳定

### 5.2 升级

**统一节流实现**：`romantic_scene_background.dart:302` 的 `_ThrottledSceneAnimation` 与 `scene_elapsed_animation.dart:9` 的 `ElapsedSceneAnimation` 功能重复，合并为一个。

**统一 reduce-motion 工具**：`dreamy_scene_backdrop`、`romantic_scene_background`、`ambient_effect`、`soft_light_wash` 各自实现一遍，抽成统一工具函数。

**动效参数走 token**：painter 内联 duration/频率改为引用 ShuoTokens motion 令牌。

**静态底图位图缓存**：CustomPaint 在尺寸变化时重绘，像 SceneSpriteCache 一样缓存静态底图。

**列表入场动画 stagger**：SoftRiseIn 增加 stagger 延迟，避免 Realtime 更新时整个列表同时重播。

**_BinderRings 升级**：从静态装饰升级为有意义的情侣互动进度可视化，或直接移除。

### 5.3 场景系统收敛

**修枚举不一致**：`DreamyScene { sunsetMeadow, moonLake, starryNight }`（3 项）与 `SceneKind { roseGarden, moonLake, autumnMaple, milkyWay }`（4 项）不对应，且 Dreamy 路径缺 autumnMaple。统一为 `SceneKind`。

**合并两套渲染器**：Painter 路径与静态 painter 路径画的是同一批场景，收敛为一条主路径 + 一套 sprite。

---

## 六、UI 2.2.1 与 UI 2.3 设计对比

| 维度 | UI 2.2.1 | UI 2.3 目标 |
|------|----------|------------|
| Token 真源 | AppTheme + ShuoTokens 双源 + 场景层第三源 | 统一到 ShuoTokens 单一真源 |
| 卡片阴影 | 深色全 null，层级塌陷 | 深色补 elevation1，浅深统一 |
| 卡片圆角 | 26/18/14/stadium 混杂 | 统一 radiusLg/radiusMd 两档 |
| 段头 | 三套语言并存 | 统一 PageSectionHeader |
| 触控目标 | 40×40 低于标准 | 全部 ≥48×48 |
| 字体层级 | 评论/日期过度缩小 | 提升至 token 下限 |
| 按钮 | M3 FilledButton/OutlinedButton/TextButton | 统一 ShuoButton 品牌化 |
| 开关 | 原生 Switch | ShuoSwitch 品牌化 |
| 导航栏 | 原生 NavigationBar + 主题覆盖 | 自绘滑动指示器 + 场景联动 |
| 列表入场 | SoftRiseIn 无 stagger，实时更新重播 | stagger + keyed rebuild guard |
| 笔记标题 | 无标题 | 增加 noteTitle 层级 |
| 关系展示 | 仅头像+天数 | 增加关系温度/互动频率信号 |
| 静态底图 | 尺寸变化重绘 | 位图缓存 |
| 动效节流 | 两套重复实现 | 统一 ElapsedSceneAnimation |

---

## 七、第一阶段交付清单

- ✅ 四页现状问题分析（本文档：首页 15 项、日历 12 项、计划笔记 14 项、我们 8 项）
- ✅ 设计规范与 Design Tokens 升级方案（本文档）
- ✅ UI 2.3 组件升级清单（本文档：P0/P1/P2 三级 13 项）
- ✅ 动效升级方案（本文档）
- ✅ UI 2.2.1 与 UI 2.3 设计对比（本文档）
- ✅ 首页详细审计（15 项问题 + 色彩问题 + 关键 widget 行号）
- ⏳ 四页可运行原型（第二阶段 Flutter 实装，基于本审计方案实施）
