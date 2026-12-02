# 烁悦纪 Design System 2.1

> 源码唯一事实来源：`lib/shared/design/shuo_tokens.dart`（`ShuoTokens` + `ShuoType`）
> 组件库：`lib/shared/widgets/page_visual_language.dart`、`lib/shared/design/shuo_pressable.dart`
> 主题挂载：`lib/app/app_theme.dart`（`ThemeData.extensions`）

本规范不是设计稿的二次描述，而是从代码里读出来的实际取值。任何新组件都必须从 `ShuoTokens` 取值，不允许在 widget 里写裸色值、魔法圆角或临时动效时长（`Color(0x` / `Color.from` 只允许出现在 token 文件里）。

---

## 1. 品牌定位

高级、梦幻、浪漫、精致的情侣数字生活空间。视觉语气是「手帐 + 月光」，不是社交 App、不是任务工具。

保留的品牌特征：

| 特征 | token | 值 |
| --- | --- | --- |
| 奶油白 | `canvas` | `#F9F5F0` |
| 纸张白 | `surface` | `#FFFCFA` |
| 玫瑰粉 | `blush` | `#E7B9B1` |
| 豆沙玫瑰（主色） | `primary` | `#9A4F60` |
| 柔和薰衣草紫 | `lavender` / `lavenderDeep` | `#DCD6F0` / `#9C8FB8` |
| 温暖棕 | `brown` | `#76686B` |
| 香槟金 | `gold` | `#C6A177` |
| 主墨色 | `ink` | `#352D30` |
| 夜色 | `nightSky` | `#151113` |

这些值来自 v0.1.3 基线（commit `3c53ae9` / `6179c28`），2.1 只是把它们收进 token 层，没有改品牌色。

---

## 2. 颜色令牌

### 2.1 亮色

| 角色 | token | 值 | 用途 |
| --- | --- | --- | --- |
| 画布 | `canvas` | `#F9F5F0` | 页面底色 |
| 画布深 | `canvasDeep` | `#F5EAE4` | 底部过渡、分区 |
| 表面 | `surface` | `#FFFCFA` | 卡片、导航条 |
| 表面弱 | `surfaceMuted` | `#FBF3EE` | 输入框、次级卡片 |
| 表面下沉 | `surfaceSunken` | `#F4E9E2` | tertiary 卡片、内嵌面板 |
| 细分隔线 | `hairline` | `#E9DDDB` | 卡片描边、分隔线 |
| 强分隔线 | `hairlineStrong` | `#DCC9C4` | 强调分隔 |
| 主文字 | `ink` | `#352D30` | 标题、正文 |
| 次文字 | `inkSoft` | `#5A4C4F` | 说明文字 |
| 弱文字 | `inkMute` | `#76686B` | 辅助信息、时间 |
| 主玫瑰 | `rose` | `#9F5A65` | 强调 |
| 深玫瑰 | `roseDeep` | `#9A4F60` | 主按钮、选中态 |
| 玫瑰墨 | `roseInk` | `#7A3543` | 深底上的强调文字 |
| 玫瑰雾 | `roseMist` / `roseVeil` | `#F8E7E4` / `#F8E1E1` | 标签底、选中底 |
| 薰衣草 | `lavender` / `lavenderSoft` | `#DCD6F0` / `#F3EFFB` | 日历夜雾、次级标签 |
| 香槟金 | `gold` / `goldSoft` | `#C6A177` / `#EED7B5` | 章节小横线、纪念日 |

### 2.2 夜色

`nightSky #151113`、`nightSurface #1E191B`、`nightElevated #262023`、`nightHairline #3A3134`。
夜色只用于「我们」页、深色模式与月夜场景的前景，不用于正文卡片的大面积底色。

### 2.3 语义色

`success #6F8F7F`、`warning #C6A177`、`danger #A03B43`。

### 2.4 对比度硬约束

- 正文/标题对底色 ≥ **4.5:1**；非文本图形（描边、图标）≥ **3:1**。
- 主色 `#9A4F60` 在 `#F9F5F0` 上文字对比 **5.28:1**，75% alpha 描边混合后 **3.27:1**（旧值 `#9F5A65` 只有 2.98:1，已回归修正）。
- 所有对比度由 `test/oc_theme_contrast_test.dart` 守护，改色必须同步跑该测试。

---

## 3. 字体层级

字体：`NotoSerifSC`（随包字体，衬线，品牌语气）+ 系统无衬线（数据与正文）。

| 角色 | 类 | 字号 / 行高 / 字距 | 用途 |
| --- | --- | --- | --- |
| 页面标题 | `typography.display` | 30 / 1.20 / -0.4 | 四大页 masthead |
| 次级标题 | `typography.displaySmall` | 24 / 1.24 / -0.2 | 弹窗、空状态大标题 |
| 章节标题 | `typography.section` | 19 / 1.32 / -0.1 | 分区标题 |
| 卡片标题 | `typography.cardTitle` | 16.5 / 1.34 | 卡片主信息 |
| 正文 | `typography.body` | 15 / 1.60 | 内容 |
| 小正文 | `typography.bodySmall` | 13 / 1.58 | 说明、副标题 |
| 注释 | `typography.caption` | 12 / 1.45 | 时间、计数 |
| 眉标 | `typography.overline` | 10.5 / 1.20 / 1.8 | 页面 kicker |
| 数字 | `typography.numeric` | 28 / 1.10 / tabular | 相伴天数等 |

规则：中文页面标题一律衬线；同一屏内字号层级不超过 4 级；正文不允许小于 12。

---

## 4. 间距与栅格

`spaceXs 4 · spaceSm 8 · spaceMd 12 · spaceLg 16 · spaceXl 20 · space2xl 24 · space3xl 32 · gutter 20 · cardPadding 20 · tapTarget 48`

- 页面左右安全边距统一 **20dp**（四个页面不再各用 16/18/20）。
- 章节之间：24dp；卡片内元素：8/12dp；列表行之间：12dp。
- 底部内容留白 ≥ 112dp，保证不被 68dp 导航条压住。
- 大屏（>760dp）内容居中，最大宽度 760dp。

---

## 5. 形状与阴影

| token | 值 | 用途 |
| --- | --- | --- |
| `radiusXs` | 6 | 徽章 |
| `radiusSm` | 10 | 小标签、图标底 |
| `radiusMd` | 14 | 列表项、内嵌面板、导航指示器 |
| `radiusLg` | 18 | **主卡片** |
| `radiusXl` | 22 | 弹层、Hero |
| `radiusPill` | 999 | 圆形按钮、胶囊标签 |

阴影只有两档：`shadowCard`（y8 / blur22 / spread-16 / alpha 4%）与 `shadowHero`（y16 / blur30 / spread-14 / alpha 8%）。禁止三重叠加阴影、禁止彩色发光阴影。

---

## 6. 组件规范

### 6.1 `PageAtmosphere`（页面画布）
- 负责：场景背景（花海 / 月夜湖面 / 枫叶 / 星空）+ 纸张氛围 + 顶部可读性遮罩 + 滚动体。
- 内容层永远在场景之上；遮罩只压场景，不压内容。
- 内容页 `padding` 统一 `EdgeInsets.fromLTRB(20, …, 20, 36)`。

### 6.2 `PageMasthead`（页首）
- 结构：眉标（overline，玫瑰色）→ 标题（30 衬线）→ 副标题（13，`inkMute`）。
- 右侧 `trailing` 与标题基线对齐，间距 12dp。

### 6.3 `PageSurfaceCard`（卡片）
- **不透明纸张**：`surface / surfaceMuted / surfaceSunken`（暗色对应夜色层级），不再使用 0.5–0.7 alpha 的玻璃感填充。
- 描边 0.8dp：亮色为 `blush@45%`（主）/ `hairline`（次），暗色为 `nightHairline`。
- 圆角 18dp，内边距 20dp，单层 `shadowCard`。
- 例外：日历选中日详情卡保留 `fillOpacity 0.96`——只让场景透出一丝，不牺牲文字可读性。

### 6.4 `PageSectionHeader`
- 20dp 金色小横线 + 19dp 衬线标题 + 可选副标题。
- 深色背景用 `onDarkBackground: true` 切换为夜色文字。

### 6.5 `PageListItem`
- 行高 ≥ 48dp；水平内边距 8dp、垂直 12dp（紧凑模式 10dp）。
- 整行走 `ShuoPressable`，点击反馈是缩放 + 下沉，无 ink ripple。
- 语义标签 = 标题，读屏可读。

### 6.6 `ShuoPressable`（统一点击层）
- 缩放 0.97 + 下沉 1px，140ms `easeOutCubic`。
- 最小点击区 48dp（iOS 44pt / Android 48dp 规则）。
- 键盘焦点有 1.4dp 玫瑰描边环；`Semantics(button, label, onTap)`。
- 主题层 `splashFactory: NoSplash`，`splashColor` 透明，`highlightColor` 玫瑰雾 55%。
- 任何可点击元素都不允许再包 `InkWell` / `FilledButton` 只为拿水波纹。

### 6.7 底部导航条
- 高度 68dp（随系统字号 1.3x 自动 +16dp 上限）。
- 不透明纸底 + 顶部 0.8dp 玫瑰发丝线 + y4 淡阴影；无 M3 surfaceTint、无 elevation。
- 选中：`roseInk` 图标 23dp + 玫瑰雾圆角矩形指示器（14dp 圆角，非胶囊）；未选中：`inkMute` 21dp。
- 标签 11.5dp / w600（选中）、w500（未选中），全中文不加大字距。

---

## 7. 动效

| token | 值 |
| --- | --- |
| `durationFast` | 140ms |
| `durationBase` | 220ms |
| `durationSlow` | 380ms |
| `curveStandard` | `easeOutCubic` |

场景动效（不随令牌改动，属于产品资产）：
- 首页：日落花海 + 分层花瓣（近/远、旋转、摆动、淡出）。
- 日历：月夜湖面 + 月光呼吸 + 波光 + 星点。
- 计划笔记：秋日枫叶 + 纸片 + 光点。
- 我们：星空 + 闪烁 + 短时流星（不是常驻流星光带）。

统一约束：
1. 全局开关「浪漫花瓣动效」关闭 → 四个页面全部静止（像素差 0）。
2. App 进入后台（`AppLifecycleState.paused/inactive`）→ 停表。
3. Tab 切走（`TickerMode` false）→ 对应页 ticker 暂停。
4. 系统减弱动效（`MediaQuery.disableAnimations` / `accessibilityFeatures.disableAnimations`）→ 不启动动画，页面静态稳定。
5. 动效关闭后布局不得跳动：动画层独立 `RepaintBoundary`，静态底板常驻。

---

## 8. 禁止清单（评审红线）

1. 默认 Material 3 模板感：`ColorScheme.fromSeed`、M3 胶囊指示器、surfaceTint 染色、默认 ink ripple。
2. 大面积无意义透明玻璃卡（alpha < 0.9 的内容卡）。
3. 叠加渐变/装饰装饰再装饰：一屏只允许 1 个主渐变 + 1 个场景。
4. 为梦幻牺牲可读性：正文低于 4.5:1、正文小于 12dp、把文字压在花海/星点上。
5. 删除已有动态场景，或让四个页面各用一套互不相关的风格。
6. 组件内写裸色值 / 魔法圆角 / 魔法时长。

---

## 9. 验收方式

| 项 | 命令 / 证据 |
| --- | --- |
| 静态检查 | `flutter analyze` → No issues |
| 回归 | `flutter test` → 全绿（含 4 个 golden + 场景 golden） |
| 对比度 | `flutter test test/oc_theme_contrast_test.dart` |
| 多尺寸 | `flutter test test/widget_test.dart --plain-name "avoid overflow at"`（360/393/412 × 1.0/1.3） |
| 动效开关 | `flutter test test/ambient_effect_test.dart` |
| 视觉 | `docs/ui-redesign-2.1/screenshots/{before,after}/*.png` |