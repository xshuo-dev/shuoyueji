# 未提交变更审查（UI 2.3.1 场景升级）

> **本轮未做任何写操作**：未 `git add` / `commit` / `stash` / `checkout` / `restore` / `clean`。以下仅为读取 `git status` 与 `git diff` 的记录。
> 审查时间：2026-12-02 14:19（UTC+8）

---

## 0. 数量核对（与任务书不一致，需明确）

任务书说"17 个未提交文件"。实际 `git status --porcelain` 结果：

| 类别 | 数量 | 说明 |
| --- | --- | --- |
| 已跟踪但被修改（`M`） | **15** | 见下 §1 |
| 新增未跟踪的场景源文件（`??`，与本次改动直接相关） | **3** | `maple_leaf_drift.dart`、`meteor_shower.dart`、`moonlit_lake_plate.dart` |
| 新增未跟踪的测试文件（`??`） | **3** | `maple_leaf_drift_test.dart`、`meteor_shower_test.dart`、`moonlit_lake_plate_goldens_test.dart` |
| 新增未跟踪的资产 / golden 目录 | 2 项 | `assets/scenes/calendar_moon_lake_v2.png`、`test/goldens/moonlake/` |
| 其他未跟踪（与本次改动**无关**的杂物） | 40+ | `.backup/`、`.code-security/`、`ShuoYueJi_A1_Codex_Kit/`、`delivery/`、`reports/`、`releases/`、`tool/ui2*_patch_*.py`、`_patch_today*.py`、`whale-pet-official-balance.patch`、各目录下的 `.dsh-ops-update-*.lock` 等 |

> **判定：15（已跟踪改动）+ 3（新场景源文件）+ 3（新测试文件）≈ 21 项与 UI 2.3.1 直接相关**。任务书的"17"应为较早时点的口径。本文件按**实际 15 个已跟踪修改**逐项记录 —— 这是"可能被覆盖/丢失"的真正风险面，因为未跟踪文件不会被执行 `git checkout` 覆盖。

---

## 1. 逐项记录（15 个已跟踪修改）

### 1.1 `android/gradle.properties` 🔴 构建配置

| 项 | 内容 |
| --- | --- |
| 变更 | JVM 内存从 `-Xmx8G -XX:MaxMetaspaceSize=4G -XX:ReservedCodeCacheSize=512m` 降到 `-Xmx3G -XX:MaxMetaspaceSize=1G -XX:ReservedCodeCacheSize=256m`；移除 `-XX:+HeapDumpOnOutOfMemoryError` |
| 目的 | 适配低内存机器/CI，让 Gradle 不要占 8G |
| 与 UI 2.3.1 关系 | **无关**（纯环境适配） |
| 风险 | 🔴 **高**。① 3G 对 Flutter + R8 release 构建可能不够，可能 OOM 或长时间 GC；② 移除了堆转储，构建 OOM 时更难排查；③ 这是"个人机器适配"混进了 2.3.1 视觉提交，**不应与本轮视觉改动同一次提交** |
| 建议 | **保留内容，但必须拆成独立提交**，例如 `chore(build): lower gradle jvm heap for low-memory dev machines`。若团队有构建机，应改为 `~/.gradle/gradle.properties` 本地覆盖而非入库 |

### 1.2 `lib/features/anniversaries/anniversaries_screen.dart` 🟡 视觉语义

| 项 | 内容 |
| --- | --- |
| 变更 | 3 处 `onDarkBackground: isDark` → `onDarkBackground: true`（约 `:1086, :1251, :1745`） |
| 目的 | 月湖场景本身就是夜景，深色文字在浅色模式下也读不清，所以标题/分区头固定走深色底反白 |
| 与 UI 2.3.1 关系 | ✅ **是**（月湖背景升级的配套） |
| 风险 | 🟡 中。把响应式 `isDark` 硬编码成 `true`，一旦未来换回浅色日历底图，会出现白底白字。注释已写明原因（"The moonlit-lake plate is a night scene in both themes"），可接受 |
| 建议 | 保留。但建议把"底图是否夜景"抽成 `SceneConfig.hasDarkTop`（该字段本次已在 1.5 改为 true），让页面读配置而不是写字面量 `true` |

### 1.3 `lib/shared/scenes/raster_scene_animations.dart` 🟡 场景接线

| 项 | 内容 |
| --- | --- |
| 变更 | 249 行改动，净减少约 200 行：① `import scene_accents` → 改为 `maple_leaf_drift` + `meteor_shower`；② `autumnMaple` 的 painter 从 `RasterMapleLeavesPainter` 换成 `MapleLeafDriftPainter`；③ `RasterMoonWaterPainter` 的月光光柱宽度 `2.4 → 1.9`、alpha `0.018+0.012 → 0.011+0.007`（更弱） |
| 目的 | 把枫叶/流星动画迁到独立文件，并调弱月光光柱让画面更静 |
| 与 UI 2.3.1 关系 | ✅ **是** |
| 风险 | 🟡 中。①`RasterMapleLeavesPainter` 是否还有其他引用？若成为死代码，`flutter analyze` 不一定报（public class），会留技术债；②月光减弱 39% 属于**主观视觉判断**，需人工确认冻结基准是否允许 |
| 建议 | 保留。建议确认 `RasterMapleLeavesPainter` 已无引用后删除，或标注 `@Deprecated` |

### 1.4 `lib/shared/scenes/scene_art_assets.dart` 🟡 资产路径

| 项 | 内容 |
| --- | --- |
| 变更 | `SceneKind.moonLake` → `'assets/scenes/calendar_moon_lake.webp'` 改为 `'assets/scenes/calendar_moon_lake_v2.png'`；注释写明旧文件保留、可一键回滚 |
| 目的 | 启用新版月湖原画（`MoonlitLakePlatePainter` 生成的 PNG，691KB） |
| 与 UI 2.3.1 关系 | ✅ **是** |
| 风险 | 🟡 中。① **PNG 691KB 替代 WebP**，包体增大（需确认原 webp 大小）；② 该 PNG 是**未跟踪文件** `assets/scenes/calendar_moon_lake_v2.png`，若只提交本行不改资产，构建会**运行时缺图**；③ 需确认 `pubspec.yaml` 的 `assets:` 通配是否覆盖 `assets/scenes/` |
| 建议 | **保留，但必须与 `calendar_moon_lake_v2.png` 同一提交**。建议后续转 WebP（视觉无损、体积降 60%+） |

### 1.5 `lib/shared/scenes/scene_config.dart` 🟡 场景配置

| 项 | 内容 |
| --- | --- |
| 变更 | `SceneConfig.moonLake` 的 `hasDarkTop: false → true`（4 行 diff，含注释） |
| 目的 | 月湖为夜景，顶部 chrome 恒为深色 |
| 与 UI 2.3.1 关系 | ✅ **是**（与 1.2 联动） |
| 风险 | 🟢 低 |
| 建议 | 保留。可作为 1.2 的替代实现点（见 1.2 建议） |

### 1.6 `lib/shared/widgets/ambient_effect.dart` 🔴 视觉大改

| 项 | 内容 |
| --- | --- |
| 变更 | 218 行：① 新增 `AmbientParticle.variant`（0..2 花瓣轮廓变体）+ `AmbientEffectConfig.silhouetteVariants` 开关；② `AmbientPreset.home` 粒子数量 **3+5+2=10 → 6+42+22=70**，尺寸 22-32 → 44-64（近层翻倍）、mid 层由 `cherryPetal` 改 `rosePetal`；③ `_tintFor` 增加 mid/cream 色池；④ `_PetalSprite` 增加 `veins` / `edgeLight` 字段与描边渲染 |
| 目的 | UI 2.3.1 玫瑰花瓣升级："满天花瓣"密度 + 每片轮廓不重样 + 半透明边缘高光 |
| 与 UI 2.3.1 关系 | ✅ **是，核心** |
| 风险 | 🔴 **高（性能）**。粒子数从 10 → 70（**7 倍**），且每片增加了 veins path 与 edge stroke。本轮实跑 `ambient_background3_test` 的 paint-cost probe 显示：静态 `moonLake` avg **26.58ms/frame**、`autumnMaple` **31.70ms/frame**、`milkyWay` **65.21ms/frame** —— 这些是 `toImage` 离屏渲染成本，不完全等价真机 GPU，但 **milkyWay 65ms 已远超 16.7ms 帧预算**。需真机确认首页是否掉帧 |
| 建议 | **保留但需性能门禁**：① 在低端机实测首页 FPS；② 考虑 far 层 42 片改用 `drawAtlas`/图片 sprite 而非每帧重建 Path；③ `silhouetteVariants` 已用配置开关隔离，其他 preset 不受影响（这点做得好） |

### 1.7 `lib/shared/widgets/dreamy_scene_backdrop.dart` 🟡 覆盖层与月亮位置

| 项 | 内容 |
| --- | --- |
| 变更 | ①dark 模式统一压暗层 alpha `0.42 → 0.14`；②`RasterMoonWaterPainter` 月亮坐标 `(0.80, 0.135) → (0.63, 0.085)`、水线 `0.62 → 0.60`、倒影底 `0.94 → 0.92`，与 `MoonlitLakePlatePainter` 对齐；③一处空行 |
| 目的 | 让动态水面与新版静态原画的月亮重合；夜景不再被二次压暗 |
| 与 UI 2.3.1 关系 | ✅ **是** |
| 风险 | 🟡 中。压暗层 0.42→0.14 是 **dark 模式全局变化**，会影响**所有四个 tab** 的深色观感，不只日历。需人工确认四页 dark 都通过 |
| 建议 | 保留。建议在 dark 模式下四页各截一张图留证（`docs/ui-2.3/device/*-acceptance/` 已有目录，可复用） |

### 1.8–1.10 `test/goldens/ambient_*.png` 🟡 基准图

| 文件 | 变化 | 说明 |
| --- | --- | --- |
| `ambient_home.png` | 9,250 → **53,813** 字节（**5.8 倍**） | 花瓣从 10 → 70，基准图信息量暴增，属预期 |
| `ambient_calendar.png` | 5,443 → 5,440 | 几乎无变化（-3 字节） |
| `ambient_us.png` | 7,320 → 7,319 | 几乎无变化（-1 字节） |

- 与 UI 2.3.1 关系：✅ 是（跟随 1.6 更新）
- 风险：🟡 中。**`ambient_home` 的 5.8 倍增长说明新基准的逐像素稳定性依赖 70 个粒子的随机种子**。若 `buildAmbientParticles` 使用 `Random()` 无种子，golden 会 flaky。需确认种子固定。
- 建议：保留。**核验 `buildAmbientParticles` 的 Random 是否 seeded**（若否，golden 天生不稳，应改为断言粒子统计特征而非像素）。

### 1.11 `test/ambient_effect_test.dart` 🟡 跟随断言

- 变更：76 行，断言值全面改为新参数（near 6/44-64、mid 22/22-36、far 42/13-19、总 70），并新增 `particle.variant inInclusiveRange(0,2)`、`mid.type == rosePetal`
- 与 UI 2.3.1 关系：✅
- 风险：🟢 低（这是正确的"改实现就改断言"）
- 建议：保留

### 1.12 `test/ambient_background3_test.dart` 🟡 新增性能探针

- 变更：130 行，引入 `maple_leaf_drift` / `meteor_shower`，把原先的"四场景明暗不同"单测改为逐场景 paint hash + **paint-cost probe**（输出 `PERF ambient3 static <scene>: avg xx ms/frame`）
- 与 UI 2.3.1 关系：✅
- 风险：🟢 低（但注意：probe 只是 `print`，**没有断言阈值**，掉帧不会被测试拦住）
- 建议：保留，并**建议给 probe 加阈值断言**（例如 `expect(avg, lessThan(33))`），把性能变成可回归的门禁

### 1.13 `test/petal_drift_test.dart` 🟡 跟随断言

- 变更：34 行，"6~10 片"改为"40~70 片"、尺寸上限 32→64、透明度 0.34-0.86 → 0.32-0.90
- 与 UI 2.3.1 关系：✅
- 风险：🟢 低
- 建议：保留

### 1.14 `test/romantic_scene_test.dart` 🟡 微调（8 行）
### 1.15 `test/scene_chrome_test.dart` 🟡 微调（8 行）

- 与 UI 2.3.1 关系：✅（跟随 `hasDarkTop` 变化）
- 风险：🟢 低
- 建议：保留

---

## 2. 与本次改动直接相关的新增未跟踪文件

| 文件 | 大小 | 作用 | 必须保留 |
| --- | --- | --- | --- |
| `lib/shared/scenes/maple_leaf_drift.dart` | 18,597 B | `MapleLeafDriftPainter` 新实现 | ✅ **必须**（否则 1.3 编译失败） |
| `lib/shared/scenes/meteor_shower.dart` | 19,802 B | `MeteorShowerPainter` | ✅ **必须** |
| `lib/shared/scenes/moonlit_lake_plate.dart` | 29,983 B | `MoonlitLakePlatePainter`（生成静态原画） | ✅ **必须** |
| `assets/scenes/calendar_moon_lake_v2.png` | 691,663 B | 新日历底图 | ✅ **必须**（否则 1.4 缺图） |
| `test/maple_leaf_drift_test.dart` | — | 枫叶动画测试 | ✅ 建议 |
| `test/meteor_shower_test.dart` | — | 流星测试 | ✅ 建议 |
| `test/moonlit_lake_plate_goldens_test.dart` | — | 月湖 golden | ✅ 建议 |
| `test/goldens/moonlake/` | 目录 | 月湖基准图 | ✅ 建议 |
| `docs/ui-2.3/*_UPGRADE_REPORT.md`（3 份） | — | 三份升级报告 | ✅ 建议（文档证据） |
| `docs/ui-2.3/device/{maple,meteor,moonlake,rose}-acceptance/` | 目录 | 真机验收截图 | ✅ 建议 |
| `docs/ui-2.4/` | 目录 | 下一阶段方案（未开工） | 🟡 可暂留，确认后再提交 |

> ⚠️ **关键提醒**：1.3 / 1.4 两处已跟踪修改**依赖上述未跟踪文件**。若只 `git add -u`（只提交已跟踪文件），会得到一个**编译失败 + 运行缺图**的提交。必须 `git add` 全部相关文件。

---

## 3. 无��未跟踪杂物（未纳入本次提交，风险提示）

`git status` 中大量与 UI 2.3.1 无关的未跟踪项，**本轮未触碰**，仅记录：

- 备份与外部包：`.backup/`、`.agent-backup/`、`ShuoYueJi_A1_Codex_Kit/`、`delivery/`、`releases/`、`reports/`、`design-reference/`、`docs/design_kit/`
- 一次性脚本：`_patch_today*.py`、`tool/ui23_patch_*.{py,ps1}`、`tool/ui24_p1_*.py`…`ui24_p5_*.py`、`tools/patch_strings_221.py`、`whale-pet-official-balance.patch`
- 构建产物：`android/build/`、`libapp_probe.so`、`*.log`（`build.log`、`full*.log`、`w2-4.log`、`hero2.log`、`cal.log`、`skip.log`、`test_*.log`、`_emu_*.log`）
- 锁文件：`lib/**/.dsh-ops-update-*.lock`、`docs/**/.dsh-ops-update-*.lock`、`test/.dsh-ops-update-*.lock`（**10+ 个，已散落进源码树**）
- 测试失败残留：`test/failures/*.png`（12 张，2026-12-02 12:51-13:30 生成）

风险：`lib/` 与 `test/` 内部混入 `.lock` 文件说明有自动化工具在**源码目录**写入状态文件。这会让 `flutter pub get` / 打包扫描变杂，且可能被误提交。

---

## 4. 当前工作区的健康度验证

本轮实跑（只读，不改代码）：

```
flutter test test/petal_drift_test.dart test/ambient_effect_test.dart \
             test/ambient_background3_test.dart test/scene_chrome_test.dart \
             test/romantic_scene_test.dart test/maple_leaf_drift_test.dart \
             test/meteor_shower_test.dart test/moonlit_lake_plate_goldens_test.dart
→ All tests passed! (+110)

flutter test test/ambient_goldens_test.dart
→ All tests passed! (+4)
```

**结论：当前工作区是绿的、golden 与实现一致、不处于半成品状态。** 这降低了"改动被误覆盖"的紧急度，但仍需遵守不提交原则。

---

## 5. 总体判断与建议（不执行，供审核）

| 项 | 判断 |
| --- | --- |
| 是否属于 UI 2.3.1（枫叶/流星/月湖/玫瑰） | 15 项中 **14 项是**；`android/gradle.properties` **不是** |
| 是否存在构建配置改动 | ✅ 有，1 项（gradle 堆内存 8G→3G） |
| 潜在风险最高的三项 | ① `gradle.properties` 降配可能 OOM；② `ambient_effect` 粒子 10→70 的性能；③ `scene_art_assets` 换 PNG 但资产未跟踪，易漏提交 |
| 建议保留 | **全部 15 项 + 全部相关新文件**。视觉方向明确、测试全绿、有回滚注释 |
| 建议拆分 | `android/gradle.properties` 独立提交；PNG 资产与 `scene_art_assets.dart` 强制同提交 |
| 建议补齐 | golden 随机种子核查；性能 probe 加阈值断言；删除 `RasterMapleLeavesPainter` 死代码；清理 `lib/` 与 `test/` 内的 `.lock` 文件（后续单独任务） |
| 是否应现在提交 | **否**。任务书要求暂停等审核。**本轮未做任何 git 操作。** |
