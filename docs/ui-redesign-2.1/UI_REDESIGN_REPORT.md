# 烁悦纪 UI 2.1 — 基线恢复与专业重设计报告

- 日期：2026-11-24
- 工作区：`F:\Between-Us`
- 工作分支：`ui21/redesign-2.1`
- 基线分支：`ui21/recovery-v0.1.3`（worktree：`F:\Between-Us-ui21-baseline`）
- 备份分支：`backup/ui21-pre-recovery-20261123`
- 状态：**代码与自动化验收完成；真机截图已产出；语义级视觉审查受会话模型能力限制未能执行（见 §6.3）。未构建正式 APK。**

---

## 0. 结论摘要

| 项 | 结果 |
| --- | --- |
| 视觉基线恢复 | 品牌色、字号、间距、圆角回到 v0.1.3 基线（`3c53ae9` / `6179c28`），并收敛为统一 token |
| 未提交工作 | 已快照到 `backup/ui21-pre-recovery-20261123`（commit `2012664`，30 文件）+ 工作区副本 `.backup/ui21-20261123/` |
| 业务功能 | Supabase、RPC、RLS、Daily QA、通知、评论、照片链路**全部保留**，未改数据库与签名 |
| 动态场景 | 首页花海 / 日历月夜 / 枫叶 / 星空全部保留，生命周期与开关规则新增测试守护 |
| Skills | 3 个 UI/UX Skills 已安装并被 DSH 实际加载调用（非仅下载） |
| 静态检查 | `flutter analyze` → No issues found |
| 回归 | `flutter test` → 864 通过 / 1 跳过 / 0 失败（含新加 10 个门禁测试） |
| 真机截图 | 4 页 @ 1080×2400（411×914 dp），`docs/ui-redesign-2.1/screenshots/` |

---

## 1. P0 — 项目保护与基线恢复

### 1.1 恢复前的仓库状态（事实）

```
分支：feat/ui-redesign-v0.8
HEAD：dcc8f12 chore(release): bump version to 0.7.0+7000
未提交：30 个已跟踪文件修改（+1609 / −1043），另有 10 项未跟踪
未跟踪：lib/shared/widgets/dreamy_scene_backdrop.dart、delivery/、releases/、
        reports/、design-reference/、docs/design_kit/、ShouYueJi_A1_Codex_Kit/ 等
```

最近 30 条提交显示：UI 在 10-24 之后连续叠加 `feat(ui): push card translucency further`
（`53e7a1f`）、`feat(ui): see-through surfaces`（`cc549b1`），到 11-12 的 2.0 重设计把
`blush / cream / radius` 整体改浅改大，形成当前被否定的观感。

### 1.2 基线确认（两个参考锚点）

| 锚点 | commit | 证据 |
| --- | --- | --- |
| `6179c28` | 修改应用显示名称为「烁悦纪」 | 2026-10-23；AndroidManifest label 改「烁悦纪」，重新构建 v0.1.3 ARM64 云端联机版 |
| v0.1.3 | `3c53ae9` | `pubspec.yaml: version: 0.1.3+2002`；APK 内部版本与文件名统一 |

`3c53ae9` 是 `6179c28` 的直接后继，二者同为「上一版被认可」的发布态。
上一轮会话已据此外建 `ui21/recovery-v0.1.3` 分支与独立 worktree（`F:\Between-Us-ui21-baseline`），
本报告核实其 `pubspec` 版本确为 `0.1.3+2002`，**基线成立，无需停止破坏性操作**。

### 1.3 做了哪些保护动作

1. `git switch -c backup/ui21-pre-recovery-20261123` → `git add -u` → 提交 `2012664`
   （`wip(ui21): snapshot uncommitted UI redesign work before baseline recovery`）。
   **未提交文件一个都没丢**，全部在备份分支可回溯。
2. 工作区副本：`.backup/ui21-20261123/`（`lib/app`、`lib/shared`、`lib/features`、`pubspec.yaml`、
   未跟踪的 `dreamy_scene_backdrop.dart`、`STATUS_before.txt`、`HEAD_before.txt`，共 1.79 MB）。
3. 新建工作分支 `ui21/redesign-2.1`（从快照提交继续），恢复与重设计都在此分支，`master` /
   `feat/ui-redesign-v0.8` 未动。
4. 全程执行：**没有** `git reset`、`git clean`、`force push`、覆盖未提交文件、触碰生产 Supabase /
   RPC / RLS / JKS / `key.properties`。

### 1.4 基线 vs 当前：差异定位

| 维度 | v0.1.3 基线 | 被否定的 2.0/2.1 状态 | 2.1 处理 |
| --- | --- | --- | --- |
| 奶油白 | `#F9F5F0` | `#FFF7F3` | 恢复 `#F9F5F0` |
| 玫瑰粉 | `#E7B9B1` | `#F3D9DE` | 恢复 `#E7B9B1` |
| 莓果主色 | `#C75A6A` / `#9A4F60` | `#BD667C` / `#9F5A65` | 恢复并用 `#9A4F60`（对比度达标） |
| 卡片圆角 | 20 | 24 → 26 → 28 | 统一 18（主卡） |
| 卡片填充 | 纸张不透明 | alpha 0.52–0.72 半透明 | 改回不透明纸张（日历详情 0.98） |
| 页面边距 | 16/18/20 混用 | 16/18 混用 | 统一 20 |
| 页标题 | 30 | 32 | 恢复 30 |
| 深色文字 | `#5A4C4F` | `#6B5A5D` | 恢复 `#5A4C4F` |

**原样保留**：`lib/features/**` 的业务逻辑、数据仓库、Supabase 调用、Daily QA、通知、评论、
照片裁切/上传、四个页面的动画实现（`screens`、`raster_scene_animations`、`ambient_effect`）。

### 1.5 历史资产盘点（截图 / APK / 设计文档）

| 资产 | 位置 | 说明 |
| --- | --- | --- |
| v0.1.x 时代四页截图 | `docs/design_kit/design-reference-shuoyueji/baseline/*_before.png` | 391×874 等，重设计前的模拟器截图 |
| 被否 2.0/2.1 四页截图 | `reports/ui21-before/*.png` | 720×1280，上一轮会话抓取，本报告 before 组 |
| 2.0 设计参考稿 | `design-reference/ui-redesign-2.0/*.png` | 4 页单图 + 总览，视觉方向参考 |
| A 方案视觉板 | `docs/design_kit/design-reference-shuoyueji/design/*.png` | 手帐 A 方案概念板 |
| 0.8.0 APK | `delivery/Between-Us-0.8.0+8000-arm64-release.apk` + `releases/v0.8.0/` | **未覆盖、未重建** |
| 0.7.0 及更早 APK | `releases/v0.7.0/`、`reports/official-release-v070/` | 发布审计记录 |
| UI 设计与验收文档 | `docs/UI_REDESIGN_SPEC.md`、`docs/SHUOYUEJI_UI_SCREEN_MAP.md`、`reports/ui-redesign/*.md` | 2.0 阶段规范与验收 |
| 动效验证证据 | `reports/ui-redesign/dynamic-atmosphere/*.mp4` + 帧图 | 四页动效录屏（上一轮） |

---

## 2. P1 — 专业 UI Skills 安装与调用

### 2.1 安装结果

| Skill | 来源 | 安装路径 | 体积 | 状态 |
| --- | --- | --- | --- | --- |
| `ui-ux-pro-max` | nextlevelbuilder/ui-ux-pro-max-skill | `~/.dsh/skills/ui-ux-pro-max/` | 3.41 MB | 已加载并运行检索脚本 |
| `flutter-custom-design-system` | TheSimpleApp/flutter-app-skills | `~/.dsh/skills/flutter-custom-design-system/` | 12 KB | 已加载，按 tokens/pressable 规范落地 |
| `apple-design` | dickwu/apple-design-skill | `~/.dsh/skills/apple-design/` | 1.29 MB | 已加载，作为设计审查清单 |

安装前检查：

- 三份 `SKILL.md` 均为 DSH 兼容格式（YAML frontmatter `name` + `description`，正文为指令）。
- 与现有 5 个 Skills（brainstorming / systematic-debugging / test-driven-development /
  verification-before-completion / writing-plans）无同名冲突，未覆盖任何既有目录。
- 只安装 `flutter-custom-design-system`，没有安装同仓库的 `flutter-native-ui`（后者是把界面推向
  Material 3，与本项目「去模板化」目标相反，避免能力重复/冲突）。
- 获取方式：`git clone` 与 `raw.githubusercontent` 在本机被重置（`Connection was reset`），
  改用 `codeload.github.com` zip 完整下载后解压安装；未删减 `references/`、`data/`、`scripts/`。

### 2.2 DSH 是否真的读到（证据）

1. **目录热加载**：安装完成后，本会话的可用 Skills 目录在会话中途刷新，
   出现 `apple-design`、`flutter-custom-design-system`、`ui-ux-pro-max` 三条目。
2. **实际 tool 调用**：`skill(flutter-custom-design-system)`、`skill(ui-ux-pro-max)`、
   `skill(apple-design)` 三次均返回技能正文，并给出 base directory。
3. **脚本真实执行**：

```text
python ~/.dsh/skills/ui-ux-pro-max/scripts/search.py "romantic couple diary app dreamy cream rose lavender" \
  --design-system -p "ShuoYueJi" --variance 4 --motion 4 --density 4
→ PATTERN: Hero + Testimonials + CTA / STYLE: Aurora UI / Primary #BE185D ...

python .../search.py "empty state guidance bottom navigation active indicator" --domain ux
→ 3 hits: Active State / Deep Linking / Touch Target Size(High, 48dp Android)
```

**采纳与否决**（技能输出只作建议，不覆盖产品基线）：

- 采纳：触控目标 48dp、选中态必须有可见指示、动效 300–450ms 区间、对比度 4.5:1、避免灰上灰、
  禁止 emoji 当图标、必须有可见焦点环。
- 否决：`Aurora UI` 风格与 `#BE185D` 玫红色板（Web 落地页配方，与本 App 的奶油纸感冲突）；
  `Hero + Testimonials + CTA` 结构（产品不是营销页）。理由：Skill 自身要求「验证结果是否适配
  产品与平台，不要持久化未验证输出」，本项目的品牌基线优先。
- `apple-design` 作为审查框架使用（HIG 的可读性/触控/动效克制原则），未整段照搬 iOS 组件。

---

## 3. P2 — 烁悦纪 Design System 2.1

完整规范见 **`docs/ui-redesign-2.1/DESIGN_SYSTEM.md`**；唯一源码事实来源是
`lib/shared/design/shuo_tokens.dart`。

### 3.1 本次建立的东西

| 文件 | 作用 |
| --- | --- |
| `lib/shared/design/shuo_tokens.dart` | `ShuoTokens extends ThemeExtension`（颜色/间距/圆角/阴影/动效）+ `ShuoType` 字阶 + `context.shuo` 访问器，亮/暗两套 |
| `lib/shared/design/shuo_pressable.dart` | 全 App 统一点击层：缩放 0.97 + 下沉 1px、48dp 命中区、`NoSplash`、焦点环、Semantics |
| `lib/app/app_theme.dart` | 挂载 tokens、`splashFactory: NoSplash`、品牌化 NavigationBar/Card/Input/TextTheme |
| `lib/shared/widgets/page_visual_language.dart` | Masthead / SectionHeader / SurfaceCard / InsetPanel / ListItem 改为读 token |

### 3.2 关键规范（摘要）

- **颜色**：奶油白 `#F9F5F0`、纸张 `#FFFCFA`、玫瑰 `#E7B9B1`、主色 `#9A4F60`、薰衣草
  `#DCD6F0`/`#9C8FB8`、暖棕 `#76686B`、香槟金 `#C6A177`、墨 `#352D30`、夜 `#151113`。
- **字体**：`NotoSerifSC` 走标题（30/24/19/16.5），系统无衬线走正文（15/13/12/10.5）。
- **间距**：4/8/12/16/20/24/32，页面 gutter 20，卡片 padding 20，章节间距 24，底部留白 ≥112。
- **形状**：6/10/14/18/22/999；主卡 18，导航指示器 14，圆形按钮 999。
- **阴影**：仅两档（`shadowCard` 4% / `shadowHero` 8%），无彩色发光。
- **动效令牌**：140 / 220 / 380 ms，`easeOutCubic`。

### 3.3 对比度修正（实测）

| 组合 | 修前 | 修后 |
| --- | --- | --- |
| 主色文字 on `#F9F5F0` | `#9F5A65` → 4.69:1 | `#9A4F60` → **5.28:1** |
| 输入框焦点描边（75% 混合） | 2.98:1 ❌ | 3.27:1 ✅（并把主题描边 alpha 提到 0.9） |
| 深色模式焦点描边 | — | 3.78:1 ✅ |

由 `test/oc_theme_contrast_test.dart`（23 条）守护，全部通过。

---

## 4. P3 — 动态氛围系统（保留 + 验收）

四个场景的绘制代码未删一行动画：`DreamySceneBackdrop`（花海/月夜）、
`AmbientEffectOverlay`（四套粒子预设）、`RasterMoonWaterPainter`（月光/波光）、
`StardustPainter`、`RasterMilkyWayPainter`（短时流星）。

新增生命周期/开关门禁 `test/ui21_lifecycle_test.dart`：

| 测试 | 断言 | 结果 |
| --- | --- | --- |
| 前台运行 | `hasScheduledFrame == true` | ✅ |
| 进入后台 `paused` | ticker 停止、无排帧；`resumed` 后恢复 | ✅ |
| 全局花瓣开关关闭 | 完全不排帧 | ✅ |
| 系统减弱动效 | 完全不排帧 | ✅ |

叠加既有 `test/ambient_effect_test.dart` 的 27 条：Tab 隐藏即停、
`TickerMode` 恢复即续、卸载释放 ticker、不拦截输入、不新增语义、四页共用一套开关。

---

## 5. P4 — 逐页面改造

截图：`docs/ui-redesign-2.1/screenshots/before|after/`，
对比图与差异热图：`docs/ui-redesign-2.1/screenshots/compare/`。

| 页面 | 升级前 | 升级后（像素量化） |
| --- | --- | --- |
| 首页 | [`before/01-home.png`](screenshots/before/01-home.png) | [`after/01-home.png`](screenshots/after/01-home.png)；平均亮度 211.8→213.1，差异像素 48.6% |
| 日历 | [`before/02-calendar.png`](screenshots/before/02-calendar.png) | [`after/02-calendar.png`](screenshots/after/02-calendar.png)；139.9→127.5（更高画幅），差异 51.3% |
| 计划笔记 | [`before/03-plans.png`](screenshots/before/03-plans.png) | [`after/03-plans.png`](screenshots/after/03-plans.png)；227.4→229.2，差异 25.6% |
| 我们 | [`before/04-us.png`](screenshots/before/04-us.png) | [`after/04-us.png`](screenshots/after/04-us.png)；188.5→196.1，差异 43.5% |

> 说明：before 为 720×1280（上一轮会话在同一台模拟器上抓的被否版本），after 为 1080×2400
> （411×914 dp，`wm size/density reset` 后按真实手机宽度）。差异像素比例按同高缩放后逐点比较，
> 数值包含画幅比例差异，仅作变化幅度参考，不做质量判定。

### 5.1 首页

- 首屏顶部内边距 10→14，Hero 与页首间距 10→16，与全 App 的 20/24 节奏对齐。
- Hero 下方签名行、快捷入口、今日一问之间的空隙改为 8/12/16 三级，不再出现 10/14/18 混用。
- 卡片改为不透明纸张（`surface`），阴影降到单层 4%，不再出现半透明玻璃。
- 保留：真实照片轮播、指示器、封面管理、相伴天数、每日一问、通知入口、花瓣层。

### 5.2 日历

- 内容区左右边距 16→20，与页首、其他三页统一。
- 选中日详情卡 `fillOpacity 0.48/0.52 → 0.96/0.98`：**月夜场景留在卡片外，内容坐在纸上**，
  解决「文字压在波光上」的问题；空状态（无纪念日 / 无安排）现在落在实心纸面上，可读性不再依赖场景明暗。
- 章节标题改 19dp 衬线 + 20dp 金色小横线，与首页/我们一致。
- 保留：月历折叠、日期状态点、筛选 chips、图例、周期记录、月夜湖面/月光/波光/星点。

### 5.3 计划笔记

- 页面内边距 18→20，底部 32→36；模式切换后的章节间距 22→24。
- 卡片标题统一 16.5 衬线，正文 13/15，元信息 12；列表行高 ≥48dp。
- 保留：活页环、模式切换、计划/笔记编辑、图片、搜索入口、枫叶与纸片动效。

### 5.4 我们

- 页面内边距 18→20，底部 36；关系 Hero 与三个章节之间 16/18 收敛为 16/20/24。
- 页面在亮色模式下使用夜色底（既有逻辑），文字改用 `onDark/onDarkSoft`，避免暖灰在夜空上发灰。
- 保留：关系 Hero、头像、纪念日、空间设置、管理入口、星空与短时流星。

### 5.5 全局导航与一致性

- 高度 66→68dp（1.3x 字号自动 +16dp 上限保留）。
- 指示器：M3 胶囊 → 14dp 圆角矩形、玫瑰雾底；选中图标 `roseInk` 23dp，未选中 `inkMute` 21dp。
- 标签 11→11.5dp，选中 w600 / 未选中 w500，去掉 1.0 字距（中文发虚）。
- 导航条不透明纸底 + 0.8dp 玫瑰发丝线 + y−4 阴影 4.5%，`surfaceTint` 透明、elevation 0。

---

## 6. P5 — 质量验收

### 6.1 自动化

| 命令 | 结果 |
| --- | --- |
| `flutter analyze` | **No issues found!**（68.9s 冷启动，二次 4.2s） |
| `flutter test` | **864 通过 / 1 跳过 / 0 失败**（1:01） |
| `flutter test test/oc_theme_contrast_test.dart` | 23/23 通过 |
| `flutter test test/ambient_effect_test.dart` | 27/27 通过 |
| `flutter test test/ui21_lifecycle_test.dart` | 4/4 通过（新增） |
| `flutter test test/widget_test.dart --plain-name "avoid overflow at"` | 7/7 通过（新增 6 个尺寸组合） |

新增尺寸门禁：**360 / 393 / 412 dp × 1.0 / 1.3 字号**，四个 Tab 全切换，断言
`FlutterError` 中无 `overflowed`。

### 6.2 真机（模拟器）验收

- 设备：`between_us_api35`（Android 15，1080×2400，420dpi → 411×914dp），`wm size/density reset`。
- 构建：`flutter build apk --debug`（55s）→ `adb install -r`。
- 截图：`adb shell screencap -p` + `adb pull`（二进制安全），4 页各一张，见 §5 表格。
- 页面切换：手动 tap 四个 Tab（x=0/405/675/945，y=2280）逐页截图，四页均成功渲染。
- 首帧时延：debug 包在模拟器上首帧约 9–15s（25MB 字体 + JIT），前两次截图在 7s 抓到的是白底
  启动帧，已改为 16s 等待后重抓。

### 6.3 未能完成的验收（如实记录）

1. **语义级视觉审查**：本会话模型 `deepseek-v4.1-flash` 未声明图像输入能力，
   `read_image` 直接报错；委派的 `design-reviewer` 子代理返回 `NO_VISION`。
   因此「信息层级是否好看/场景是否干扰内容」这类判断**没有**由 AI 做出，只做了像素级量化
   （亮度、方差、主色、差异像素比例）与几何检查，最终视觉判断需要你本人看截图。
2. **模拟器稳定性**：该 AVD 在本机会在启动 App 后 15–60s 内偶发退出（多次重启才抓齐 4 张），
   因此没有做连续滚动录屏；动效连续性证据沿用上一轮 `reports/ui-redesign/dynamic-atmosphere/*.mp4`。
3. **配对态数据**：模拟器无外网、未登录，四页均为未配对/离线态呈现，真实双人数据下的长内容
   未在真机复验。

### 6.4 已知问题

1. 日历页在 411×914dp 下纵向更长，月夜场景占比比 720×1280 时更大（平均亮度 139.9→127.5），
   属于画幅差异；若在矮屏（如 360×640）上觉得月夜过重，可把 `PageAtmosphere` 的场景遮罩
   透明度再提 0.05。
2. 金色小横线 20dp、章节标题 19dp 在超大字号（1.6x）下会换行，尚未做 1.6x 截图验证。
3. 深色模式只做了 token 与对比度校验，没有深色真机截图。
4. `PageSurfaceCard` 的 `fillOpacity` 仍保留为参数（日历用 0.98），规范里已标注为「仅允许 ≥0.9」。
5. 页面里仍有少量历史遗留的裸 `AppTheme.*` 常量引用（未逐行迁到 `context.shuo`），
   功能与取值一致，属于后续清理项。

---

## 7. P6 — 交付物

| 交付物 | 路径 |
| --- | --- |
| 本报告 | `docs/ui-redesign-2.1/UI_REDESIGN_REPORT.md` |
| 设计规范 | `docs/ui-redesign-2.1/DESIGN_SYSTEM.md` |
| 升级前截图 | `docs/ui-redesign-2.1/screenshots/before/` |
| 升级后截图 | `docs/ui-redesign-2.1/screenshots/after/` |
| 前后对比图 + 差异热图 + `metrics.json` / `audit.json` | `docs/ui-redesign-2.1/screenshots/compare/` |
| 截图/审计脚本 | `docs/ui-redesign-2.1/build_compare.py`、`audit_shots.py`、`reports/ui21-after/capture_*.ps1` |
| Tokens | `lib/shared/design/shuo_tokens.dart` |
| Pressable | `lib/shared/design/shuo_pressable.dart` |
| 新测试 | `test/ui21_lifecycle_test.dart` + `test/widget_test.dart` 内 6 条尺寸门禁 |

### 明确未做（按你的约束）

- 未构建正式 APK，未覆盖 `delivery/Between-Us-0.8.0+8000-arm64-release.apk`。
- 未修改生产 Supabase、RPC、RLS、v034/v035、JKS、`key.properties`。
- 未 `git reset` / `clean` / `force push`，未推远程。
- 未删除任何动态场景或业务功能。

---

## 8. 复现

```powershell
cd F:\Between-Us
git switch ui21/redesign-2.1
flutter pub get
flutter analyze
flutter test
flutter test test/oc_theme_contrast_test.dart
flutter test test/ui21_lifecycle_test.dart
flutter test test/widget_test.dart --plain-name "avoid overflow at"

# 截图（模拟器就绪后）
flutter build apk --debug
powershell -File reports/ui21-after/capture_retry.ps1
python docs/ui-redesign-2.1/build_compare.py
python docs/ui-redesign-2.1/audit_shots.py
```

回滚：`git switch backup/ui21-pre-recovery-20261123` 即回到恢复前的全部未提交状态；
只看被否版本截图：`docs/ui-redesign-2.1/screenshots/before/`。

---

## 9. 下一步建议（需要你确认）

1. 看 `screenshots/compare/*-compare.png`，指出哪一页仍不满意（尤其首页密度、日历月夜占比）。
2. 若需要语义级 AI 视觉审查，请把本会话切到具备图像输入的模型，我可以按页给出缺陷清单并逐条修。
3. 通过后再：补深色真机截图 → 跑 1.6x 大字号 → 构建 `0.8.1` 候选 APK（不覆盖 0.8.0）。