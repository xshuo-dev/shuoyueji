# 烁悦纪 v0.1.6 · P1-C 花瓣动效 QA 记录

日期：2026-10-23 ｜ 设备：Android 模拟器 A（1080×2400）｜ 实现：`lib/shared/widgets/petal_drift.dart`，开关在 设置与更多 → 浪漫花瓣动效（SharedPreferences 持久化）。

## 1. 锁定视觉规格符合性

| 规格项 | 锁定值 | 实现核验 | 结果 |
|---|---|---|---|
| 氛围 | 奶油玫瑰 | 仅浅色奶油底上播放，花瓣色不压内容 | PASS |
| 花瓣颜色 | 玫瑰粉 `#E8B3BF` | 常量核验 | PASS |
| 密度 | 6–10 片，面积自适应 | 按绘制面积计算片数并夹在 [6,10] | PASS（单测 `test/petal_drift_test.dart` + 截图目视） |
| 下落时长 | 10–18s/次 | 每片随机时长落在区间 | PASS |
| 尺寸 | 8–16dp | 每片随机尺寸落在区间 | PASS |
| 不透明度 | 25%–55% | 每片随机透明度落在区间 | PASS |
| 运动 | 轻柔摆动 + 慢速旋转 | 正弦横摆 + 缓旋转 | PASS |
| 禁止项 | 无急转/闪烁/弹跳 | 运动曲线连续，无回弹 | PASS |

## 2. 工程约束

| 项 | 结果 |
|---|---|
| CustomPainter + RepaintBoundary 隔离重绘 | PASS |
| IgnorePointer 不拦截触摸 | PASS（首页各入口点击不受影响的实测含在封面/升级回归中） |
| 尊重 `MediaQuery.disableAnimations`（系统关闭动画时停播） | PASS（单测覆盖） |
| TickerMode 关闭/退后台停帧 | PASS |
| dispose 释放 Ticker | PASS |
| 开关关闭时零开销（不挂动画树） | PASS（`A_petals_off_home.png` 全屏零花瓣） |

## 3. 设备实测序列

| # | 步骤 | 预期 | 结果 | 证据 |
|---|---|---|---|---|
| 3.1 | 开关默认开 → 首页 | 低密度花瓣缓落 | PASS | `A_login_result2.png` / `A_v016_loaded.png` 可见少量花瓣 |
| 3.2 | 设置与更多 → 关闭「浪漫花瓣动效」 | 开关置 OFF，文案「已关闭 · 不播放任何动画」 | PASS | `v016_evidence/A_petals_off_setting.png` |
| 3.3 | 返回首页 | 零花瓣 | PASS | `v016_evidence/A_petals_off_home.png` |
| 3.4 | 强停应用后冷启动 | 开关仍为 OFF，首页仍零花瓣（持久化） | PASS | `v016_evidence/A_petals_off_after_restart.png` |
| 3.5 | 重新打开开关回首页 | 花瓣恢复播放 | PASS | `v016_evidence/A_petals_back_on.png` |

## 4. 自动化测试

`test/petal_drift_test.dart` 覆盖：密度夹取区间、尺寸/时长/透明度随机域、disableAnimations 停播、TickerMode 停止、dispose 释放。全量 `flutter test -j 1`：+400 ~3 全绿。

## 5. 未测项（如实声明）

- 60fps 帧率曲线/功耗：NOT TESTED（无性能探针环境；实现为零开销关闭 + RepaintBoundary 隔离，风险低）。
- 深色模式下花瓣观感：NOT TESTED（动效在主浅色首页验证；深色首页非本次视觉锁定范围）。
