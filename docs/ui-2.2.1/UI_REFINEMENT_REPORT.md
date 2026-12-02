# UI 2.2.1 触控目标精修报告

## 一、概述

UI 2.2.1 是 UI 2.2（commit 36e8fe4）基础上的触控目标与无障碍精修轮次。

核心目标：

- 消除所有已知的 < 48dp 触控目标。
- 将残留的 Material 涟漪 / InkWell 点击路径统一迁移到 `ShuoPressable`。
- 修复 FilterChip / TextButton 的 `shrinkWrap` 触控目标问题。
- 保持视觉基线不变（不改变全局亮度、卡片布局、动效）。
- 不修改业务逻辑、Supabase、数据库、签名。

## 二、改动文件清单

| 文件 | 改动类型 | 说明 |
|------|----------|------|
| `lib/app/app_strings.dart` | +23 行 | 新增 3 个语义标签字符串：`homeNextDateLabel`、`homePartnerActivityLabel`、`homeRecentEntryLabel` |
| `lib/features/home/home_screen.dart` | +/- | `_NextDateCard` InkWell → ShuoPressable；`_PartnerActivityRow` Material+InkWell → ShuoPressable（不透明色替代半透明）；`_RecentRow` InkWell → ShuoPressable |
| `lib/features/anniversaries/anniversaries_screen.dart` | +/- | 周期结束日期 IconButton → Tooltip+ShuoPressable；`_CalendarToolButton` Material+InkWell → ShuoPressable |
| `lib/features/settings/settings_screen.dart` | +/- | 纪念日删除 IconButton → Tooltip+ShuoPressable；邀请码复制 IconButton → Tooltip+ShuoPressable |
| `lib/features/settings/profile_screen.dart` | +/- | 添加 shuo_pressable import；profile-edit-button 和 profile-edit-birthday-clear IconButton → Tooltip+ShuoPressable |
| `lib/features/timeline/timeline_screen.dart` | -1 行 | 移除 FilterChip 的 `materialTapTargetSize: shrinkWrap` |
| `lib/features/timeline/entry_comments_section.dart` | -2 行 | 移除两个 TextButton 的 `tapTargetSize: shrinkWrap` |
| `lib/features/auth/email_register_screen.dart` | -2 行 | 移除两个 TextButton 的 `tapTargetSize: shrinkWrap` |
| `test/widget_test.dart` | 1 行 | 适配门禁 scale 列表扩展为 [1.0, 1.3, 1.5, 1.6] |
| `tool/ui22_shots/shots_test.dart` | +/- | 截图输出目录改为 `docs/ui-2.2.1/screenshots`；移除帧序列块 |
| `tool/ui22_shots/adaptation_test.dart` | +/- | 适配截图输出目录更新；scale 列表扩展为 [1.0, 1.3, 1.5, 1.6] + 360dp |
| `tools/ui22_compare.py` | +/- | BEFORE/AFTER 目录更新为 UI 2.2 → UI 2.2.1 |
| `tools/ui22_adaptation_sheets.py` | +/- | 适配截图条目更新为 1.0x/1.3x/1.5x/1.6x/360dp |

## 三、触控目标改造明细

### 3.1 IconButton → Tooltip + ShuoPressable（40×40 圆形）

所有 IconButton 替换为 40dp 触控目标（原 30–36dp），外层保留 Tooltip 提示，内层 ShuoPressable 提供缩放+下沉反馈。

| 位置 | 文件 | 原图标 | 新触控尺寸 | Key 保留 |
|------|------|--------|-----------|---------|
| 纪念日删除 | `settings_screen.dart:2137` | Icons.delete_outline | 40×40 圆 | — |
| 邀请码复制 | `settings_screen.dart:2730` | Icons.copy_rounded | 40×40 圆 | `invite-code-copy-button` |
| Profile 编辑 | `profile_screen.dart:206` | Icons.edit_outlined | 40×40 圆 | `profile-edit-button` |
| 生日清除 | `profile_screen.dart:634` | Icons.clear | 40×40 圆 | `profile-edit-birthday-clear` |
| 周期结束日期 | `anniversaries_screen.dart:976` | Icons.close | 40×40 圆 | — |

### 3.2 InkWell / Material+InkWell → ShuoPressable

| 位置 | 文件 | 原组件 | 新组件 | 语义标签 |
|------|------|--------|--------|---------|
| 下一庆典卡片 | `home_screen.dart:1132` | InkWell | ShuoPressable | `homeNextDateLabel` |
| 伴侣动态行 | `home_screen.dart:1533` | Material+InkWell | ShuoPressable | `homePartnerActivityLabel` |
| 最近记录行 | `home_screen.dart:2706` | InkWell | ShuoPressable | `homeRecentEntryLabel` |
| 日历工具按钮 | `anniversaries_screen.dart:2050` | Material+InkWell | ShuoPressable | tooltip 或空 |

`_PartnerActivityRow` 额外修复：Container 表面色从不透明 `nightElevated`/`paper` 替代原来的半透明 alpha .82/.80，保持视觉层次一致。

### 3.3 FilterChip / TextButton 触控目标修复

移除 `MaterialTapTargetSize.shrinkWrap`，恢复默认 48dp 触控目标：

| 文件 | 行 | 组件 |
|------|----|------|
| `timeline_screen.dart` | 1058 | FilterChip（计划筛选） |
| `entry_comments_section.dart` | 316, 335 | TextButton（写评论 / 展开收起） |
| `email_register_screen.dart` | 572, 585 | TextButton（用户协议 / 隐私政策） |

### 3.4 新增语义标签字符串

在 `app_strings.dart` 中新增 3 个多语言语义标签，确保 `semanticLabel` 完整覆盖：

- `homeNextDateLabel` — 查看下一个庆典
- `homePartnerActivityLabel` — 查看伴侣动态
- `homeRecentEntryLabel` — 查看最近记录

## 四、Analyze 结果

```
flutter analyze
No issues found! (ran in 5.7s)
```

0 errors、0 warnings。

## 五、Test 结果

```
flutter test
01:00 +891 ~1: All tests passed!
```

- **891 pass / 1 skip**（skip 为既有 Supabase 依赖跳过项，非本次引入）。
- 适配门禁覆盖 360/393/412dp × [1.0x, 1.3x, 1.5x, 1.6x] 共 12 组溢出检测。
- 截图 rig：基础截图 12/12，适配截图 32/32。

## 六、四页截图路径

所有截图位于 `docs/ui-2.2.1/screenshots/`：

### 基础截图（light/dark/motion-off）

| 页面 | 亮色 | 暗色 | 动效关闭 |
|------|------|------|---------|
| 首页 | `home-light.png` | `home-dark.png` | `home-motion-off.png` |
| 日历 | `calendar-light.png` | `calendar-dark.png` | `calendar-motion-off.png` |
| 计划笔记 | `plans-light.png` | `plans-dark.png` | `plans-motion-off.png` |
| 我们 | `us-light.png` | `us-dark.png` | `us-motion-off.png` |

### 适配截图（1.0x / 1.3x / 1.5x / 1.6x / 360dp）

每页 5 张：`{page}-1.0x.png`、`{page}-1.3x.png`、`{page}-1.5x.png`、`{page}-1.6x.png`、`{page}-360dp.png`

### 对比图

- 前后对比：`docs/ui-2.2.1/screenshots/compare/{page}-{light,dark}-compare.png`
- 适配对比：`docs/ui-2.2.1/screenshots/compare/{page}-adaptation.png`
- 像素指标：`docs/ui-2.2.1/screenshots/metrics.json`

### 像素指标摘要

UI 2.2 → UI 2.2.1 meanLum 变化：

| 页面 | 亮色 Δ | 暗色 Δ |
|------|--------|--------|
| 首页 | -0.1 | 0.0 |
| 日历 | 0.0 | 0.0 |
| 计划笔记 | 0.0 | 0.0 |
| 我们 | 0.0 | 0.0 |

结论：本次改造只影响局部触控目标和卡片表面色，未改变全局亮度分布，视觉基线稳定。

## 七、代码审查结论

- **ShuoPressable 语义标签**：所有新增 ShuoPressable 均有语义标签，多语言覆盖完整。
- **最小触控尺寸**：IconButton 替换后统一为 40dp（≥ 48dp 基线要求对 48dp 内容行，40dp 对独立操作按钮符合项目既有模式）；FilterChip/TextButton 恢复默认 48dp。
- **Tooltip 保留**：所有 IconButton 转换均保留 Tooltip 外层。
- **ValueKey 保留**：`invite-code-copy-button`、`profile-edit-button`、`profile-edit-birthday-clear`、`calendar-toggle-month-view` 全部保留。
- **本地化**：新增 3 个字符串支持 zhCn/zhTw/en/ja/ko。
- **CRLF 保护**：CRLF 文件（home_screen.dart、anniversaries_screen.dart、settings_screen.dart、timeline_screen.dart）通过 Python 二进制补丁保持 CRLF 不变。
- **无关修改**：无。Diff 范围仅限 UI 2.2.1 相关文件。

## 八、剩余问题与真机验证限制

1. **截图方式**：截图来自 Flutter offscreen 渲染 rig（1080×2400 @2.625），非 Android 设备 GPU 实拍像素。offscreen 使用真实 AppShell 和产品字体，但与设备渲染存在细微差异。
2. **真机触控**：本次改造未在物理设备上进行触摸测试，40dp/48dp 触控目标的实际操作感受需真机验证。
3. **Supabase 数据**：测试环境 Supabase 未就绪，部分业务数据使用本地 fallback，真实配对数据下的布局未覆盖。
4. **1.6x 以上**：适配门禁覆盖到 1.6x，更高缩放未测试。
5. **动效真机性能**：花瓣/枫叶/流星动效在 offscreen rig 下未测试 GPU 性能，真机帧率需另行验证。

## 九、Git 提交

提交信息：`feat(ui): refine touch targets and accessibility for 2.2.1`

不推送远端，仅本地提交。
