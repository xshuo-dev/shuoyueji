# 月湖听风 · Moonlit Lake — 日历页背景升级报告

> 任务：UI 2.3 局部视觉精修（m05523）　分支 `ui23/premium-redesign`　日期 2026-12-02
> 状态：**完成，待用户验收**（未提交、未推送、未构建正式发布 APK）

---

## 一、结论摘要

日历页底板由「灰白雾晨山水照片」替换为**程序化绘制的原创夜色月湖插画**（MoonlitLakePlatePainter 生成，1080×2400 PNG 资产）。月亮（含月面纹理、月晕）、双层远山 + 中景山脊 + 近岸松影、层间薄雾、湖面月光碎光柱与细横纹完整成立；Light / Dark 双主题一致取夜色调（夜空两种深度）。原有月历卡片、月份切换、日期选择、筛选胶囊、事件卡、底部导航、全部交互未动。

用户提出的三个第一轮问题（月亮与按钮区打架、山脊棱面感、月光射线过显）已在 v7/v8 全部解决。

> **2026-12-02 返工轮（用户验收未通过后重做，详见第九节）**：v8 仍被判定「只是深色背景、月亮和稀疏装饰线」。返工定位出**两个真因**并重做场景：① 暗色模式 `deepNight 0.42` 压暗幕布把夜板细节全部压平（降至 0.14）；② `RasterMoonWaterPainter` 的月亮 x 分数停留在 0.70（v7 月亮已移至 0.63），水面动效与月盘脱节（已同步）。底板升级为 v9：天空月光晕染 + 四组云带、月晕第四层 + 亮弧缘、第二道中景山脊 + 山脊线微光、雾带 ×4、湖面加宽涌浪 + 34 细纹 + 30 碎光 + 2 亮闪 + 反光核心，近岸加芦苇/岩石。资产更新为 691,663B（sha256 `bb367dc4…`）。

## 二、原版对比

| | 原版 | 新版（v8） |
| --- | --- | --- |
| 资产 | `assets/scenes/calendar_moon_lake.webp`（284,032B，sha256 `f6acd0ef…`，**保留未动，可回退**） | `assets/scenes/calendar_moon_lake_v2.png`（535,031B，sha256 `51e34a91…`） |
| 观感 | 灰白雾晨照片：月亮悬空、灰蓝山、湖面漫反射，层次弱 | 靛蓝紫夜空 + 暖月：月落山脊、三层山景、湖面碎光倒影，东方插画感 |
| 截图 | `before-light.png` / `before-dark.png` | `06-calendar-v8-light.png` / `07-calendar-v8-dark.png` / `08-calendar-v8-dark-scrolled.png` |

证据目录：`docs/ui-2.3/device/moonlake-acceptance/`（`02–05` 为 v6 轮次截图，`06–08` 为 v8 终版，全部来自 AVD `ui23_release_verify` 真实渲染）。

## 三、资源与代码改动

**新增**
- `lib/shared/scenes/moonlit_lake_plate.dart` — 原创底板画家（`MoonlitLakePlatePainter{isDark}`，~600 行，纯 `CustomPainter` 程序化绘制，无第三方资源）。
- `assets/scenes/calendar_moon_lake_v2.png` — 1080×2400 底板（由 golden 管线生成，`test/goldens/moonlake/plate_light.png` 同源拷贝）。
- `test/moonlit_lake_plate_goldens_test.dart` — 资产溯源 + 回归护栏（亮/暗两版 golden，doc 注明 regen 命令与资产拷贝步骤）。
- `test/goldens/moonlake/plate_light.png`、`plate_dark.png` — golden 基线。

**修改**
- `lib/shared/scenes/scene_art_assets.dart` — `pathFor(moonLake)` 指向新资产（**回退开关：改回 `calendar_moon_lake.webp` 一行即恢复原版**）。
- `lib/shared/scenes/scene_config.dart` — moonLake `hasDarkTop: true`（夜板双主题，状态栏浅色图标）。
- `lib/shared/widgets/dreamy_scene_backdrop.dart` — `RasterMoonWaterPainter` 挂载分数对齐新几何 `(moonX,moonY,waterTop,reflectionBottom)=(0.70,0.085,0.60,0.92)`；月光射线减弱（spread ×2.4→×1.9，alpha 0.018+0.012→0.011+0.007 breath）。
- `lib/features/anniversaries/anniversaries_screen.dart` — 三处 `onDarkBackground: isDark → true`（空态页头 :1089 / 详情段头 :1253 / 月历 masthead :1747，夜板配浅色字）。
- `lib/shared/scenes/raster_scene_animations.dart` — 仅上述 rays 参数。
- `test/scene_chrome_test.dart` — moonLake 状态栏图标断言 paper→night；`test/romantic_scene_test.dart` — `hasDarkTop` 场景计数 1→2。

**未动**：玫瑰（首页）、枫叶（计划笔记）、银河流星（我们）三套场景及各自测试；业务逻辑、Supabase、页面结构、导航。

## 四、色彩与图层说明（自上而下）

| 层 | 内容 | 色彩（Light / Dark） |
| --- | --- | --- |
| 夜空 | 四段纵向渐变 | #2D2854→#4A4470→#5E5480→#6E5F82 / #0B1029→#161A38→#1D1F42→#2A2547 |
| 星点 | 14 颗，避月（距 < r×2.4 跳过），α .22–.44 | 月白 |
| 月晕 | 3 层径向（r×1.9/2.9/4.1） | #F4E3C2 α .16/.085/.04 |
| 月盘 | 径向渐变 + 5 处月海 + 暖边描边 | #FFFAF0→#F7EAD0→#EBD8B0；maria #D2BC94 |
| 远山（双层） | 折线山脊 + jitter 细分（seed 11，±0.016w/±0.006h），填充 α 渐隐（stops 0/.55/1）；月峰接触点柔光 | #7B79A6/#6B69A0（前层 dark #262A50→#1A1D3C）；接触 #FFEFC9 α.20 |
| 薄雾 | 两带软椭圆瓣×5（seed 3301+y*1000），禁全宽 rect | #D6D2EA α .10/.06 |
| 中景山脊 | 折线 + 细分 | #4A4A76→#3E3F68 |
| 近岸 | 岸线 + 左右松影（seed 71/97） | #393A62→#2C2D52 |
| 湖体 | 四段渐变 + 地平亮缝 | #34386A→#262A56→#1A1D42→#141536 / #10142C→…→#060817；缝 #B9B4D6 α.20 |
| 湖面动态 | 山影倒影带、月光碎光柱（椭圆 α.12 + 18 条碎光线 seed 8801）、20 细横纹（seed 4600）、地平暖玫瑰微光（#C99AA6 α.09） | 湖面仅既有 `RasterMoonWaterPainter` 呼吸光效（30fps、reduce-motion/后台/Tab 停绘闸门齐备），无新增 Ticker |
| 底部收束 | 0.86h→1 渐隐 | #141230 α.55 / deepNight |

几何契约：`moonXF=0.63, moonYF=0.085, moonRadiusF=0.086, waterLineF=0.600`（画家注释与 `RasterMoonWaterPainter` 挂载分数强制同步）。

## 五、验证

- `flutter analyze` → **No issues found!**
- `flutter test`（全量）→ **942 passed / 13 skipped**（含新增 golden 护脸测试；scene_chrome / romantic_scene 断言已同步夜板语义）。
- 底板渲染走 golden 管线（`--update-goldens`，logical 1080×2400 @ dpr 1.0），v1–v8 每轮目检后落盘。
- AVD 真机验证：`NOT-SHIPPABLE-between-us-20261202-121626-release.apk`（85,637,290B，sha256 `D038D0378AD9341C…DF22E`，V2 证书 CN=PeakVision Between Us）覆盖安装（数据保留），`am start` TotalTime 1388ms；亮/暗/滚动三张截图（`06/07/08`）目检通过。

## 六、回退方式

1. `scene_art_assets.dart` 的 `pathFor` 改回 `'assets/scenes/calendar_moon_lake.webp'`（一行）；
2. （可选）`scene_config.dart` `hasDarkTop` 回 false、`anniversaries_screen.dart` 三处回 `isDark`、`dreamy_scene_backdrop.dart` 分数回 `(0.80,0.135,0.62,0.94)`。
旧资产原样保留，无覆盖。

## 七、已知限制

- 底板为程序化插画（图像生成通道本轮不可用），湖面倒影为风格化碎光而非物理反射；月海图案为抽象笔触。
- ~~暗色模式下底板整体受 `deepNight α.42` 幕调暗~~（返工轮已改为 α.14，见第九节）。
- 状态栏图标断言（scene_chrome）与 `hasDarkTop` 计数（romantic_scene）耦合夜板语义；若未来把 moonLake 换回浅色底板需同步改回。
- 真机（非模拟器）帧率与功耗未测量（NOT VERIFIED；本轮仅模拟器验收）。

## 九、返工轮（2026-12-02，m06389）

**验收反馈**：v8 仍读作「深色背景 + 月亮 + 稀疏装饰线」，缺少完整场景感。

**根因（返工探查定位）**：
1. `DreamySceneBackdrop` 暗色模式 `deepNight α.42` 幕布把夜板压平——夜板本身已是夜色场景，无需重度调暗。**修复：0.42 → 0.14**。
2. `RasterMoonWaterPainter` 挂载分数 `moonX 0.70` 是 v6 时代的旧值；v7 月亮已移到 0.63，导致呼吸月晕、月光锥、涟漪、碎光全部与月盘错位——这正是「装饰线与月亮脱节」的来源。**修复：0.70 → 0.63**（注释同步）。

**v9 场景丰富化（`moonlit_lake_plate.dart`）**：
- 天空：月光暖晕染补丁（r 0.34w）+ **四组月光云带**（双层瓣+受光上缘）+ 月下细云丝 + 3 朵远云斑。
- 月亮：月晕加第 4 外层（5.8r）+ 各层增强；月盘加**受光弧缘**（左上亮边）。
- 山体：新增**第二道中景山脊**（`_paintMidForeRidge`，深紫 y≈0.45–0.50）；中景山脊加**山脊线微光**描边；雾带增至 4 条（含贴水线低雾）。
- 湖面：地平线接缝增强（α .26/宽 1.5）；近岸暗带（山脚入水）；**4 条加宽涌浪** + 细纹 20→**34** + 碎光 18→**30**（亮版 α .36）+ **2 处亮闪** + 反光柱**亮核心**。
- 近岸：新增**芦苇簇**（左右各一，5 茎+种穗）与 **3 块岸石**（带月光顶光）。
- 底部渐隐 light 0.55 → 0.45（保湖面纹理可见）。

**资产与门禁**：`calendar_moon_lake_v2.png` 更新为 691,663B（sha256 `bb367dc4…`，生成源 goldens `plate_light/dark.png` 同步重渲）。`flutter analyze` No issues；全量 `flutter test` **943 passed / 13 skipped**。

**最终验收包**：`NOT-SHIPPABLE-between-us-20261202-133312-release.apk`，sha256 `B9B4A0AA…339C1`（与玫瑰返工同包）。**本地栈包，禁止发布。**

**返工证据（`docs/ui-2.3/device/moonlake-acceptance/`）**：`v9-calendar-light.png`（580,518B：月+云带+山脊+湖面碎光完整可见，白卡对比正常）、`v9-calendar-light-scrolled.png`（滚动后湖面区与卡片协调）、`v9-calendar-dark.png`（548,877B：α.14 幕下夜板细节完整——月面纹理/山月遮挡/碎光柱/芦苇岩石清晰，文字对比保持）、`v9-home-dark-check.png`（首页深色核验）。
