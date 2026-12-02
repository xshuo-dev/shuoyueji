# METEOR_SHOWER_UPGRADE_REPORT.md — UI 2.3.1 我们页银河流星雨升级

日期：2026-12-01　分支：`ui23/premium-redesign`　验收包：`build/release/NOT-SHIPPABLE-between-us-20261201-224616-release.apk`

## 一、修改文件清单

| 文件 | 变更 |
| --- | --- |
| `lib/shared/scenes/meteor_shower.dart` | **新增**（577 行）。流星雨专用组件：参数场、精灵缓存、画家。 |
| `lib/shared/scenes/raster_scene_animations.dart` | 删除旧 `_Meteor`/`_paintMeteor`/`meteorBurstProgress`（3 颗爆发式流星）；`RasterMilkyWayPainter` 挂载 `MeteorShowerPainter`（`_shower.paint(canvas, size)`）。星云呼吸与 36+18 颗星原样保留。 |
| `test/meteor_shower_test.dart` | **新增**（387 行，13 项专项测试）。 |
| `test/ambient_background3_test.dart` | 旧 burst 语义用例重写为「持续在场」语义；新增 `meteor_shower.dart` 导入。 |
| `android/gradle.properties` | 本机构建调优（与本功能无逻辑关联，见"已知限制"§5）：`-Xmx8G/-XX:MaxMetaspaceSize=4G/-XX:ReservedCodeCacheSize=512m` → `-Xmx3G/1G/256m`。 |

未触碰：计划笔记枫叶系统（`maple_leaf_drift.dart`）、首页玫瑰花瓣、日历月湖、银河底板 `assets/scenes/us_milky_way.webp`、数据库/Supabase/业务接口、页面结构。

## 二、流星系统设计说明

- **分层流星场** `MeteorShower`：18 条流星轨（far×5 / middle×8 / near×5 交错），手机参考屏（390×844）显示 16 条，随屏幕面积缩放（`visibleCount`，钳位 10–18）。
- **形态**：每颗流星由「柔和亮头 + 渐透明尾迹 + 外围光晕」组成，全部预渲染为精灵（`MeteorSprites`，tail 256×96 + head 96×96，`putIfAbsent` 缓存 + `toImageSync`，一次构建终身复用）；绘制期仅做旋转/缩放/透明度调制（`BlendMode.modulate`）。远非"直线加圆点"。
- **运动**：斜向下落（slope dy/|dx| ∈ [1.0, 2.6]，整体向左协调）；不对称包络（2%–10% 淡入 → 稳飞 → 90%–98.5% 缓出），路径两端各有 1.2% 周期的不可见 lip，滑出重入必然从透明开始，无瞬移/闪烁。
- **流星群**：3 组预设 cluster（[1,5,10] 淡紫 trio、[3,12] 星云蓝 duo、[9,16] 玫瑰 duo），成员共享车道/路径/休眠、相位错开 0.65%–1.2%，呈现短暂 2–3 颗接近的流星群。
- **车道防聚簇**：每层 2 条速度车道，同车道流星共享周期、相位按 slot/strata 均布 ±30% 抖动，整场相位再用黄金比例 (i·0.618) 全局散布——任何时刻天空可见流星 min≥12、max≤16，不错落成灾也不过密。
- **色彩**：月光银白 `starWarm` (40%)、淡紫 `galaxyLilac` (25%)、星云蓝 `sky42` (25%)、玫瑰粉 `galaxyRose` (10%)，全部取自现有银河调色板，与星云底板同源融合；头部仅提亮 60% 白核，无霓虹感。
- **背景层绘制**：画家挂在场景层（`RomanticSceneBackground` → `_BandScenePainter` 裁剪至银河带 rect(0,0,1,0.56)），整层 `IgnorePointer + ExcludeSemantics`，不拦截触摸、不进语义树；卡片为毛玻璃，流星从其后掠过时自然变淡，文字永远清晰。

## 三、粒子数量和运动参数（初始化生成，固定种子 520000+i·104729）

| 层 | 数量 | 速度 (px/s) | 头部峰值透明度 | 尾长 (占屏高) | 头宽 (px) | 漂移 dx (宽比) | 落差 dy (高比) |
| --- | --- | --- | --- | --- | --- | --- | --- |
| far | 5 | 115 / 145 | 0.34–0.46 | 0.17–0.24 | 2.4–3.6 | −0.30…−0.18 | 0.30–0.44 |
| middle | 8 | 185 / 225 | 0.56–0.72 | 0.26–0.36 | 3.2–5.0 | −0.34…−0.20 | 0.32–0.50 |
| near | 5 | 280 / 330 | 0.46–0.62 | 0.38–0.48 | 4.8–6.6 | −0.36…−0.22 | 0.36–0.52 |

- 休眠 rest = 参考路程时长 × (0.06–0.18)，占空比 0.85–0.95（天空不断流）。
- 尾迹运行时长度 = 屏高 × tailFrac × (0.75 + 0.55·progress)，边飞边舒展；光晕直径 = 头宽 × 10。
- 尺寸因子 = clamp(min(w,h)/390, 0.8, 1.35)：小屏减速减量、平板放大加速（上限 18 条）。
- 所有参数在 `_buildSpecs()` 一次生成，帧内零随机、零对象创建。

## 四、性能测试结果（真实测量）

| 指标 | 数值 | 方式 |
| --- | --- | --- |
| 画家绘制耗时 | 0.140–0.166 ms/帧（milkyWay 全场景含流星） | `test/ambient_background3_test.dart` 探针（预算 <20ms） |
| 枫叶场景（回归） | 0.157–0.187 ms/帧 | 同上 |
| 500 帧内存增量 | **0.20 MiB**（平稳） | `ProcessInfo` RSS 差分 |
| 帧率闸门 | maxFps=30（`ElapsedSceneAnimation`），后台/Tab 不可见/reduce-motion/用户开关全部停绘 | 既有统一动效系统，零新增 Ticker |
| Release 冷启动 | TotalTime 1951 ms（流星版）/ 3262 ms（二次覆盖安装含首次布局） | `am start -W` |

## 五、测试结果（真实输出）

- `flutter analyze` → **No issues found!**
- `flutter test test/meteor_shower_test.dart test/ambient_background3_test.dart` → **+24：All tests passed!**
- 全量 `flutter test` → **01:21 +940 ~13：All tests passed!**（940 通过 / 13 跳过）
- 专项覆盖（13 项）：数量随屏幕缩放（320×568 < 390×844=16 < 430×932 < 1024×1366=18）；方向/斜率协调；层间速度、尾长、亮度阶梯；天空密度 200 采样 min≥12/max≤16；入场错落 ≤8；重入透明（路径两端 lip）；30fps 相邻帧位移 <18px（>2000 对）；3 组流星群共角/共车道；头部两两间距 >12px 不聚堆；精灵缓存确定性 + 四色调差异；painter 耗时/内存/PNG 帧间差异；挂载经 `_BandScenePainter.inner` 且 `IgnorePointer` 祖先 + transientCallbackCount>0；`MediaQuery.disableAnimations` 下画家移除且回调数归零。

## 六、实际 AVD 截图和动态帧证据

安装：`adb install -r` 覆盖安装（未卸载、未清数据），AVD `ui23_release_verify`（1080×2400，动画缩放 1）。证据目录：`docs/ui-2.3/device/meteor-acceptance/`

| 文件 | 时刻 | 观察记录 |
| --- | --- | --- |
| `01-us-t0.png` | t≈0 | 星云底板 + 银河带多轨流星初始分布 |
| `02-us-t8.png` | t≈8s | 顶部右上天空 **3–4 条亮轨流星群**（银白/淡紫），左缘淡轨、卡间缝隙 2 条斜轨 |
| `03-us-t16.png` | t≈16s | 群已飘离，新轨自顶淡入 |
| `04-us-t28.png` | t≈28s | 左上银白淡轨、卡间中缝 1 条清晰亮轨（亮头+渐隐尾），与 t8 完全不同位置 |

逐帧对比确认：流星位置随时间连续变化（真实滑落）、方向统一斜向下、尾迹带亮头渐透明；卡片文字、按钮、底部导航全部清晰可操作；页面上另有一道玫瑰色斜痕（x≈925–995, y≈395–545）经逐帧比对**像素完全静止**，为银河底板图自带画痕，非本次动态流星，观感上与动态流星互补。

## 七、已知限制

1. **真机帧时间未测**：本阶段只有 AVD（软件渲染路径），无 Android 真机；帧时间数据来自 widget 测试探针（Flutter tester 环境），已如实标注，真机验证 BLOCKED。
2. **底部导航下方无流星**：银河动画带为场景顶部 56%（`rasterAnimationBand`），设计即如此（银河在天上）；卡间缝隙中的流星为带内掠过。
3. **毛玻璃后的流星被弱化**：卡片填充 ~68–72% 不透明，流星从卡片正后方掠过时只余微光——这是"背景层绘制、不干扰内容"的代价，天空区域不受影响。
4. **流星群密度依赖时序**：trio/duo 错峰 0.65%–1.2% 周期，偶尔只能看到 2 颗同框（第 3 颗尚在休眠 lip 内）。
5. **构建环境备注**：本机空闲内存不足（AVD 共存），Gradle 守护进程曾原生 OOM；`android/gradle.properties` 的 jvmargs 由 `-Xmx8G` 调至 `-Xmx3G`（移除 HeapDumpOnOutOfMemoryError）后构建稳定。该调整属本机构建调优，若 CI/他机内存充裕可回调。另：一次 13.4s 的增量构建产出与旧包字节相同的 APK（Flutter 编译缓存未失效），清除 `build/app/intermediates/flutter` 后强制重编解决——验收包 sha256 `9061219C…C0E185` 为调参后的真实产物。
6. **验收包为本地栈 NOT-SHIPPABLE**：指向 `http://10.0.2.2:54321` 本地 Supabase，禁止发布；正式生产包需生产 Supabase 配置另行构建。
