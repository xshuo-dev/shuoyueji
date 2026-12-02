# V016-E2｜四主页面差异化浪漫氛围动效 · 交付记录（2026-10-24）

> 版本归属：**v0.1.6**，不单独升版。本记录只描述**已实际执行**的验证；未执行项一律标 `NOT TESTED` 或 `BLOCKED`。
> 基线提交：`15c5a7e`（V016-C 轮播）、`38fa958`（V016-B 证据），本轮**未改写、未回退**这两个提交。

## 一、不变项确认

- 视觉风格、四页布局、诗意文案、圆角卡片、首页 Hero / 轮播 / 重叠天数卡均未改动；未新增第五个 Tab。
- `assets/icon_final_locked.png` 未触碰。
- 无新增第三方依赖、无新增后端接口、无新增 Supabase 表/Storage/数据库字段。
- 动效纯前端：零网络请求、不访问相册与位置。
- V016-C 轮播业务逻辑（5 秒自动、滑动后暂停 10 秒）未改动；`cover_carousel_test.dart`、`home_cover_*` 全部用例保持通过。

## 二、统一组件与四页预设

共享组件：`lib/shared/widgets/ambient_effect.dart`
（`AmbientEffectConfig` / `AmbientPreset` / `AmbientEffectOverlay`）。
四个 Tab 共用**一个 ticker + 一个 CustomPainter + 一个 RepaintBoundary + IgnorePointer**，差异只在配置。
`lib/shared/widgets/petal_drift.dart` 保留为首页入口的门面（facade），旧 API 与旧测试全部兼容。

| 页面 | 主元素 / 辅助元素 | 同屏数量（393×852） | 尺寸 / 不透明度 | 下落周期 | 层级与停止条件 |
|---|---|---|---|---|---|
| 首页 | rosePetal | 9 | 8–16dp / 25–50% | 10–18s | 原有位置不变；开关关闭即停 |
| 我们 | rosePetal + heart(≤2) | 4 + 0–2 | 7–14dp / 20–45% | 12–20s | 覆盖在内容之上但 IgnorePointer |
| 计划笔记 | thinPetal（纸屑感） | 4 | 5–11dp / 18–35% | 12–20s | 只走上半屏（travelFraction 0.5）；编辑器打开即停 |
| 日历 | tinyPetal + glow(≤2) | 3 + 0–2 | 4–9dp / 15–30% | 16–24s | 画在月历网格**之后**（背景层）；1.3× 字体或 <360dp 宽直接关闭 |

存在感排序（按 `Σ size²×opacity` 视觉权重实测）：首页 > 我们 > 计划笔记 > 日历，见
`test/ambient_effect_test.dart` 的 `presence falls off home > us > notes > calendar`。

生命周期规则（`shouldAnimateAmbient`）：系统减少动态 > 应用开关 > Tab 可见性（`TickerMode`）。
`AppShell` 的 `IndexedStack + TickerMode` 保证不可见 Tab 的 ticker 自动停止；`dispose` 释放 ticker。
全局开关仍为设置页「浪漫花瓣动效」，跨启动持久化（`petal_animation_enabled`）。

## 三、修改文件清单

| 文件 | 变更 |
|---|---|
| `lib/shared/widgets/ambient_effect.dart` | 新增：统一动效组件与四页预设 |
| `lib/shared/widgets/petal_drift.dart` | 重写为首页预设的门面，保留旧 API |
| `lib/features/anniversaries/anniversaries_screen.dart` | 日历页接入 calendar 预设（背景层）+ 小屏/大字体关闭 |
| `lib/features/timeline/timeline_screen.dart` | 计划笔记接入 notes 预设 + 编辑器期间暂停（`_editorOpen`） |
| `lib/features/settings/settings_screen.dart` | 「我们」页接入 us 预设 |
| `test/ambient_effect_test.dart` | 新增：AMB-01/02/03/05/06/07/08/09 共 29 例 |
| `test/ambient_goldens_test.dart` | 新增：四张 golden 基线 |
| `test/goldens/ambient_*.png` | 新增：四页粒子层基线图 |
| `test/oc_timeline_screen_test.dart` | 修复测试 harness 覆盖 MediaQuery 导致丢 reduced-motion 标志 |
| `docs/agent_handoff/v016e_evidence/*.png` | 新增：四页基线副本（证据） |

## 四、AMB 验收矩阵

| ID | 内容 | 状态 | 证据 |
|---|---|---|---|
| AMB-01 | 四 Tab 共享组件、配置不同、强度排序与色板一致 | PASS | `ambient_effect_test.dart` preset 组 8 例 |
| AMB-02 | 按钮/滑动/滚动/长按有效，花瓣不拦截手势 | PASS | `the layer never intercepts input`、`a carousel underneath still swipes` |
| AMB-03 | 轮播 5s 自动与滑动后 10s 暂停不受影响 | PASS | 既有 `cover_carousel_test.dart` 全过 + 手势穿透用例 |
| AMB-04 | 封面离开/返回/重启保持，V016-C 用例不回归 | PASS | `cover_album_*`、`home_cover_*` 全过（472→476 全绿） |
| AMB-05 | 日历标记不被遮挡；字体放大与小屏不溢出 | PASS | 层级断言（overlay 在 RefreshIndicator 之前）+ 1.3×/320dp 关闭用例 |
| AMB-06 | 列表可滑动；编辑/键盘期间粒子停止 | PASS | `notes hides the drift while the editor is open`（含 mutation 反证） |
| AMB-07 | 「我们」卡片可点、爱心比例合理、无 Semantics 干扰 | PASS | us 预设用例 + 无语义节点断言 |
| AMB-08 | 设置关闭四页全停、重启保持、可恢复 | PASS | `one switch stops all four tabs`、`the switch survives a restart` |
| AMB-09 | 减少动态/后台/不可见 Tab 正确停止并释放 | PASS | lifecycle 组 4 例（含 unmount 释放） |
| AMB-10 | analyze + test + preset/生命周期/golden 回归 | PASS | 见第五节 |
| AMB-11 | 四 Tab 真机截图、10–20s 视频、FrameTiming 对照 | NOT TESTED | 需设备授权；本轮仅有 Widget/Golden 基线 |
| AMB-12 | 双模拟器安装验收 | NOT TESTED | 安装授权此前被拒，未重复执行 |

## 五、静态与自动化测试结果（2026-10-24，Windows 本机）

- `flutter analyze`：**No issues found**。
- `flutter test -j 1`：**476 PASS / 3 SKIP / 0 FAIL**（含新增 29 例 AMB 用例与 4 例 golden；3 个 SKIP 为既有用例）。
- Mutation 反证：临时移除 `_editorOpen` 闸门后 AMB-06 用例失败，恢复后通过，证明用例非空转。
- Golden 基线：`flutter test --update-goldens test/ambient_goldens_test.dart` 生成后，比较模式复跑通过。
  基线为**粒子层 Widget/Golden 基线**（无文字、无字体依赖、时钟固定为 0），不是真机截图。

## 六、性能设计记录（未做真机帧率测量）

- 每页仅 1 个 ticker、1 个 CustomPainter、1 个 RepaintBoundary；粒子为纯路径绘制，无逐帧整页 rebuild。
- 粒子总数上限：首页 9、我们 6、笔记 4、日历 5（含辅助元素）。
- 不可见 Tab（`TickerMode` 关闭）、设置关闭、系统减少动态、页面 dispose 时 ticker 均停止。
- 真机/模拟器帧率与 `FrameTiming` 对照：**NOT TESTED**（需设备授权）。

## 七、待授权 / 待办（不擅自执行）

1. 双模拟器安装与 C-01～C-09、AMB-11/AMB-12 实测：`NOT TESTED`，等待新的明确授权。
2. Supabase 东京云端迁移 `20261024120000_couple_cover_album.sql`：`BLOCKED`，等待变更清单审批。
3. 真机双机联机：`NOT TESTED`。
