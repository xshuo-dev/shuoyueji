# 烁悦纪 Between-Us · UI 2.2 全面质量升级报告

- 日期：2026-11-25
- 项目：`F:\Between-Us`
- 分支：`ui22/premium-quality-upgrade`
- 基线：UI 2.1.1 `b9b3010`，并包含 Ambient Background 3.0 `227a036`
- 目标：精品情侣生活应用 · 梦幻浪漫 · 高级质感 · 细腻动效
- 本阶段未构建正式 APK，未修改生产后端或签名配置

---

## 1. 结果总览

| 分类 | 结果 |
| --- | --- |
| 四个主页面升级 | **已完成** |
| Design Tokens / 公共组件 | **已完成** |
| 花瓣、枫叶、流星及 Tab 动效 | **已完成并保留升级** |
| `flutter analyze` | **No issues found!** |
| `flutter test` | **885 通过 / 1 跳过 / 0 失败** |
| 四页浅色/深色完整截图 | **已生成，共 8 张** |
| 1.3x / 1.5x 字体截图 | **已生成，共 8 张** |
| 360dp 窄屏截图 | **已生成，共 4 张** |
| 动画性能与生命周期 | **14 项专项测试通过，含内存/性能数据** |
| 正式 Release APK | **未构建（当前阶段不做生产发布）** |

---

## 2. 基线与规范审计

1. 从 `ui22/ambient-background-3` 建立独立分支 `ui22/premium-quality-upgrade`，`b9b3010` 是其祖先提交。
2. 保留了 UI 2.1.1 与 Ambient 3.0 的全部代码、截图、测试和恢复锚点。
3. 阅读了 `docs/architecture/ARCHITECTURE.md`、`lib/shared/design/shuo_tokens.dart`、
   `lib/app/app_theme.dart`、公共组件和四页业务结构。
4. 仓库内没有找到名为 **Huashu Design 3.4** 的正式规范文件，Web 检索通道也不可用。
   因此本阶段**没有声称套用该版本规范**，而是使用仓库实际存在的 Shuo Design Tokens 与架构约束。
5. 未修改 Supabase、Migration、API、用户数据模型、配对机制、JKS、`key.properties` 或既有 APK。

---

## 3. Design Tokens 与组件升级

### 3.1 Token 派生角色

在 `lib/shared/design/shuo_tokens.dart` 中增加派生角色，不另起一套颜色系统：

- `durationPage`：240ms
- `durationDialog`：280ms
- `curveEmphasized`：`easeOutQuart`
- `shadowFloating`：单层柔和浮动阴影
- `cardSheen`：低透明玫瑰纸面光泽
- `numericHero`：纪念日大数字
- `bodyEmphasis`、`interactiveLabel`：交互文字层级

品牌奶油白、玫瑰粉、薰衣草紫、暖棕保持原值。

### 3.2 新组件 `ShuoInteractiveCard`

文件：`lib/shared/design/shuo_interactive_card.dart`

- 不透明纸面，不用大面积玻璃拟态。
- 发丝描边、单层阴影、克制的左侧玫瑰 accent。
- 最小 48dp 点击区域，使用 `ShuoPressable` 的缩放/下沉反馈，无默认 Material 水波纹。
- 支持语义标签、选中态、只读态与禁用态。
- 组件测试验证 48dp 与点击回调。

---

## 4. 四个主页面升级

### 4.1 首页

- 主图卡片高度 176 → 184，增强首屏主视觉比例。
- 四个快捷入口改用 `ShuoInteractiveCard`：76dp 高、图标 30dp、文字 11dp，统一阴影和点击反馈。
- 情侣签名从 9dp 小字改为独立的纸张胶囊：11.5dp、发丝描边、轻阴影，真实姓名数据不变。
- 邀请搭档按钮改为品牌 Pressable，保留 `home-hero-invite` 测试 key。
- 纪念日倒数字号 28 → 32；辅助文字从 9–10.5dp 提升至 10.5–11.5dp。
- “查看全部”使用 36dp 最小点击区和 11.5dp 字号。
- 修复了快捷入口父/子 widget 共用同一 key 导致的测试重复节点问题，原导航回调全部回归通过。

### 4.2 日历

- 日期格改用 `ShuoPressable`，整格可点，选中态为 30dp 玫瑰圆角块。
- 保留 30dp 高度，避免 50dp 日格出现 1px 溢出。
- 事件心形标记 6.5 → 8，周期条 9×2.5 → 10×3，提高辨识度。
- 非本月日期改用更浅的暖灰，选中/今天/非本月层级更清晰。
- 详情标题改为 16.5dp 衬线；删除按钮命中区 30 → 40dp。
- 月夜场景与月历卡沿用 Ambient 3.0 的完整背景，未用静态图替代动态湖面。

### 4.3 计划笔记

- 计划卡从半透明改为不透明纸张与统一阴影。
- 完成状态新增 40/44dp 的可点击状态按钮，保留原“完成/重开”业务动作。
- 完成项：标题删除线 + 薄荷绿状态徽章；未完成项保留原玫瑰色层级。
- 枫叶 sprite 增加 **3 种独立叶形**，保留原有 20 枚远近枫叶、纸片与光点。

### 4.4 我们

- 页面卡片改为不透明纸面，去掉灰蒙玻璃感。
- 关系 Hero 增加低透明玫瑰渐变，保留双方真实姓名与关系数据。
- 相伴天数与开始日期放入独立 inset 区，强化情感信息层级。
- 双方头像改用 64×64 `ShuoPressable`，共同记忆/空间入口使用 ≥48dp 点击区。
- 星空、星点闪烁与短时流星全部保留。

---

## 5. 动效升级

### 5.1 页面过渡

`lib/app/app_shell.dart` 新增 `_TabTransition`：

- 220ms 淡入淡出 + 1.2% 纵向轻位移。
- 继续使用 `IndexedStack`，不替换路由、不销毁业务状态。
- 系统“减少动态效果”开启时过渡时长为 0。
- 不引入新动画依赖。

### 5.2 花瓣与枫叶

- Ambient 3.0 的近/中/远花瓣、独立生命周期和 30fps 节流全部保留。
- 枫叶在原有 4 种色调基础上新增 3 种叶形，缓存键包含 `shape + tint`，不重复创建图片资源。
- 组件测试验证三种 sprite 像素数据确实不同。

### 5.3 流星与湖面

- 流星保留 24–42 秒独立周期和短时拖尾淡出。
- 月夜波光、月光倒影与星点闪烁继续使用原有 `CustomPainter`。
- 后台暂停、Tab 隐藏暂停、系统减少动态效果、全局动效开关均保留。

---

## 6. 自动化与性能验收

### 6.1 静态检查与完整回归

```text
flutter analyze
No issues found!

flutter test
00:46 +885 ~1: All tests passed!
```

日志：

- [`flutter-analyze.log`](flutter-analyze.log)
- [`flutter-test.log`](flutter-test.log)

新增 `test/ui22_quality_test.dart`：3/3，通过。
既有尺寸门禁继续覆盖 360 / 393 / 412dp × 1.0 / 1.3 字号与四页切换。

### 6.2 动画性能

`test/ambient_background3_test.dart` 与 `test/ui21_lifecycle_test.dart` 共 14 项通过：

| 动态画笔 | 平均成本 |
| --- | ---: |
| 花瓣 | 0.250 ms/frame |
| 月夜水面 | 0.082 ms/frame |
| 枫叶（3 种叶形） | 0.114 ms/frame |
| 星河与流星 | 0.095 ms/frame |
| 环境光 | 0.006 ms/frame |

连续 500 帧星河绘制：RSS 151.6 → 142.2 MiB，未出现粒子集合持续增长。
后台、Tab 切换、全局开关、系统减少动态效果均通过。

日志：[`performance-tests.log`](performance-tests.log)。

---

## 7. 截图证据

截图由真实 `AppShell` 与四页 widget 树离屏渲染，加载项目 `NotoSerifSC` 和中文黑体。
基线截图使用同一装置，因此前后对比具有可比性；不是静态设计稿。

### 7.1 首页

| 浅色对比 | 深色对比 |
| --- | --- |
| ![首页浅色](screenshots/compare/home-light.png) | ![首页深色](screenshots/compare/home-dark.png) |

### 7.2 日历

| 浅色对比 | 深色对比 |
| --- | --- |
| ![日历浅色](screenshots/compare/calendar-light.png) | ![日历深色](screenshots/compare/calendar-dark.png) |

### 7.3 计划笔记

| 浅色对比 | 深色对比 |
| --- | --- |
| ![计划浅色](screenshots/compare/plans-light.png) | ![计划深色](screenshots/compare/plans-dark.png) |

### 7.4 我们

| 浅色对比 | 深色对比 |
| --- | --- |
| ![我们浅色](screenshots/compare/us-light.png) | ![我们深色](screenshots/compare/us-dark.png) |

### 7.5 字体与宽度适配

- [首页 1.0 / 1.3 / 1.5 / 360dp](screenshots/compare/home-adaptation.png)
- [日历 1.0 / 1.3 / 1.5 / 360dp](screenshots/compare/calendar-adaptation.png)
- [计划笔记 1.0 / 1.3 / 1.5 / 360dp](screenshots/compare/plans-adaptation.png)
- [我们 1.0 / 1.3 / 1.5 / 360dp](screenshots/compare/us-adaptation.png)

量化数据：[`screenshots/metrics.json`](screenshots/metrics.json)。

---

## 8. 变更文件清单

### Flutter 产品代码

- `lib/app/app_shell.dart`
- `lib/features/home/home_screen.dart`
- `lib/features/anniversaries/anniversaries_screen.dart`
- `lib/features/timeline/timeline_screen.dart`
- `lib/features/settings/settings_screen.dart`
- `lib/shared/design/shuo_tokens.dart`
- `lib/shared/design/shuo_interactive_card.dart`（新增）
- `lib/shared/scenes/raster_scene_animations.dart`
- `lib/shared/scenes/scene_animated_painters.dart`
- `lib/shared/scenes/scene_static_painters.dart`

### 测试与验收工具

- `test/ui22_quality_test.dart`（新增）
- `tool/ui22_shots/shots_test.dart`（新增）
- `tool/ui22_shots/adaptation_test.dart`（新增）
- `tools/ui22_compare.py`（新增）
- `tools/ui22_adaptation_sheets.py`（新增）

### 文档与证据

- `docs/ui-2.2/UI_2_2_REPORT.md`
- `docs/ui-2.2/screenshots/`
- `docs/ui-2.2/flutter-analyze.log`
- `docs/ui-2.2/flutter-test.log`
- `docs/ui-2.2/performance-tests.log`

---

## 9. 明确区分：未完成、风险与真机项

### 已完成

- 四页视觉与交互升级、公共组件、三种枫叶形态、Tab 过渡、全量自动化测试、完整截图和对比证据。

### 已测试通过

- `flutter analyze`：通过。
- `flutter test`：885 通过 / 1 跳过 / 0 失败。
- 性能与生命周期专项：14 项通过。
- 360 / 393 / 412dp 与 1.0 / 1.3 字号门禁通过。
- 1.3x / 1.5x 渲染截图已生成。

### 未完成

- 正式 Release APK 未构建；本阶段不做生产发布。
- 未进行真实双人账号的 Supabase 联机验收。
- 未进行 Android 真机 GPU/`dumpsys gfxinfo` 性能采样。

### 存在风险

- 本会话模型没有图像输入能力，无法代替人眼进行最终审美判断；截图已提供给人工验收。
- 离屏渲染使用真实 Flutter 帧，但不等同于 Android 设备的状态栏、系统字体和 GPU 表现。
- 大字号截图覆盖到 1.5x，未覆盖 1.6x 及以上。

### 需要真机验证

- 真实配对数据下的长文本、照片轮播、评论和共享内容。
- 真机深色模式、系统大字体、低性能设备帧率与 GPU 内存。
- 上架前的签名 Release APK 验证；必须另行批准构建，不覆盖既有发布包。

---

## 10. 复现

```powershell
cd F:\Between-Us
git switch ui22/premium-quality-upgrade
flutter analyze
flutter test
flutter test test/ui22_quality_test.dart
flutter test test/ambient_background3_test.dart test/ui21_lifecycle_test.dart

# 四页与动效关闭截图
flutter test --update-goldens tool/ui22_shots/shots_test.dart

# 1.3x / 1.5x / 360dp
flutter test --update-goldens tool/ui22_shots/adaptation_test.dart --plain-name "x"
flutter test --update-goldens tool/ui22_shots/adaptation_test.dart --plain-name "360dp"

# 对比与适配联系表
python tools/ui22_compare.py
python tools/ui22_adaptation_sheets.py
```
