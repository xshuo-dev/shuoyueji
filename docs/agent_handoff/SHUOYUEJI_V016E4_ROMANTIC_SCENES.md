# 烁悦纪 V016-E4 · 四境浪漫沉浸式背景系统 · 交付说明

> 分支 `master` ｜ 基线 HEAD `cd58a40` → 本轮实现 `7bb839a…284d287`
> 状态：四页实现 **PASS（技术）**、视觉验收 **VISUAL PENDING**、真机性能 **OPEN**、生产/发布 **BLOCKED**
> 本文不包含任何密钥、账号口令或生产连接信息。

## 1. 交付范围

| 页面 | 场景 | 内容 |
|---|---|---|
| 首页 | 【玫瑰花庭】 | 奶油/香槟底、双角玫瑰棚架（花苞簇、卷须、叶扇、落地花瓣）、12 片三形状花瓣缓慢飘落/摇摆/翻面 |
| 日历 | 【月照湖心】 | 天空带、带纹理与多层月晕的月亮、斜向月光、湖面/岸线/波纹/月光倒影、远岸芦苇与薄雾 |
| 计划笔记 | 【秋枫手札】 | 左侧枝干与掌状枫叶树冠（3 级距叶簇、末梢枝、纸纤维暖光）、6 片枫叶飘落，编辑时暂停 |
| 我们 | 【星河赴约】 | 顶部 30–40% 星河带、三层星云、暗尘埃带、星团与稀疏星芒、每 27s 偶发流星，顶部奶油纱保证标题可读 |

品牌奶油/玫瑰色、图标、应用名、四 Tab、全部业务与数据均未改动；未执行生产写入、未出正式 APK。

## 2. 架构

```
lib/shared/scenes/
  scene_kind.dart            SceneKind（四场景） + ScenePalette（品牌/场景色）
  scene_config.dart          SceneConfig：heroRegion / hasDarkTop / animatedBand
  romantic_scene_background.dart
                             RomanticSceneBackground：静态缓存层 + 动态层 + 可读性纱
  scene_static_painters.dart 四套静态绘制（含玫瑰棚架、月湖、枫树、星河基础）
  scene_animated_painters.dart
                             SceneSpriteCache（花瓣/枫叶精灵）+ 四套动态绘制
  art/scene_accent.dart      SceneAccent 接口
  art/rose_moon_accents.dart 玫瑰/月湖细节 accent（子代理 rose-moon 交付）
  art/maple_galaxy_accents.dart 秋枫/星河细节 accent（子代理 maple-galaxy 交付）
integration_test/e4_scene_perf_test.dart   真实帧耗时探针（build/raster）
test/scene_goldens_test.dart               四场景明/暗静态 golden
test/romantic_scene_test.dart              场景契约、TickerMode、开关、层数断言
```

- **单 Ticker**：每个场景一个 30s `AnimationController`，经 `_ThrottledSceneAnimation` 限帧 30fps、累计时间避免循环接缝；`TickerMode` 在非当前 Tab 自动静音。
- **生命周期**：全局动效开关、系统 reduce-motion、App 前后台、笔记编辑均会冻结；回前台重挂载动态层。
- **静态优先**：静态场景 + accent 在 `RepaintBoundary` 内一次性缓存，`shouldRepaint` 仅随亮度变化；动态层按 `SceneConfig.animatedBand` 只占可见条带（月湖下部 42%、星河顶部 46%）。
- **可读性**：场景层 `IgnorePointer` + `ExcludeSemantics`；副标题使用 `AppTheme.subtitleInk #5A4C4F`，四页实测对比度 5.47–7.43:1；顶部奶油径向纱只覆盖标题区，保留右侧月亮/星河。
- **性能降级**：30fps 上限、精灵缓存、条带化动态层、0.70 渲染缩放（软绘画无损、减少填充）。

## 3. 质量门禁（本轮实测）

- `flutter analyze`：No issues found
- `flutter test -j 1`：**610 PASS / 0 SKIP / 0 FAIL**
- 静态 golden：四场景 × 明/暗 = 8 张
- 设备：两台模拟器（1080×2400 @420dpi）均装最新 debug，数据/登录态保留，可四页切换

## 4. 性能实测（Profile + integration_test）

| 页面 | p50 | p95 | raster p95 |
|---|---|---|---|
| 首页 | 40.1ms | 74.9ms | 42.1ms |
| 日历 | 28.1ms | 54.9ms | 35.0ms |
| 笔记 | 34.8ms | 56.8ms | 36.0ms |
| 我们 | 36.3ms | 70.5ms | 41.4ms |

模拟器为 **NVIDIA 主机 GPU 的 GLES 翻译层**（非软件渲染），仍不能稳定 30fps；动态层条带化后日历/星河略降，但 **真机（硬件 GPU）验证仍 OPEN**。静态/暂停状态零重绘。

## 5. 审查结论（VisualQA）

- P0：0
- P1：7 → 已闭环 5（副标题对比度、深色星河、日历湖面遮挡、回前台恢复、30s 接缝），并发测试弱化已恢复
- 未闭环：P1-6 真机性能（OPEN）；P1-7“我们”页浅色标题/深色状态栏（需 AppShell 级场景，等用户决定）
- 报告：`docs/agent_handoff/v016e4_visual_qa.md`

## 6. 用户验收清单

1. 两台模拟器切换四个 Tab：确认可辨的花庭/月亮湖/枫树/星河，且不抢内容；
2. 打开“设置 → 浪漫花瓣动效”开关，确认四页动画立即停止/恢复；
3. 打开计划笔记编辑器，确认枫叶暂停；
4. 切换深色模式，确认四页与文字可读；
5. 观察 30s 以上，确认无跳变；
6. 决定“我们”页是否改为 spec-D 的浅色标题 + 深色状态栏。

未获明确视觉确认前，本文状态保持 **VISUAL PENDING**。
