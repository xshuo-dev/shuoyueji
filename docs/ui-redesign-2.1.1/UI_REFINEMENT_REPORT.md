# 烁悦纪 UI 2.1.1 — 视觉精修报告

- 日期：2026-11-24
- 工作区：`F:\Between-Us`
- 分支：`ui21/redesign-2.1`
- 基线：UI 2.1（commit `613f0ed`）与 `docs/ui-redesign-2.1/UI_REDESIGN_REPORT.md`
- 状态：**首页 / 日历精修完成；四页深色、1.3x / 1.5x、360dp 截图与门禁测试完成；未构建正式 APK，等待人工视觉验收。**

---

## 0. 摘要

| 项 | 结果 |
| --- | --- |
| 精修范围 | 首页 7 处、日历 4 处、场景 3 处；计划笔记与「我们」**未重构**（只继承新 token） |
| Design Tokens | 未改（`shuo_tokens.dart` 零改动） |
| 业务 / Supabase | 未改；未动 RPC、RLS、签名、`key.properties` |
| 动态氛围 | 未删除，仅调低花海密度与移动月亮位置 |
| `flutter analyze` | **No issues found!** |
| `flutter test` | **864 通过 / 1 跳过 / 0 失败** |
| 真机截图 | 4 张（亮色首页/日历、深色日历/计划笔记）@1080×2400 |
| 离屏渲染截图 | 11 张（深色 4 页、1.3x / 1.5x、360dp），真实 widget 树 + 项目字体 |
| 尺寸门禁 | 360 / 393 / 412 dp × 1.0 / 1.3 字号，四页切换，7/7 通过 |
| 生命周期/动效 | 4 项新门禁 + 既有 27 项 ambient 测试全通过 |

---

## 1. P0 — 视觉基线冻结

1. 2.1 的三个提交（`e981d76` 设计系统、`64489f4` 报告与门禁、`613f0ed` 资产清单）完整保留，
   备份分支 `backup/ui21-pre-recovery-20261123` 与 `.backup/ui21-20261123/` 未动。
2. **未修改 Design Tokens**：`lib/shared/design/shuo_tokens.dart`、`shuo_pressable.dart`、
   `app_theme.dart` 本阶段零改动。
3. **未修改业务逻辑与 Supabase**：本阶段 diff 只落在两个页面的视觉代码与一个场景画笔。
4. **未删除动态氛围**：`DreamySceneBackdrop`、`AmbientEffectOverlay` 保留；只调整花海密度与月亮坐标。
5. **未构建 APK、未覆盖** `delivery/Between-Us-0.8.0+8000-arm64-release.apk`；未 commit 之外推送远程。

---

## 2. 改动清单

| 文件 | 改动 | 说明 |
| --- | --- | --- |
| `lib/features/home/home_screen.dart` | 7 处 | 品牌区、问候区、Hero 高度与纸面、花海层次 |
| `lib/features/anniversaries/anniversaries_screen.dart` | 4 处 | 空状态与月亮的空间关系、月卡实心化/圆角 |
| `lib/shared/widgets/dreamy_scene_backdrop.dart` | 3 处 | 月亮位置/光晕尺寸、花海密度 |
| `test/goldens/*.png` | 场景 golden 重生成 | 月亮移动属于有意视觉变更 |
| `tool/ui211_shots/shots_test.dart` | 新增 | 深色/大字号/窄屏离屏截图装置 |
| `docs/ui-redesign-2.1.1/*` | 新增 | 本报告、截图、对比图、脚本 |

diff 规模：3 个源文件，33 增 / 28 删（不含证据与截图）。

---

## 3. P1 — 首页精修

对应你列出的 6 个检查点：

| 检查点 | 处理 | 数值 |
| --- | --- | --- |
| Logo 和品牌区域 | 品牌名略放大、英文小标拉开字距、压缩与日期的空档 | 24→25 / 字距 0.5→0.4；英文 9→8.6 / 字距 1.8→2.2；间距 10→8 |
| 首屏信息密度 | 问候语与副句重新配比，副句从 10.5 提到 11.5 保证可读 | 22→21.5（行高 1.08→1.1），副句 10.5→11.5 |
| 主要功能卡片尺寸 | 首页主图卡片加高，照片区更有存在感 | `_photoHeight` 160→176（+10%） |
| 卡片与背景层次 | 无照片时的纸质封面从半透明（0.80–0.90）改为近实心纸（0.94–0.98），颜色改用品牌纸/奶油 token，不再透出花海 | alpha 0.80/0.86/0.90 → 0.94/0.96/0.98 |
| 花海与花瓣的视觉平衡 | 花海花株减少 20%，让花瓣动效（3 近 + 5 远）成为唯一运动焦点 | 190→152 株 |
| 底部导航栏比例 | 保持 2.1 的 68dp / 圆角 14 指示器（未动） | — |

---

## 4. P2 — 日历精修

| 检查点 | 处理 | 数值 |
| --- | --- | --- |
| 月夜背景占屏比例 | 未配对页在页首与卡片之间插入 96dp 的「星空带」，让月亮与湖面真正进入可视区，而不是被纸卡整块盖住 | +96dp |
| 月亮、湖面与内容卡片的位置关系 | 月亮右移上移、光晕收小，避免糊住页首文字；动态水面同步坐标 | 月心 (0.74,0.19)→(0.80,0.135)；光晕 0.42w→0.30w；月盘 0.085w→0.072w |
| 空状态的设计质量 | 空状态卡片改实心纸 + 加大内边距，与页首形成「文字 → 星空 → 纸卡」三段式 | padding → 24/22；卡片 alpha 0.62→0.98（亮）、0.88→0.96（暗） |
| 日历内容的可读性 | paired 月卡外层遮罩不再透月光，文字与格线坐在纸上；卡片圆角回到 token 18 | 遮罩 alpha 0.48→0.88（亮）、0.80→0.92（暗）；圆角 26→18 |
| 背景装饰是否影响主要交互 | 星点/波光仍只在背景层（`IgnorePointer`），点击区域未变；筛选 chips 与日期格未调整 | — |

---

## 5. P3 — 计划笔记与「我们」

- 不做重构，未改布局、未改文案、未改交互。
- 只继承 2.1 的卡片实心化、20dp 页边距与 18dp 圆角。
- 深色截图显示两页正常（见 §6.4），无溢出与遮挡。

---

## 6. P4 — 适配测试

### 6.1 真机截图（有效证据）

| 页面 | 文件 | 量化 |
| --- | --- | --- |
| 首页（亮） | [`light-home.png`](screenshots/light-home.png) | 1080×2400，平均亮度 213.6，五段亮度 [200,227,211,191,240] |
| 日历（亮） | [`light-calendar.png`](screenshots/light-calendar.png) | 平均亮度 130.3，五段 [124,177,161,47,142]（含星空带与深色湖面） |
| 日历（深） | [`dark-calendar.png`](screenshots/dark-calendar.png) | 平均亮度 115.7 |
| 计划笔记（深） | [`dark-plans.png`](screenshots/dark-plans.png) | 平均亮度 105.3 |

设备：`between_us_api35`（Android 15，1080×2400 @420dpi = 411×914dp），`flutter build apk --debug` 安装后
`adb shell screencap -p` + `adb pull` 原始字节。

### 6.2 大字号（1.3x / 1.5x）

![首页字号对比](screenshots/compare/home-fontscale.png)

![日历适配对比](screenshots/compare/calendar-adaptation.png)

- 1.3x：首页信息完整，未见裁切；卡片标题与副句换行正常。
- 1.5x：首页 Hero 签名行会换行到两行，暂未溢出；日历筛选 chips 横排仍在一行内。
- 方法见 §9.1（离屏渲染，真实字体与真实 widget 树）。

### 6.3 尺寸

- Widget 门禁：`test/widget_test.dart` 中 6 组（360/393/412 × 1.0/1.3），四页全切换，
  断言无 `overflowed` —— 通过。
- 360dp 与 411dp 的首页/日历渲染对比：

![宽度对比](screenshots/compare/home-widths.png)

### 6.4 深色模式

![四页深色](screenshots/compare/dark-all-tabs.png)

- 真机深色：日历、计划笔记（见 §6.1）。
- 渲染深色：首页、日历、计划、我们四页（§6.2 方法），token 走 `ShuoTokens.dark`；
  首页/日历在深色下卡片与场景对比正常（平均亮度 111 / 39 / 112 / 66）。

### 6.5 滚动与交互

本阶段未改交互语义，回归依靠既有测试：

- 首页：`test/home_perf_state_test.dart`、`test/home_perf_v064_test.dart`、`test/oc_home_screen_test.dart`。
- 日历：`test/calendar_screen_test.dart`、`test/oc_calendar_*`、`test/calendar_*` 系列。
- 计划/笔记：`test/plans_notes_local_first_test.dart`、`test/journal_state_view_test.dart`。
- 导航与返回：`test/widget_test.dart`（含四 Tab 切换与 `NavigationDestination` 断言）。

### 6.6 动效与系统无障碍

`test/ui21_lifecycle_test.dart`（4/4）：

| 场景 | 断言 |
| --- | --- |
| 前台 | 持续排帧（动） |
| `AppLifecycleState.paused` | 停止排帧；`resumed` 后恢复 |
| 全局花瓣开关关闭 | 完全不排帧 |
| 系统 `disableAnimations` | 完全不排帧 |

`test/ambient_effect_test.dart`（27/27）继续覆盖：Tab 隐藏即停、恢复即续、卸载释放、
不拦截输入、不新增语义、四页共用一套开关。系统 `reduce motion` 优先级高于 App 内开关。

---

## 7. P5 — Analyze 与 Test

```
flutter analyze
→ No issues found! (ran in 3.8s)

flutter test
→ 00:52 +864 ~1: All tests passed!
```

（`~1` 为既有跳过项：需要真实 Supabase 的集成用例。）

场景 golden 因月亮位置变更而重生成：`test/scene_goldens_test.dart` 8/8 通过；
ambient golden 4/4 未受影响。

---

## 8. 截图索引

| 类别 | 路径 |
| --- | --- |
| 2.1 → 2.1.1 首页对比 | [`compare/home-2.1-vs-2.1.1.png`](screenshots/compare/home-2.1-vs-2.1.1.png) |
| 2.1 → 2.1.1 日历对比 | [`compare/calendar-2.1-vs-2.1.1.png`](screenshots/compare/calendar-2.1-vs-2.1.1.png) |
| 深色四页 | [`compare/dark-all-tabs.png`](screenshots/compare/dark-all-tabs.png) |
| 首页字号 | [`compare/home-fontscale.png`](screenshots/compare/home-fontscale.png) |
| 日历适配 | [`compare/calendar-adaptation.png`](screenshots/compare/calendar-adaptation.png) |
| 宽度 | [`compare/home-widths.png`](screenshots/compare/home-widths.png) |
| 真机原始 | `screenshots/light-home.png`、`light-calendar.png`、`dark-calendar.png`、`dark-plans.png` |
| 离屏原始 | `screenshots/rendered/*.png`（11 张） |
| 被作废的截图 | `screenshots/discarded-auth-gate/`（登录页/启动帧，仅留证） |
| 指标 | `screenshots/metrics.json`（device + rendered 两组亮度/方差/五段分布） |

---

## 9. 已知问题与限制

### 9.1 截图方法说明（重要）

本阶段中途，模拟器的已存 Supabase 会话被清除（重装 + 重启后 `sb-10-auth-token` 消失），
本地 Supabase docker 栈未运行（`supabase_config` 指向 `10.0.2.2:54321`），登录页因此拦住所有页面。
为了让深色/大字号/窄屏可验收，我加了离屏截图装置 `tool/ui211_shots/shots_test.dart`：

- 真实 `AppShell` + 真实四页 widget 树，真实 `NotoSerifSC`（项目字体）与系统苹方/等线级中文字体；
- 411×914dp @2.625、1.3x / 1.5x、`platformBrightness = dark`、360dp；
- 保真度校验：同一页离屏渲染平均亮度 216.8，真机截图 213.6（差 3.2，约 1.5%），布局一致。

它不是 Photoshop 拼图，但也**不是安卓设备像素**（没有状态栏、没有真机字体覆盖与系统渲染差异）。
深色首页/我们页与 1.3x/1.5x 的证据属于此类，已在上表逐一标注。

### 9.2 其他

1. 真实配对数据（双人共享内容）仍未在真机验证，四页是未配对/离线呈现。
2. 1.5x 首页签名行会换行；1.6x 及以上未验证。
3. 月卡遮罩变实后，湖面更多在卡片边缘可见；若你觉得「月夜氛围变淡」，可把亮色遮罩 alpha
   从 0.88 调回 0.72（一行改动，需你确认后再动）。
4. 深色真机只有 2 张（日历、计划），首页与「我们」用渲染；如果你要求四页都必须真机像素，
   需要先恢复一台带有效登录的设备（本地 Supabase 栈起来后我可以在下一轮补拍）。
5. 金色章节横线 20dp、章节标题 19dp 在 1.5x 下会折行，观感正常但未做 1.6x 专项。

---

## 10. 未做

- 未构建正式 APK，未覆盖 0.8.0。
- 未修改 Design Tokens、Supabase、RPC、RLS、JKS、`key.properties`。
- 未 `git reset` / `clean` / `force push`，未推送远程。
- 计划笔记与「我们」未重构（按 P3 要求）。

---

## 11. 复现

```powershell
cd F:\Between-Us
git switch ui21/redesign-2.1
flutter analyze
flutter test

# 离屏截图（深色 / 大字号 / 窄屏）
flutter test --update-goldens tool/ui211_shots/shots_test.dart

# 指标与对比图
python docs/ui-redesign-2.1.1/final_metrics.py
python docs/ui-redesign-2.1.1/build_sheets.py
python docs/ui-redesign-2.1.1/analyze_211.py
```

真机截图（需有效会话与运行中的模拟器）：

```powershell
flutter build apk --debug
powershell -File docs/ui-redesign-2.1.1/capture_211.ps1 -Page 0 -Name light-home
powershell -File docs/ui-redesign-2.1.1/capture_211.ps1 -Page 1 -Name light-calendar
powershell -File docs/ui-redesign-2.1.1/capture_211.ps1 -Page 1 -Name dark-calendar -Night 1
```