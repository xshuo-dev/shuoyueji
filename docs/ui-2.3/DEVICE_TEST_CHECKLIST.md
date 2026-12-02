# UI 2.3 真机验收清单（Real-device acceptance checklist）

> 状态：**待接入设备执行（NOT VERIFIED）**。
> 依据：基线 `4e84d82`；脚本 `tool/ui23_device_acceptance.ps1`（五段自动采集）；本清单补足脚本覆盖不到的
> 主观/交互项。设备接入后：`adb devices` 出现 `device`，再按本清单逐项打勾。
> **脚本不会安装/卸载/清数据**；真机需已安装 `NOT-SHIPPABLE-…release.apk` 并已登录测试账号。

## 0. 前置

- [ ] `adb devices` 显示目标设备为 `device`（不是 `offline` / `unauthorized`）。
- [ ] App 已安装（`com.peakvision.between_us`），已用专用测试账号登录到四页可用的状态。
- [ ] 关闭设备的「开发者选项 → 动画缩放 0」后再单独测一次 reduce-motion（见 §3）。
- [ ] 记录设备型号、Android 版本、屏幕分辨率（`adb shell wm size`）、APK sha256。

## 1. 自动五段（`tool/ui23_device_acceptance.ps1`）

一条命令跑完，产物写入 `docs/ui-2.3/device/device-run/`（或 `-Out` 指定）：

```powershell
pwsh -NoProfile -File tool/ui23_device_acceptance.ps1 -Out docs/ui-2.3/device/device-run
```

| 段 | 采集 | 通过判据 | 结果 |
| --- | --- | --- | --- |
| 1 四页截图 | 每页顶部 + 上滑后各 1 张 | 四页都能渲染真实数据，无红屏/占位/错位 | ☐ |
| 2 动效 | 首页 4 帧、间隔 ~2.2 s | 4 帧哈希不全相同（ANIMATING） | ☐ |
| 3 帧时间 | `frame-probe` 样本 + 冷启动 `am start -W` | 有样本且 p90 稳定；冷启动有 TotalTime | ☐ |
| 4 内存 | `dumpsys meminfo` PSS/RSS/Java | 无异常增长；PSS 在合理区间 | ☐ |
| 5 TalkBack | 四页语义树 dump + 截图 | 每页 labelled 节点数合理、无合并串字 | ☐ |

> 脚本输出 `NOT VERIFIED` 且不建目录 = 当前无设备，属预期，不是失败。

## 2. 四页手动走查（脚本截图之外的交互）

- [ ] 首页：头像簇点击、通知铃打开消息、问答卡「写答案」、心情芯片选择、`今日想被怎样记住？` 输入、悄悄话锁定态。
- [ ] 日历：月视图切换、点击某日打开事件、新建/编辑/删除事件、纪念日 yearly 显示、提醒。
- [ ] 计划：列表、新建计划、状态切换（idea/discussing/done）、评论发表与计数。
- [ ] 我们：空间头部、成员卡、退出空间入口、设置入口、资料页。
- [ ] 深色模式：四页各看一次，文字对比度、卡片边界、图标可辨。
- [ ] 横竖屏/小屏：至少一台小屏或分屏，确认不溢出、不被裁切。

## 3. 动效与 reduce-motion

- [ ] 正常模式：首页 hero / 场景动效连续，滚动无跳帧。
- [ ] 系统「移除动画」开启后：动效降级为静态，不崩、不空白（对应脚本 §2 的 STATIC 判定）。
- [ ] 页面切换（四 Tab）过渡自然，无闪烁。

## 4. 登录与恢复

- [ ] 冷启动 → 已登录态直接进首页（不闪登录页）。
- [ ] 退出登录 → 回登录页；重新登录 → 数据恢复。
- [ ] 断网启动 → 有明确提示，不白屏；恢复网络后可重试。

## 5. TalkBack 人工复核（脚本只给节点数）

- [ ] 四页逐页朗读，确认：按钮读「按钮」、开关读状态、头像/铃铛不再拼字、写答案不重复朗读。
- [ ] 问答卡：题目、写答案、答案、悄悄话标题各自独立焦点。
- [ ] 心情芯片：选中/未选中状态可听出。
- [ ] 与脚本 `talkback/tb-*.xml` 的节点计数对照，确认与模拟器基线（首页 38/20、日历 85/64、计划 42/30、我们 28/17）同量级。

## 6. 性能（真机，非模拟器）

- [ ] 冷启动 `am start -W` 的 TotalTime 记录（模拟器 855–1,115 ms 仅参考，不作真机结论）。
- [ ] 四页滑动 10 s，`dumpsys gfxinfo` 无持续掉帧；有 jank 记录百分比。
- [ ] 后台 5 min 再回前台，内存不异常增长、不重启。

## 7. 记录

```
设备型号 / Android / 分辨率：
APK sha256：
日期：
§1 自动五段：PASS / FAIL（逐段）
§2 四页手动：PASS / FAIL（逐页）
§3 动效/reduce-motion：PASS / FAIL
§4 登录恢复：PASS / FAIL
§5 TalkBack：PASS / FAIL
§6 性能：数据 + 结论
截图/证据：docs/ui-2.3/device/device-run/
备注：
```
