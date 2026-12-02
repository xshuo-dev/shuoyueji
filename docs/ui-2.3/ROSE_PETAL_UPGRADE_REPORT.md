# UI 2.3.1 首页「玫瑰花园 · Rose Reverie」花瓣系统升级报告

- 日期：2026-12-02
- 分支：`ui23/premium-redesign`（本任务改动**未提交**，等待用户验收）
- 范围：仅首页（home tab）花瓣氛围层；月湖 / 枫叶 / 银河流星与全部业务逻辑未动。

## 1. 结论

首页花瓣从「小而稀疏的樱花瓣」升级为**高保真玫瑰花瓣粒子系统**：不对称卷曲瓣形（3 种剪影 × 5 种品牌色调 × 镜像）、叶脉与折痕细节、透光边缘、三层景深，错落分批入场、30fps 门控。门禁 `flutter analyze` No issues、全量 `flutter test` 全绿，AVD 实机多时刻截图验收通过。

> **2026-12-02 返工轮（用户验收未通过后重做，详见第 10 节）**：初版 18 片密度被判定「不够漫天」。返工后花瓣预算 **18 → 70 片**（near 6 / mid 22 / far 42），远景加大加亮（13–19px、α .36–.54）并加入奶油色调，中景填充对比加深（deep 0.62）。**PERF 实测 0.75 ms/帧**（30fps 预算 33ms，占比 2.3%）。全量门禁复跑通过。

## 2. 关键架构事实（为什么改这里）

- 首页**不**走 `SceneKind.roseGarden` 栅格路径。`lib/features/home/home_screen.dart:924-937` 为
  `Stack[DreamySceneBackdrop(sunsetMeadow) + AmbientEffectOverlay(AmbientPreset.home, enabled: petalAnimationEnabled) + RefreshIndicator > ListView]`。
- 用户看到的花瓣来自共享前景层 `lib/shared/widgets/ambient_effect.dart` 的 `AmbientEffectOverlay`（home/us/notes/calendar 四个 preset 共用）。
- `RasterRosePetalsPainter`（`lib/shared/scenes/raster_scene_animations.dart:39-158`）只被测试与 golden 使用，本次不改。
- `lib/shared/widgets/petal_drift.dart` 是 ambient 的薄封装（`buildPetals`→`buildAmbientParticles(AmbientPreset.home)`），其测试同步更新。

## 3. 改动清单

| 文件 | 改动 |
| --- | --- |
| `lib/shared/widgets/ambient_effect.dart` | ① `AmbientParticle` 新增 `variant` 字段；② `AmbientEffectConfig` 新增 `silhouetteVariants` 开关（默认 false，**仅 home 开启**）；③ home 配方重写：near rosePetal×5（36–52px，α .64–.84）、mid **rosePetal**×6（24–32px，α .50–.66）、far cherryPetal×7（13–17px，α .32–.48），共 18 片；④ `_pathFor(rosePetal, v0/v1/v2)` 卷曲不对称瓣 / 镜像 / 圆扇三剪影，并保留 **variant -1 旧轮廓**（us 页近景也是 rosePetal，非升级 preset 走旧瓣形）；⑤ 精灵新增 `_roseVeins`（中脉+侧脉）与 `_roseBaseFold`（基部卷曲月牙）与透光边 `edgeLight`——**全部经 `roseDetail = config.silhouetteVariants` 门控**；⑥ 侧缘淡出（`edgeFade`）——仅升级 preset 生效；⑦ 填充渐变对比度（deep near .70 / mid-far .55，light lerp .10）——仅升级 preset 生效；⑧ mid 层色调池 home 专属扩展 `[0,1,3]`（3=roseDust）。 |
| `test/ambient_effect_test.dart` | home 断言同步新配方（数量/尺寸/透明度/变体范围）+ 新增剪影与色调多样性断言；`near/far` 对比测试改为按真实分层（depth ≥0.9 / ≤0.3）取样——accent 微光 `depth 0.6` 落在 `isNear` 阈值内属既有怪癖，不再混入花瓣对比。 |
| `test/petal_drift_test.dart` | 数量 6..10 → 12..20；size 上限 32 → 52；opacity 下限 0.34 → 0.32；lanes 容差 −2 → −4。 |
| `test/ambient_background3_test.dart` | home 分层数量 3/2/5 → 5/6/7。 |
| `test/goldens/ambient_*.png` | 四张基线重新生成：home 为有意升级；calendar/notes/us 为重构后的亚像素 AA 重排（最大 41px / 0.01%，无可见差异），复跑两次稳定通过。 |

未动：`RasterRosePetalsPainter`、月湖底板与水光、`maple_leaf_drift.dart`、`meteor_shower.dart`、`DreamySceneBackdrop`、`MoonlitLakePlatePainter`、全部业务/Supabase 代码。

## 4. 设计说明（对照任务要求）

- **P1 形态**：非对称卷曲玫瑰瓣——一端略尖 `(0.05,-0.56)`、一端圆润、右缘双波、左腰收窄；精灵烘焙叶脉（中脉+两对侧脉 stroke α.55）、基部白色卷曲月牙、径向高光、渐变明暗、`edgeLight` 半透明边缘；3 剪影 × 2 变体（镜像/圆扇）× 5 色调，同屏不重复感。
- **P2 三层粒子**：远（13–17px / α .32–.48 / fall ×1.55 / sway ×0.62）、中（24–32px / α .50–.66 / ×1.24 / ×0.80）、近（36–52px / α .64–.84 / ×1.0 / 近景阴影+高对比）；手机（390×844）18 片，满足 12–20；分批进入由 per-particle phase（seed 20261023）保证。
- **P3 运动**：沿用既有的双正弦 sway + arc 弧线 + wind 漂移 + flutter 上升回旋 + 独立 spin/flip/tilt/phase（`ambientPosition`/`ambientRotation`/`ambientFlip`），本次未改运动数学；无新增 Ticker、无瞬移/同步。
- **P4 色彩**：petalRose `0xFFE8B3BF`、petalMist、roseDust `0xFFB98190` 为主，奶油白/香槟仅边缘光；无荧光粉/大红。
- **P5 保护**：`IgnorePointer` 不拦触摸；近景花瓣透明度上限 0.84 且带阴影柔和；卡片为半透明玻璃面，花瓣从卡片后透出形成景深而不遮字（见截图证据）；reduced-motion / 用户开关 / 后台 / Tab 停绘逻辑全部复用未改。
- **性能**：精灵与 fill shader 全缓存（帧内零分配）；`SceneFrameGate(30fps)`、RepaintBoundary 局部重绘保持；测试基线 `PERF ambient3` 类探针继续通过。

## 5. 验证（真实输出）

- `flutter analyze` → **No issues found!**
- `flutter test`（全量）→ **00:49 +943 ~13: All tests passed!**（943 passed / 13 skipped；较上一版 +1 为新增剪影/色调多样性测试）
- 相关文件组合跑：`petal_drift + ambient_effect + romantic_scene + ambient_background3 + meteor_shower + maple_leaf_drift` → **+99: All tests passed!**
- golden 回归：`ambient_goldens_test` 4 项全过，且**复跑两次稳定通过**（初版改动曾让 calendar/us 基线出现 24–41px 亚像素 AA 差异，经 `silhouetteVariants` 全量门控 + 基线重渲染后归零）。
- 构建（最终版）：`tool/release_build.ps1 -AllowLocalStack` → `build\release\NOT-SHIPPABLE-between-us-20261202-125956-release.apk`，85,702,826 B，sha256 `77ACCF83C7762AE05F2DAD79D4BF3451A42656C4802AD0F9697845AEE285E27E`，V2 证书 CN=PeakVision Between Us（`61277bce…15b75`）。**警告：本地栈包，禁止发布。**（中途版本 `NOT-SHIPPABLE-between-us-20261202-124827-release.apk` sha256 `B645EA66…` 已被最终版取代）
- 设备：`adb install -r` Success（数据保留），`am start -W` TotalTime 1140ms，冷启动首页正常。

## 6. AVD 截图证据（`docs/ui-2.3/device/rose-acceptance/`）

| 文件 | 内容 | 目检结论 |
| --- | --- | --- |
| `01-home-rose-t0.png` | 首页顶部 t0 | 右上大瓣（~90px，卷曲+叶脉清晰）落 Hero 卡右上水印区，不遮文字；多片远景幽灵瓣透卡可见；导航区无瓣 |
| `02-home-rose-t8.png` | t+8s | 瓣位全部移动（动态确认）；一瓣半透明掠过品牌标题右缘，字仍可读；(940,1900) 近景瓣叶脉/折痕/透光边完整，紧邻「写答案」但不触碰 |
| `03-home-rose-t16.png` | t+16s | (830,310) 大瓣带完整叶脉落头像簇附近，头像仍清晰；近/中/远三层同屏；布局与文字全部无遮挡 |
| `04-home-rose-scrolled-t27.png` | 滚动后 | 卡片滚动流畅，花瓣继续飘落，问答卡文字可读 |
| `05-home-rose-back-top.png` | 回到顶部 | 回滚正常，顶部构图与 t 系列一致 |
| `06-home-rose-dark.png` | 深色模式 | 深卡上浅玫瑰描边花瓣克制可见；状态栏白字仍可读；无霓虹感 |
| `07-home-rose-final.png` | 最终版 APK 冷启动 | 首页花瓣/布局/文字全部正常，验收通过 |

## 7. 已知限制

- 花瓣经过半透明卡片时呈「透玻璃」效果（设计使然，景深来源）；若某瓣恰停在文字正后方，因透明度 ≤0.84 且文字为实色，可读性不受影响（截图 02/03 已验证最坏情况）。
- 近景大瓣同一时刻通常 1–3 片（18 片分布在整条下落周期内错落入场）——符合「错落节奏、禁暴雨密度」；如需更满可调 `nearCount`。
- 深色模式下状态栏区域会有花瓣掠过（全屏氛围层既有行为，非本次引入）。
- 真机（非 AVD）帧时间未测——本机无物理设备，沿用 NOT VERIFIED 标记。

## 8. 踩坑记录（跨 preset 波及与门控）

1. **us 页近景也是 rosePetal**：新瓣形/叶脉/基部卷曲最初全局生效，us 基线立即出现差异 → `_pathFor` 保留 variant `-1` 旧轮廓、veins/fold/edgeLight 全部经 `roseDetail` 门控。
2. **共享绘制常量**：fill shader 对比度（0.18/0.66/0.50 → 0.10/0.70/0.55）、fold α（0.34→0.42）、edgeFade 侧缘淡出最初也是全局的 → 全部门控；HEAD 的 `_scratch.style = fill` 粒子间复位保持无条件（门控它会改变非升级 preset 的样式残留行为）。
3. **随机流守恒**：`variant` 抽取与 mid 色调池仅对 `silhouetteVariants=true` 的 preset 消耗随机数，其他 preset 的粒子参数序列与升级前一致。
4. **accent 微光 `depth 0.6`** 恰好落在 `isNear`（≥0.6）内，测试的 near/far 均值对比曾把它当花瓣混入——改为按 depth ≥0.9 / ≤0.3 取样。

## 9. 回退

- 单点回退：`AmbientPreset.home` 配方恢复旧值（near rosePetal×3 22–32px、无 midType/`silhouetteVariants`、far×5 10–15px），`_pathFor(rosePetal)` 恢复旧椭圆路径即可；测试断言随配方同步。
- 本任务改动与月湖听风（已验收）、枫叶、流星任务改动同在工作区，**均未提交**；按用户要求本次不执行 Git 提交。

## 10. 返工轮（2026-12-02，m06389）

**验收反馈**：18 片初版「必须仔细寻找才能看到花瓣」，密度不达标。

**返工内容（`AmbientPreset.home` 配方）**：

| 层 | 初版 | 返工后 |
| --- | --- | --- |
| near | rosePetal ×5，36–52px，α .64–.84 | **×6，44–64px，α .68–.88** |
| mid | rosePetal ×6，24–32px，α .50–.66 | **×22，22–36px，α .58–.74** |
| far | cherryPetal ×7，13–17px，α .32–.48 | **×42，13–19px，α .36–.54** |
| 合计 | 18 片 | **70 片** |

- far 色调池加入**奶油白（tint 2）**，避免远景读成一片平粉（仅 `silhouetteVariants` preset 生效，随机流守恒不变）。
- mid 层填充对比加深：deep lerp 0.55 → **0.62**（near 保持 0.72）。
- 迭代过程：18 → 47（far 26/mid 15）预览目检仍偏稀 → 70（far 42/mid 22）golden 预览与实机截图达标。

**测试同步**：`ambient_effect_test`（42/22/70 分层断言）、`ambient_background3`（6/22/42）、`petal_drift_test`（数量 40..70、size ≤64、opacity ≤0.90、车道测试重写为「≥70% 独立车道 + 每 1/6 宽度 ≥4 片」——70 片下逐瓣唯一车道在数学上不可行，改验覆盖均匀性）。

**性能实测（P4）**：widget 级探针 120 帧泵送实测 **0.75 ms/帧**（70 片全预算，含测试框架开销；30fps 门控预算 33.3ms，占用 2.3%）。release 包 gfxinfo 无帧数据（非 debuggable，HWUI profiling 关闭，属预期）。

**门禁**：`flutter analyze` No issues；全量 `flutter test` **943 passed / 13 skipped**；golden 复跑两次稳定通过（notes 基线字节未变）。

**最终验收包**：`build\release\NOT-SHIPPABLE-between-us-20261202-133312-release.apk`，85,859,458 B，sha256 `B9B4A0AA190872548F32141BB277B5030EA386FBD5660C34DA152B88613339C1`，V2 证书 CN=PeakVision Between Us。**本地栈包，禁止发布。**（中途包 125956/sha 77ACCF83… 与 132704/sha 477760EC… 已被取代）

**返工证据（`docs/ui-2.3/device/rose-acceptance/`）**：`r2-01-home-t0 / r2-02-home-t8 / r2-03-home-t16`（47 片过渡版，验证运动）、`r2-04-final-t0 / r2-05-final-t8 / r2-06-final-t16`（70 片终版：问答卡区域同时可见 10+ 片三层花瓣，近景大瓣叶脉清晰，header 与卡片间隙均有分布）、`r2-07-final-scrolled`（滚动后花瓣在内容间隙持续可见）。
