# 烁悦纪 UI 2.4 升级方案（待确认）

> 基线：`1641b89`（UI 2.3 已交付）　范围：纯前端视觉与交互，不改数据模型、不改 Supabase、不动受保护资产。
> 本文是提案，未开始改代码。确认范围后再落 `DESIGN_SPEC.md` 与实施批次。

---

## 0. 一句话结论

2.3 已经把「设计系统 / 组件 / 动效」的**基础设施**做完了，2.4 要解决的是**读起来是否像一本同一本杂志**：
四个 tab 现在各自是一种色调、一种头部墨色、一种导航材质，首页把「上传封面」放在最显眼的位置，日历的日期详情被挤到首屏之外。
本轮不是再换一次皮，而是建立 **Scene Tone（场景色调契约）+ 每页一个主角**，把四个页面收进同一套编辑式语言里。

---

## 1. 现状诊断（证据）

| # | 问题 | 证据 | 影响 |
| --- | --- | --- | --- |
| D1 | 深色模式底部导航选中态几乎不可见 | `lib/shared/widgets/shuo_navigation_bar.dart:46` 在 dark 用 `t.goldSoft` 作 `activeInk`；`lib/shared/design/shuo_tokens.dart:253` `darkGoldSoft = #3A3026`，导航底 `#1E191B`，对比度 **1.35:1** | 选中 tab 的图标与文字读不出；截图 `us-dark.png` / `home-dark.png` 可见 |
| D2 | 状态栏图标只跟随主题，不跟随场景 | `lib/app/between_us_app.dart:31-40` 全局按 `Brightness` 设置；`lib/app/app_shell.dart:220-250` 只对「我们」页做 `usNight` 特例 | 浅色模式下日历 / 我们页是深紫夜空，状态栏却是深色图标，真机上接近不可见 |
| D3 | 四个 tab 是四种视觉世界 | 首页粉紫花园、日历深紫月湖、计划暖橙枫叶、我们深蓝银河；头部墨色、导航底色都不同 | 切 tab 像换了一个 App；导航栏在深色场景页上像贴上去的一块奶油纸 |
| D4 | 首页第一主角是「上传封面」 | `lib/features/home/home_screen.dart:1827` `_HomeHero` 占首屏约 1/3；无封面时整块是上传引导；`_HomeHeader`（:1251）同时有品牌、月亮章、铃铛、双头像和 `&` 徽标 | 对已配对的用户，最想看的「在一起多少天」被推到下面；顶栏信息重复 |
| D5 | 日历首屏被月网格吃满，详情在折叠线下 | 截图 `calendar-light.png`：月卡约占 55% 高度，「这一天有什么」只露出标题；筛选条在月卡下方 | 日历的核心任务是「看某天发生了什么」，现在要先滚 |
| D6 | 计划页的模式切换器过大，空态占屏 | `lib/features/timeline/timeline_screen.dart:1342` / `:1383`；截图 `plans-light.png` 中「计划 0 / 随记 0」为通栏 64dp 胶囊，空态插画 + 大片空白 | 视觉重量压过内容；空页缺少「直接开写」的入口 |
| D7 | 「我们」页是 2×2 图标网格 | `lib/features/settings/settings_screen.dart:722` `_buildMemoriesSection`、`:768` `_buildManagementSection`；截图 `us-light.png` | 像设置菜单，不像两个人的空间；日期、天数、统计都没有成为主角 |
| D8 | 二级页仍是「另一个 App」 | 22 个 stock `AppBar`、57 处 `BorderRadius.circular(<字面量>)`、116 处 `fontSize: <字面量>`（`auth/`、`memories/`、`longterm/`、`settings/`、`notifications/` 等） | 从主页点进设置 / 回忆，圆角、标题、返回箭头都换了一套；2.3 报告已把它列为「下一轮收敛」 |
| D9 | 图标是 Material rounded 通用图标 | `lib/app/app_shell.dart:182-218` 直接用 `Icons.home_outlined` 等；快捷入口、段头同样 | 品牌识别度止步于字体和配色，没有自己的图形语言 |
| D10 | 夜空场景偏冷，与暖色 token 打架 | `lib/features/anniversaries/anniversaries_screen.dart:1070` moonLake；我们页 milkyWay；卡片 `#1E191B` 是暖棕黑，场景是蓝紫 | 深色模式下卡片与背景不同温，显得脏 |

> 结论：**D1/D2 是缺陷，D3/D4/D5/D6/D7 是结构问题，D8/D9/D10 是完成度问题。**

---

## 2. 升级主张

**「一个场景，一种色调；纸面永远是内容；每页只有一个主角。」**

五条可执行原则：

1. **Scene Tone 契约**：每个场景声明 `paper` 或 `night` 色调；头部墨色、状态栏图标、底部过渡、导航材质全部由色调推导，不再逐页特判。
2. **纸面优先**：场景是气氛，内容永远落在纸上；深色页在底部用 96–120dp 的纸面渐变「落地」，让奶油色导航属于页面，而不是贴纸。
3. **每页一个主角**：首页 = 相伴天数与封面；日历 = 选中的这一天；计划 = 正在写的这一条；我们 = 两个人。
4. **编辑式层级**：eyebrow（栏目签）→ 衬线标题 → 说明 → 内容；四个页面统一使用同一套 masthead 节奏。
5. **无障碍是底线**：所有正文 / 选中态 ≥ 4.5:1，大字 ≥ 3:1；1.6× 字号不溢出；自绘装饰不进语义树。

**签名元素（2.4 的记忆点）**：首页把封面做成**一本只属于两个人的杂志封面**——封面图（或纯排版封面）上压刊头、名字与「在一起 1,234 天」，而不是一个上传占位框。

---

## 3. 三档范围

| 档 | 内容 | 预计工时 | 风险 | 适合 |
| --- | --- | --- | --- | --- |
| **A 视觉收口** | D1/D2/D3 修复 + masthead 统一 + 底部纸面过渡 + 间距字号清理 | 0.5–1 天 | 低 | 只想先把明显问题修掉 |
| **B 四页升级（推荐）** | A + 首页封面重做 / 日历可折叠月历 / 计划紧凑模式条 + 内联写作入口 / 我们页改成空间主页 + 自定义图标 + 夜空调暖 | 3–4 天 | 中 | 一次把「像不像一个 App」解决 |
| **C 全面 2.4** | B + 22 个二级页 AppBar 与字面量收敛 + 登录/注册视觉统一 + 全量无障碍与性能走查 | 6–8 天 | 中高 | 准备对外发布一个大版本 |

> 推荐 **B**；C 的二级页收敛建议作为 2.4.1 单独一批，避免一次 diff 过大难以回归。

---

## 4. B 档工作包

### P0 系统层（所有页面受益）

- 新增 `SceneTone { paper, night }`，挂在场景配置上（`lib/shared/scenes/scene_config.dart`）。
- 新增 `ShuoSceneChrome`：输入 tone + child，统一输出
  - 顶部 masthead 墨色（`ink` / `onDark`）
  - `AnnotatedRegion<SystemUiOverlayStyle>`（替代 `app_shell.dart` 的 `usNight` 特判）
  - 底部 96–120dp 的 `nav → transparent` 渐变
- 导航栏修复：dark 选中墨色改为 `roseInk`（`#F0C3CC` on `#1E191B` ≈ **11.1:1**）；light 保持 `roseInk`；未选中 `inkMute`。
- 导航栏材质：light 恒为 `surface`，dark 恒为 `nightElevated`；不再随页面变化。
- 排版补 4 个角色：`statLabel`(11/600/1.6)、`quote`(17/1.7 serif)、`tabLabel`(11.5)、`dateCapsule`(12)。
- 触控与语义复核：所有 48dp 命中区、`Semantics(button/toggled)`、装饰 `ExcludeSemantics`。

### P1 首页（`home_screen.dart`）

- **封面即封面**：`_HomeHero` 改成 16:10 封面卡；有图时全幅铺满 + 底部墨色渐变；无图时用纯排版封面（名字、刊头、单字水印），上传入口降级为右上 36dp 圆形按钮（命中区 48）。
- 封面上压：eyebrow（`OUR STORY · 2026`）、名字（`display`）、`numericHero` 天数、`自 2023.05.20`。
- 删除「设置我们的纪念起点」独立胶囊；未设置时在封面底部给一行内联链接。
- 顶栏简化：左品牌字标，右铃铛 + 双头像组（合并 `&` 徽标与重复的名字胶囊）。
- `_QuickActions` 从 118dp 大卡改为 72dp 四联条目（32dp 图标圆盘 + 12.5 标签），用发丝线分隔。
- `_NextDateCard` 改为日期胶囊 + 标题 + 倒计时 + chevron 的单行。
- `_RecentSection` 改为左日期（衬线）+ 标题 + 摘要的列表行；空态压到 96dp，只留一个 CTA。
- `_DailyQuoteCard` 限 2 行 + 「换一句」。

### P2 日历（`anniversaries_screen.dart`）

- **可折叠月历**：展开 6 行；上滚折叠为 1 行周条 + 已选日期，折叠态高 56dp，用 `SliverPersistentHeaderDelegate` 承接（计划页已有同类实现可复用）。
- 折叠态仍显示「月/年 + 今天」与前后月箭头；选中日不丢失。
- 筛选条从 64dp 降到 40dp，5 段在 360dp 下仍 ≥ 48dp 命中（用透明外扩），放月卡下方、图例合并到同一条。
- 日期详情区：标题行 = `11月26日 · 周四` + `今天` 徽标 + 新建按钮；列表 / 空态（带「记下这一天」CTA）。
- 头部 + 按钮保留，去掉与底部重复的新建入口。
- 状态栏跟随 night tone（D2）。

### P3 计划笔记（`timeline_screen.dart`）

- 模式条从 64dp 通栏胶囊改为 40dp 紧凑 pill（计划 / 随记 + 计数上标），`SliverPersistentHeader(pinned)` 保留。
- 列表顶部加内联写作入口卡：`＋ 写下一个想法…`，点击打开现有编辑器（不新增编辑器逻辑）。
- 空态：120dp 插画 + 一行文案 + 文字按钮，去掉通栏大留白。
- 计划卡：状态 chip、作者、标题（serif）、两行摘要；笔记卡：72dp 缩略图（有图时）。
- 错峰入场保留，`reduceMotion` 下零延迟。

### P4 我们（`settings_screen.dart`）

- Hero 改为「空间主页」：封面条（有封面时）+ 双头像 + 名字 + `numericHero` 天数 + 起始日 + 邀请/编辑。
- 新增统计行：回忆 / 计划 / 纪念日 三项数字（`numericStat`）。
- 把 `共同回忆` 的 2×2 图标网格改成 4 条列表行（36dp 图标盘 + 标题 + 副信息 + chevron）。
- `我们的互动` 保留 2×2（这里是并列动作，网格合理），换自定义图标。
- 空间设置收成列表行，去掉卡中卡。
- 深色场景调暖（见 P5）。

### P5 场景与图标

- `lib/shared/scenes/art/*` 的颜色已经集中在 `scene_accents.dart`（273 个常量），按「暖梅子」方向整体换值：
  - 夜空从蓝紫 `#1B2240` 一带移到暖梅 `#201620 → #2B1B2A`，卡片 `#1E191B` 与导航同温。
  - 首页粉紫降低约 12% 饱和度，顶部薰衣草带并入玫瑰米色，消除横向色带。
  - 加 8% 暗角，星星偏暖。
- 新增 `lib/shared/design/shuo_icons.dart`：16 枚 1.5dp 线宽自绘图标（home / calendar / journal / heart / bell / search / plus / chevron / settings / user / image / sparkle / letter / chart / check / lock），用于导航、快捷入口、段头。
- 12 张场景 golden 会变：只允许场景 golden 有差异，逐张记录像素差；非场景 golden 必须 0%。

### P6 二级页（建议 2.4.1 单独一批，C 档包含）

- 新增 `ShuoAppBar`（透明、17/600 标题、自绘返回箭头、右侧动作槽），替换 22 处 stock `AppBar`。
- 57 处圆角字面量 → `radiusXs/Sm/Md/Lg/Xl`；116 处 `fontSize` → `typography.*`。
- 登录 / 注册 / 首次资料页统一 masthead 与按钮，不重做流程。

---

## 5. 新增 / 修改清单

**新增组件**

| 文件 | 内容 |
| --- | --- |
| `lib/shared/widgets/shuo_scene_chrome.dart` | tone 契约、状态栏、底部纸面过渡 |
| `lib/shared/widgets/shuo_collapsible_month.dart` | 可折叠月历（日历专用，放 feature 内也可） |
| `lib/shared/design/shuo_icons.dart` | 16 枚品牌线性图标 |
| `lib/shared/widgets/shuo_stat_row.dart` | 统计行 |
| `lib/shared/widgets/shuo_list_row.dart` | 列表行（图标盘 + 标题 + 副信息 + chevron） |
| `lib/shared/widgets/shuo_cover_hero.dart` | 首页 / 我们页共用的封面头图 |

**Token 增补**

- `scenePaperTop`, `sceneNightTop`, `sceneVeil`（每 tone 一组）
- `navActiveInk` / `navIdleInk`（明暗各一，避免再次误用 `goldSoft`）
- `statLabel`, `quote`, `tabLabel`, `dateCapsule`
- `coverOverlay`（底部墨色渐变）

**不改**：数据模型、Repository、Supabase 迁移、`supabase_config.dart`、签名与密钥、`AppStrings` 的键结构（只增文案）。

---

## 6. 验收门禁

| 门禁 | 方式 | 通过标准 |
| --- | --- | --- |
| 对比度 | 扩 `test/app_theme_contrast_test.dart`，覆盖导航选中/未选中、masthead 两种 tone、卡片与场景底色 | 正文 ≥ 4.5:1，大字 ≥ 3:1，全部断言通过 |
| 状态栏 | 新增 widget test：日历 / 我们页 light 模式 overlay 为 `light`；首页 / 计划为 `dark` | 断言通过 |
| 折叠月历 | widget test：折叠后选中日仍在、切月不丢、滚动位置可恢复 | 断言通过 |
| 文本缩放 | 1.3× / 1.5× / 1.6× 截图 + 溢出检测 | 无 overflow，无截断 |
| 静态分析 | `flutter analyze --no-version-check` | No issues |
| 测试 | `flutter test --no-version-check` | 全过（当前基线 898 passed / 13 skipped） |
| 截图矩阵 | 4 页 × light/dark × 360dp/1.3×/1.5×/1.6×/motion-off | 28+ 张，真实引擎渲染 |
| 场景 golden | 12 张场景 golden | 仅预期场景有差异，逐张记录 |
| 构建 | `flutter build apk --release` | 成功，签名不变 |
| 真机 | 无设备 | 继续标记 BLOCKED，不宣称已验证 |

---

## 7. 风险与不做项

- **场景调色会动 12 张 golden**：只改 `scene_accents.dart` 的值，渲染逻辑不动；逐张出像素差报告。
- **折叠月历**与现有「通知跳转到某天」「滚动恢复」耦合，必须补测试，不能被折叠吞掉定位。
- **导航材质 / 状态栏**改动会影响四个页面，截图矩阵必须全量重跑。
- **不新增依赖**（图标用 `CustomPainter`，不引 `flutter_svg`）。
- **真机、TalkBack、首帧性能**仍无法在本机验证，交付报告如实标注。
- 本轮不动业务逻辑与文案结构；空态文案如需要改，按 `AppStrings` 成对增补。

---

## 8. 建议批次

1. **P0 + D1/D2 修复**（半天）：先让深色导航与状态栏正确，独立可交付。
2. **P1 首页 + P5 图标/调色**（1 天）：先立住「杂志封面」这个记忆点。
3. **P2 日历 + P3 计划**（1.5 天）：两个内容页的结构升级。
4. **P4 我们 + 截图/测试/报告**（1 天）：收口。
5. **2.4.1 二级页**（另议）：`ShuoAppBar` + 字面量收敛。

每批结束跑一次 `analyze` + 相关测试 + 截图，避免最后一次性回归。

---

## 9. 需要拍板

1. 范围选 A / B / C（建议 B）。
2. 是否接受「夜空场景整体调暖（蓝紫 → 暖梅）」这一视觉方向；不接受则保留现色，只做导航与状态栏修复。
3. 二级页（22 个 AppBar / 57 处圆角 / 116 处字号）是否并入本轮，还是单独 2.4.1。
