# UI 2.3 动效体系（MOTION_SYSTEM）

> 本文是「烁悦纪 Between-Us」动效的唯一规范。新增动画必须复用本文的决策点与帧预算，
> 不得自建 Ticker、不得复制减少动效判断。

---

## 1. 一句话结论

动效从「每个页面各自决定怎么动、动多快」收敛为 **一个决策点 + 一个帧预算 + 两个适配器**：
画面在 30fps 采样、在 60/90/120Hz 设备上少重绘一半到四分之三，而**视觉结果不变**
（12 张场景 golden 字节级一致）；四条停绘通道全部走同一套判断。

---

## 2. 架构

### 2.1 唯一决策点：`shuoReduceMotion`

`lib/shared/design/shuo_motion.dart`

```dart
bool shuoReduceMotion(BuildContext context) {
  if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) return true;
  return SchedulerBinding.instance.platformDispatcher
      .accessibilityFeatures.disableAnimations;
}

Duration shuoMotionDuration(BuildContext context, Duration duration) =>
    shuoReduceMotion(context) ? Duration.zero : duration;
```

**两个来源任一为真即视为「要减少动效」**：合成 MediaQuery 未必携带平台标志，
所以平台标志必须单独查；而明确要求减动的 MediaQuery 也必须生效。这是**场景层**
（背景、粒子层、页面转场）的唯一判断入口。

**控件级小件（加载图标、指示符）例外**：那里以最近的 MediaQuery 为准，直接读
`MediaQuery.disableAnimations`。原因是控件级分支需要两条都能被测到——若走
`shuoReduceMotion`，测试环境（平台 fake 标志恒为 true）会让「非减动效」分支永远测不到。
因此 `journal_state_view.dart:227/288` 与 `anniversaries_screen.dart:2199` 保留直接读
MediaQuery，并在代码注释中写明理由。

> 实测结论：`test/flutter_test_config.dart:12` 全局把 `accessibilityFeaturesTestValue` 设为
> `FakeAccessibilityFeatures(disableAnimations: true)`，因此测试里 `FakeAccessibilityFeatures` 的
> 平台标志恒为 true —— 这也正是场景在测试中不会持续重绘、`pumpAndSettle` 能收敛的原因；
> 需要观察动画的用例（`petal_drift_test.dart:173`、`romantic_scene_test.dart:136`、
> `ui21_lifecycle_test.dart:35`）显式改回 `const FakeAccessibilityFeatures()`。

### 2.2 唯一帧预算：`SceneFrameGate`

`lib/shared/scenes/scene_elapsed_animation.dart:12`

```dart
class SceneFrameGate {
  SceneFrameGate({this.maxFps = 30}) : _step = 1 / maxFps;
  bool accrue(double seconds) {
    _accrued += seconds;
    if (_accrued < _step) return false;
    _accrued -= _step;
    if (_accrued > _step * 4) _accrued = 0; // 卡顿后不补帧
    return true;
  }
  void reset() => _accrued = 0;
}
```

设计要点：

| 决策 | 原因 |
| --- | --- |
| 用**动画时间**累积，不用 `Stopwatch` | widget test 假时钟下 Stopwatch 不前进，会让 golden / 帧序列测试失效 |
| 超出 `4 × step` 直接清零 | 隐藏 Tab、断点暂停、后台恢复后不得一次性释放积压帧 |
| `reset()` 单独暴露 | `Ticker.start()` 会把 elapsed 归零，此时积压必须同时清零 |

### 2.3 两个适配器

| 适配器 | 用途 | 值语义 |
| --- | --- | --- |
| `ElapsedSceneAnimation(source, {maxFps = 30, cycleSeconds})` | 场景 painter 需要**物理秒**（下落速度、闪烁周期、粒子寿命） | 单调递增秒数，节流通知 |
| `FpsCappedAnimation(source, {maxFps = 30, cycleSeconds})` | painter 直接读原始 0..1 相位 | 原样转发相位值，节流通知 |

`cycleSeconds` 是显式参数：控制器 `duration` 与场景速度不再隐式耦合
（旧实现里 `_elapsed += delta * 30;` 把 `Duration(seconds: 30)` 写死，改 duration 会静默改变全场景速度）。

### 2.4 接入点

| 位置 | 用法 |
| --- | --- |
| `lib/shared/scenes/romantic_scene_background.dart:54` | `ElapsedSceneAnimation(_controller, maxFps: 30, cycleSeconds: 30)` |
| `lib/shared/widgets/dreamy_scene_backdrop.dart:39` | `ElapsedSceneAnimation`（环境画、月水画） |
| `lib/shared/widgets/dreamy_scene_backdrop.dart:46` | `FpsCappedAnimation _phase`（星尘、银河） |
| `lib/shared/widgets/ambient_effect.dart:581` | `SceneFrameGate _frameGate`（自建 Ticker 的花瓣层） |

---

## 3. 四条停绘通道

| 通道 | 判定 | 落点 |
| --- | --- | --- |
| 用户主动关闭动效 | `AppController.petalAnimationEnabled`（持久化） | `home_screen.dart:933/939`、`timeline_screen.dart:980`、`anniversaries_screen.dart:1054/1071/1163`、`settings_screen.dart:360` |
| 系统减少动态效果 | `shuoReduceMotion(context)` | `ambient_effect.dart:605`、`romantic_scene_background.dart:97`、`dreamy_scene_backdrop.dart:53`、`soft_light_wash.dart:87` |
| App 进入后台 | `WidgetsBindingObserver.didChangeAppLifecycleState` → `_appActive` | `ambient_effect.dart:632`、`romantic_scene_background.dart:89`、`dreamy_scene_backdrop.dart:89` |
| Tab 页面不可见 | `TickerMode.valuesOf(context).enabled`（`AppShell` 用 `IndexedStack` + `TickerMode` 包裹每个 Tab，`app_shell.dart:226-239`） | `ambient_effect.dart:611`、`dreamy_scene_backdrop.dart:59` |

四条通道是**与**关系：任一为假即停绘。停绘是停 ticker，不是把 opacity 设 0。

---

## 4. 花瓣：三层景深

`lib/shared/widgets/ambient_effect.dart:353-421`（`_makeParticle`）

| 参数 | near | mid | far | 说明 |
| --- | --- | --- | --- | --- |
| `depth` | 1.0 | 0.55 | 0.25 | 景深系数，参与视差 |
| `fall`（穿越屏幕秒数） | `base × 1.00` | `base × 1.24` | `base × 1.55` | 远处更慢 |
| `sway`（横向摆幅） | `base × 1.00` | `base × 0.80` | `base × 0.62` | 远处摆幅收窄 |
| `flipCycles` | 0.4–1.3 | 0.28 | 0.15 | 翻转频次分层，近处最"活" |
| `flutterAmplitude` | 0.6–1.8 | 0 | 0 | 抖动只在近层 |
| 落影 | 有（`MaskFilter.blur(normal, 0.06)`，偏移 0.02/0.05） | 无 | 无 | 近层才有投影 |
| `arcAmplitude` | `(16 + edgeFactor × 46) × ±1` | 同 | 同 | 靠边生成的花瓣绕边弧行，中间更直 |
| `windDrift` | `(rand − 0.35) × 26` | 同 | 同 | 全局风漂移 |
| `swayCycles` | 0.7–1.6 | 同 | 同 | 每片独立周期，避免整齐划一 |

点缀层（heart / glow）：`fall × 1.4`、`sway 6–18`、`depth 0.6`、`flipCycles 0.1`，
heart 额外 `flutterAmplitude 1.2`，glow 走双层径向渐变（`_drawGlow`）。

**不重复机械循环**：`phase`、`swayCycles`、`spinTurns`、`tilt`、`arcAmplitude`、`windDrift`
全部按粒子独立随机（`math.Random` 固定种子，保证跨帧稳定）。

---

## 5. 枫叶与其它形态

`lib/shared/widgets/ambient_effect.dart` 的 `_pathFor(type)` 为每种形态手写独立贝塞尔轮廓：

- `rosePetal`：一个宽肩、一个收边、一个软尖，22dp 下仍读得出是花瓣。
- `cherryPetal` / `leaf` / `heart` / `glow`：各自独立轮廓与高光路径（`_highlightFor`）。
- 形态分布由 `AmbientEffectConfig.nearType / midType / farType / accentType` 决定，
  不同 Tab 的配置不同（首页玫瑰、日历薄瓣、计划笔记枫叶、我们星河）。

旋转、倾角、摆动都不共用参数，因此同一屏上没有两片轨迹相同的叶子。

---

## 6. 流星（我们 · 星河赴约）

`lib/shared/scenes/raster_scene_animations.dart`

- **随机出现**：每颗流星有独立 `period`（24–42s）与 `phase`；`meteorBurstProgress()` 只在
  周期前 `burst = 0.05` 内返回 0..1 进度，且进度 `<= 0.02` 或 `>= 0.98` 返回 `null`
  ——出现与消失都是渐变，不是突然开关。
- **拖尾**：头部到尾部用二次贝塞尔（`control = head + tailDir × tailLength × 0.48`），
  三段渐变 `[0.95, 0.34, 0.0] × alpha`，`strokeCap.round`，长度随进度 `0.7 + progress × 0.9` 拉长。
- **发光**：双层圆 —— 实心头部（grand 4.0 / 普通 2.4）＋ 半径光晕（grand 12.0 / 普通 6.5，alpha 0.10）。
- **十字 glint**：grand 流星且 `fade > 0.55` 时画一横一竖，长度 `7.0 × fade`。
- 数量：`_meteors = List.generate(3, ...)`，三颗错相，避免齐发。

---

## 7. 页面 / 卡片 / 点击 / 弹窗

| 交互 | 实现 | 减少动效 |
| --- | --- | --- |
| Tab 切换 | `_TabTransition`（`app_shell.dart:232`，淡入 + 轻微位移） | `reduceMotion` 时直接显示终态 |
| 列表入场 | `_StaggeredRiseIn`（`timeline_screen.dart:1844`），`Interval(delayFraction, 1.0, curve: curveEntrance)` 实现每项 40ms 错峰 | `staggerMs = 0`、duration 归零 |
| 点击反馈 | `ShuoPressable`（缩放/透明度按压态），替代 Material ink ripple | 无位移类反馈时保留静态高亮 |
| 弹窗/底部面板 | `showShuoBottomSheet` / `Dialog` 过渡 | `shuoMotionDuration` 收敛为零 |

`_StaggeredRiseIn` 的约束：`initState` 内**只**创建 `AnimationController`，
读 token / 计算错峰必须在 `didChangeDependencies`（在 `initState` 里读 `Theme.of` 会触发
`dependOnInheritedWidgetOfExactType ... before initState completed` 断言）。

---

## 8. 本轮修掉的三个真实缺陷

| # | 缺陷 | 影响 | 修法 |
| --- | --- | --- | --- |
| 1 | `dreamy_scene_backdrop.dart` 的星尘与银河用**裸 controller**（其它层已用节流值） | moonLake / starryNight 场景按屏幕刷新率重绘 | 新增 `FpsCappedAnimation _phase`，两层改接 `_phase` |
| 2 | `AmbientEffectOverlay` 自建 `Ticker` **无 FPS 上限** | 120Hz 设备上每秒 120 次重绘（含 MaskFilter 模糊与渐变） | 接入 `SceneFrameGate(maxFps: 30)` |
| 3 | `ElapsedSceneAnimation` 硬编码 `delta * 30` | 改 `duration` 会静默改变全场景速度 | 改显式 `cycleSeconds` 参数 |

`app_shell.dart:224` 的转场判断也接入 `shuoReduceMotion`，与场景层同源。
控件级两处（`anniversaries_screen.dart:2199`、`journal_state_view.dart:227/288`）
按 §2.1 的例外规则保留 MediaQuery 直读，避免测试无法覆盖非减动效分支。

---

## 9. 性能与等价性证据

- **golden 字节级不变**：`test/ambient_goldens_test.dart`（4 张）、
  `test/ambient_background3_test.dart` / `test/ambient_scene_goldens_test.dart` /
  `test/scene_goldens_test.dart`（8 张）在节流改动后全部通过，`0.00%` 像素差。
- **试过并回退的优化**：把逐帧 `Paint` / 渐变 shader / `MaskFilter` 全部按粒子缓存 →
  出现 `ambient_home 0.57%` / `ambient_us 0.37%` / `ambient_notes 0.10%` /
  `ambient_calendar 0.05%` 像素漂移（差异落在花瓣本体）。保留纯节流时 golden 全过，
  证明漂移由 paint 对象重构引入，已回退。
- **保留的保守优化**：只缓存 **shader** 与 **glow Paint**（draw 序列完全不变），
  golden 仍为 0.00%，同时消除每帧的 `LinearGradient.createShader` 分配。
  缓存按粒子 identity 挂在 painter 实例上，painter 重建即随 GC 释放，不会无限增长。
- **新增回归测试** `test/scene_frame_gate_test.dart`（7 项）：30fps 放行节奏、
  120Hz 源被压到 30、长卡顿不补帧、`reset()` 语义、`ElapsedSceneAnimation` 单调秒、
  两个适配器的通知频率上界（≤31 次/秒）。

---

## 10. 禁令

1. 不得在 widget 内直接 `createTicker`；动画一律走 `AnimationController` + 上述适配器。
2. 不得复制减少动效判断，必须调 `shuoReduceMotion` / `shuoMotionDuration`。
3. 不得在 `initState` 里读 `Theme.of` / `ShuoTokens.of`。
4. 不得让 `cycleSeconds` 与控制器 `duration` 隐式耦合——两者都要显式写出。
5. 改动画参数后必须重跑 `test/ambient_goldens_test.dart` 等 golden 套件；
   像素差不为 0 就先确认是预期变更并重新生成基准，不得放任漂移。
