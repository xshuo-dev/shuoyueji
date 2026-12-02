# 烁悦纪 · Ambient Background 3.0 验收报告

- 日期：2026-11-24
- 工作区：`F:\Between-Us`
- 分支：`ui22/ambient-background-3`
- 恢复锚点：UI 2.1.1 `b9b3010`
- 范围：只改背景美术、动态粒子、场景纵深、背景与内容融合。未重设计 App。

---

## 0. 结论

| 验收项 | 结果 |
| --- | --- |
| 四套独立场景（浅/深独立绘制） | 完成；4 个场景均通过像素差异测试，不再共用一张图加黑蒙层 |
| 首页动态花瓣 | 保留并升级为近/中/远三层；23/23 帧间有真实像素变化 |
| 日历月夜波光与星点 | 保留；23/23 帧间有真实像素变化 |
| 计划笔记枫叶/纸片/光点 | 保留；23/23 帧间有真实像素变化 |
| 我们星空与短时流星 | 保留；修正时钟单位为秒，流星每 24–42 秒短时出现 |
| 关闭动效后静止 | 四页前后两张截图 SHA-256 **完全一致**，变化像素 0.0% |
| Tab 切走/返回 | 两种背景实现均通过暂停与恢复测试 |
| App 后台/回前台 | 通过 |
| 系统减少动态效果 | 通过；优先生效 |
| `flutter analyze` | **No issues found!** |
| `flutter test` | **882 通过 / 1 跳过 / 0 失败** |
| 正式 APK | 未构建；0.8.0 未覆盖 |

---

## 1. 设计规范

### 1.1 统一空间结构

四个场景都由三个静态空间面与独立动态层组成：

1. **远景**：天空、晚霞、月亮、星云或远树线。
2. **中景**：山脊、花海地平线、湖岸、秋日枝干。
3. **近景**：草叶、湖边芦苇、角落枫叶、前景星点。
4. **动态层**：原有花瓣、枫叶、月光水面、星点与流星；不把动态效果栅格化成一张静态图。

静态场景封装为 `AmbientSceneArt`，按 `SceneKind + isDark` 独立绘制。动态场景仍由现有
`AnimationController + CustomPainter + RepaintBoundary` 驱动。新增
`ElapsedSceneAnimation` 把控制器的 0..1 循环相位转换为连续秒，并限制到 30fps。

### 1.2 首页 · Sunset Flower Garden

- 远景：紫灰晚霞 → 玫瑰粉 → 奶油日落三段天空；小太阳与两条半透明云带。
- 中景：两条独立山脊；弯曲的花海地平线，不再是平铺矩形。
- 近景：低饱和花朵、花心与两侧草叶；中心降低对比，避免抢首页信息。
- 花瓣：3 近 + 2 中 + 5 远，共 10 枚；近/中/远下落时间倍率为 1.00 / 1.24 / 1.55。
- 每枚粒子具有独立横向位置、生命周期、摆动频率、旋转、翻转、透明度和风力偏移。
- 新增 24 秒轻微环境光呼吸；没有再加一套重复花瓣。

浅色：薰衣草灰、晚霞粉、奶油白。深色：深蓝、暗紫、暗玫瑰，不是整页黑蒙层。

### 1.3 日历 · Moonlight Lake

- 远景：完整天空、38 个稀疏星点、柔和月晕与月面细节。
- 中景：远岸与近岸两层山脊。
- 近景：湖面横向水纹、断裂的月光倒影、两侧芦苇。
- 动态水面：横向波光、月光呼吸与星点闪烁保留；月光中心统一在 `(0.80, 0.135)`。
- **割裂修复**：取消月历卡后面的全宽不透明横带；月历卡在自己的边距内浮动，月夜在卡片四周保持连续。
- 未配对/无事件状态仍保留完整 96dp 星空带与完整湖面，不用空白页代替场景。

浅色模式使用偏亮的蓝紫夜空；深色模式使用更深的海军蓝与紫色。纸张卡片仍负责文字对比，月夜不直接压在正文下。

### 1.4 计划笔记 · Autumn Forest

- 恢复暖奶油、杏橙、枫糖棕，不用灰底。
- 远景：暖光树线；中景：纸张空地与左侧枝干；近景：角落枫叶。
- 三束低透明阳光穿透，中心保持低干扰。
- 枫叶保留为 2 近 + 1 中 + 1 远，另有 1 张纸片；光点保留。
- 深色使用梅紫棕与暖琥珀光，未在光栅图上叠黑。

### 1.5 我们 · Starlight Universe

- 深蓝与薰衣草紫天空；三团不同色温的星云与一条细银河带。
- 72 个固定星点 + 动态前景/远景星点，亮度、大小与闪烁周期独立。
- 3 颗流星各自拥有 24–42 秒独立周期，只在周期前 5% 出现，单次约 1.2–2.1 秒。
- 修正了此前两处背景时钟不一致：页面动画现在统一使用**秒**，避免把流星周期错误缩短。
- 山峦前景与星云纵深保留；深色更暗，但内容卡与文字仍由深色 token 承载。

---

## 2. 代码变更

| 文件 | 变更 |
| --- | --- |
| `lib/shared/scenes/ambient_scene_art.dart` | 新增四套程序化远/中/近场景及独立深浅色；新增轻环境光画笔 |
| `lib/shared/scenes/scene_elapsed_animation.dart` | 新增连续秒时钟与 30fps 节流，跨 30 秒循环不跳帧 |
| `lib/shared/widgets/dreamy_scene_backdrop.dart` | 首页/日历接入新场景；保留月水/星点/银河动态层；统一时钟与生命周期 |
| `lib/shared/scenes/romantic_scene_background.dart` | 计划/我们接入新场景；移除深色统一黑蒙层；原动态 raster painter 保留 |
| `lib/shared/widgets/ambient_effect.dart` | 新增可选中景粒子层；四页近/中/远配置；缓存粒子列表，生命周期重建不再重复分配 |
| `lib/shared/scenes/raster_scene_animations.dart` | 流星周期改为 24–42 秒、短时 5% 爆发；新增可测试的 `meteorBurstProgress` |
| `lib/features/anniversaries/anniversaries_screen.dart` | 移除月历卡后的全宽遮罩横带，保留卡片边距与可读性 |
| `test/ambient_background3_test.dart` | 新增场景、运动、性能与内存探针 |
| `test/ambient_scene_goldens_test.dart` | 新增 8 个静态场景 golden（4 页 × 浅/深） |
| `test/ambient_effect_test.dart` | 预设契约升级为三层粒子，原有开关/语义/交互测试保留 |
| `test/ui21_lifecycle_test.dart` | 新增两种背景实现的 Tab 暂停/恢复门禁 |
| `tool/ambient3_shots/shots_test.dart` | 新增真实帧截图与四页 24 帧动效序列装置 |
| `tools/ambient3_encode.py` | 帧序列编码 MP4、像素运动验证、前后对比与指标生成 |

未改：`ShuoTokens`、业务逻辑、Supabase、RPC、RLS、配对机制、JKS、`key.properties`。
未执行：`git reset`、`clean`、`force push`，未覆盖用户未提交内容。

---

## 3. 四页截图与前后对比

以下每组均为**左：UI 2.1.1；右：Ambient 3.0**，同一离屏渲染装置、同一 1080×2400 输出与真实中文字体。

### 3.1 首页

| 浅色 | 深色 |
| --- | --- |
| ![首页浅色对比](screenshots/compare/home-light.png) | ![首页深色对比](screenshots/compare/home-dark.png) |

- [动效开启录屏（6 秒）](../videos/home-motion.mp4)
- [动效关闭截图](screenshots/home-motion-off.png) · [1.5 秒后静止复拍](screenshots/home-motion-off-later.png)
- 平均亮度：浅色 216.9 → 217.7；深色 111.2 → 44.9（深色改为独立夜色而非亮色场景）。

### 3.2 日历

| 浅色 | 深色 |
| --- | --- |
| ![日历浅色对比](screenshots/compare/calendar-light.png) | ![日历深色对比](screenshots/compare/calendar-dark.png) |

- [动效开启录屏（6 秒）](../videos/calendar-motion.mp4)
- [动效关闭截图](screenshots/calendar-motion-off.png) · [1.5 秒后静止复拍](screenshots/calendar-motion-off-later.png)
- 平均亮度：浅色 201.2 → 195.3；深色 39.0 → 36.2。

### 3.3 计划笔记

| 浅色 | 深色 |
| --- | --- |
| ![计划浅色对比](screenshots/compare/plans-light.png) | ![计划深色对比](screenshots/compare/plans-dark.png) |

- [动效开启录屏（6 秒）](../videos/plans-motion.mp4)
- [动效关闭截图](screenshots/plans-motion-off.png) · [1.5 秒后静止复拍](screenshots/plans-motion-off-later.png)
- 平均亮度：浅色 229.4 → 224.8；深色 112.2 → 48.2。

### 3.4 我们

| 浅色 | 深色 |
| --- | --- |
| ![我们浅色对比](screenshots/compare/us-light.png) | ![我们深色对比](screenshots/compare/us-dark.png) |

- [动效开启录屏（6 秒）](../videos/us-motion.mp4)
- [动效关闭截图](screenshots/us-motion-off.png) · [1.5 秒后静止复拍](screenshots/us-motion-off-later.png)
- 平均亮度：浅色 208.2 → 162.8；深色 65.6 → 34.4（保留完整星空空间）。

---

## 4. 真实运动验证

验证数据由 `tools/ambient3_encode.py` 逐帧计算，完整结果见 [`verification.json`](verification.json)。
每段视频是 24 张真实 Flutter 帧，以 4fps 编码为 6 秒 MP4；不是静态图平移或后期合成。

| 页面 | 帧数 | 非零变化转场 | 平均变化像素 | 最大变化像素 | 动效关闭两帧 |
| --- | ---: | ---: | ---: | ---: | --- |
| 首页 | 24 | 23/23 | 0.223% | 0.517% | SHA-256 相同，0.0% |
| 日历 | 24 | 23/23 | 0.028% | 0.042% | SHA-256 相同，0.0% |
| 计划笔记 | 24 | 23/23 | 1.154% | 1.344% | SHA-256 相同，0.0% |
| 我们 | 24 | 16/23 | 0.018% | 0.149% | SHA-256 相同，0.0% |

补充门禁：

- 花瓣位置在 0 秒与 1.2 秒之间发生实际位移。
- 月光水面在 0.2 秒与 1.4 秒输出不同像素。
- 枫叶序列 23/23 转场有变化。
- 流星在 0.4 秒与 0.8 秒处于不同进度并输出不同像素；4 秒与 20 秒均处于静默期。
- 我们页部分转场低于像素阈值是流星静默与星点微弱闪烁的结果，并非持续高频流星。

---

## 5. 生命周期与无障碍

| 场景 | 测试 | 结果 |
| --- | --- | --- |
| App 前台 | 背景持续排帧 | PASS |
| App 后台 `paused` | 停表；`resumed` 恢复 | PASS |
| Tab 切走 | Dreamy 与 Romantic 两种实现均停止排帧 | PASS |
| Tab 返回 | 两种实现均恢复 | PASS |
| 全局浪漫花瓣开关关闭 | 不动画、不排帧、四页像素一致 | PASS |
| 系统减少动态效果 | 系统设置优先，背景静止 | PASS |
| 手势与读屏 | 背景 `IgnorePointer`、不新增语义 | PASS（既有 27 项 ambient 测试） |

---

## 6. 性能数据

### 6.1 绘制成本

数据来自 `test/ambient_background3_test.dart`，411×914dp 视口，120 次动态画笔调用。
动态画笔耗时包含 Canvas 指令生成，不包含 Android 设备 GPU 呈现。

| 动态层 | 平均耗时 |
| --- | ---: |
| 玫瑰花瓣 | 0.249 ms/frame |
| 月夜水面 | 0.085 ms/frame |
| 枫叶 | 0.091 ms/frame |
| 星河与流星 | 0.102 ms/frame |
| 环境光 | 0.006 ms/frame |

静态场景带 PNG 编码的离屏测量：首页 25.20ms、日历 23.74ms、计划 29.45ms、我们 54.48ms。
它们只在布局/主题变化时绘制并被 `RepaintBoundary` 缓存，**不会每帧支付该成本**。
动态层 30fps 节流；没有引入任何动画依赖。

### 6.2 内存

连续 500 帧星河绘制：

```text
RSS before 140.4 MiB → after 138.4 MiB，delta −2.00 MiB
```

粒子集合只在配置或视口变化时重建；帧内不重新生成粒子。图片与粒子 sprite 继续复用缓存。

### 6.3 CPU / GPU 说明

以上为真实测试进程中的 CPU/软件栅格与 RSS 数据。由于本机模拟器会话不稳定且登录态丢失，
本轮没有取得有效的 Android `dumpsys gfxinfo/meminfo` 真机 GPU 数据，**不把离屏数据冒充真机 GPU 数据**。
应用生命周期、真实帧变化与静止验证均由 Flutter 渲染帧和测试门禁提供。

---

## 7. 测试记录

```text
flutter analyze
No issues found!

flutter test
00:37 +882 ~1: All tests passed!
```

专项：

- `test/ambient_background3_test.dart`：8/8，通过。
- `test/ambient_scene_goldens_test.dart`：8/8，通过。
- `test/ambient_effect_test.dart`：三层预设及生命周期全部通过。
- `test/ui21_lifecycle_test.dart`：6/6，通过。
- `test/ambient_goldens_test.dart`：4/4，通过（中景粒子属于有意变更，已重建基线）。

日志：

- [`flutter-test.log`](flutter-test.log)
- [`ambient-tests.log`](ambient-tests.log)

---

## 8. 交付物索引

- 四页浅/深截图：`screenshots/{home,calendar,plans,us}-{light,dark}.png`
- 四页动效关闭与静止复拍：`screenshots/*-motion-off{,-later}.png`
- UI 2.1.1 同装置基线：`screenshots/before-2.1.1/`
- 前后对比：`screenshots/compare/`
- 原始运动帧：`screenshots/frames/<page>/`（每页 24 张）
- 四段录屏：`videos/{home,calendar,plans,us}-motion.mp4`
- 运动与亮度数据：`verification.json`
- 渲染装置：`tool/ambient3_shots/shots_test.dart`
- 编码与验证脚本：`tools/ambient3_encode.py`

---

## 9. 已知限制与后续人工验收点

1. 本会话模型无图像输入能力，不能代替人眼做审美判断；已提供完整浅/深对比、真实帧和 MP4，
   请重点看：深色首页是否过暗、浅色我们页的星云占比、日历月卡周围湖面的连续感。
2. 真实配对数据仍依赖 Supabase；证据使用真实 AppShell 的已认证测试状态，不代表生产数据截图。
3. 本轮没有有效 Android 真机 GPU 计数；如后续恢复稳定设备，可再补 `dumpsys gfxinfo` 与真机录屏。
4. 浅色我们页保持星空产品设定，没有改成奶油白整页；如果你希望浅色也变成纸面星空，需要另做亮度档，
   而不是简单加白蒙层。

到此停止，不构建正式 APK，不进行生产发布，等待人工视觉验收。
