# v0.4.1 体验精修版 发布报告

* 版本：`0.4.1+6401`
* 基线：`0.4.0+6400`（744 项测试全绿、API/DB 未变）
* 结论：**RELEASE READY（本地门禁 + 独立 APK 完成；真机 = NOT TESTED）**

## 一、目标与本版边界

m02380 对 v0.4.1 的要求是「体验精修」：统一 UI 状态组件、逐页检查交互反馈、图片操作、通知深度跳转，并保持原配色/布局/动效。本版在**不新增设计系统、不重排布局**的前提下，先落地三项可验证的改进：

1. 共享状态组件（Loading / Empty / Error / Offline / Saving / Retry）与页面接入；
2. 通知深链在「目标已删除或不可见」时给出明确反馈（此前为静默）；
3. 版本号与交付流水线（`dist/releases/0.4.1/` 四件套）。

逐页 UI 巡检中已确认**无需改动**的既有能力（避免重复造轮子，也是本版的「检查结论」）：

| 能力 | 证据位置 | 结论 |
| --- | --- | --- |
| 删除确认（计划/随记/评论） | `timeline_screen.dart:678 _confirmAndDeletePlan`、`:704 _confirmAndDeleteNote`、`:2487 _confirmDestructive`、`entry_comments_section.dart:218 _confirmDelete` | 已具备 |
| 键盘避让 / 长表单滚动 | `write_note_dialog.dart`、`_PlanEditorDialog`（含 `isScrollControlled: true` + `SingleChildScrollView`） | 已具备 |
| 通知深链分流 | `app_shell.dart:99-171 _consumePendingNotificationOpen` + `_navigateNotificationTarget`（anniversary / daily_question / plan / note，冷启动保留 intent） | 已具备 |
| Reduced Motion | `anniversaries_screen.dart:2163`、`timeline_screen.dart:1309`、`romantic_scene_background.dart:97/102`、`ambient_effect.dart:536` | 已具备 |
| 空态与错误提示 | 各页面自带文案（0.4.0 审计已登记 ISSUE-04） | 部分统一，逐步替换 |

## 二、修改清单

| 文件 | 类型 | 说明 |
| --- | --- | --- |
| `lib/shared/widgets/page_states.dart` | 新增（354 行） | `PageStateKind`、`PageStateKeys`、`RetryAction`、`LoadingState`、`EmptyState`、`ErrorState`、`OfflineState`、`SavingState`、`PageStateView`；全部基于 `AppTheme` 既有色板 |
| `lib/features/home/daily_qa_history_screen.dart` | 修改 | 删除页内 `_buildError`，改用 `ErrorState` / `EmptyState` / `LoadingState(compact: true)` |
| `lib/features/timeline/timeline_screen.dart` | 修改 | `_applyFocus()` 增加 `_focusAttempts` 重试窗口（20 帧）与「已删除/不可见」提示；`didUpdateWidget` 重置计数 |
| `lib/app/app_strings.dart` | 修改 | 新增 `timelineEntryUnavailable`（zhCn / zhTw / en / ja / ko） |
| `test/page_states_test.dart` | 新增（215 行） | 11 项状态组件用例（含优先级、重试回调、1.3x 字号、`disableAnimations`） |
| `pubspec.yaml` | 修改 | `0.4.0+6400` → `0.4.1+6401` |

## 三、门禁结果

| 门禁 | 结果 |
| --- | --- |
| `flutter analyze` | `No issues found! (18.9s)` |
| `flutter test -j 1` | `01:43 +755: All tests passed!`（744 → 755） |
| 定向回归（历史问答 / 时间线 / 计划随记 / 通知 intent） | 6 + 30 + 通过 |
| APK 构建 | `flutter build apk --release --target-platform android-arm64`，`assembleRelease 91.8s` |

## 四、APK 指标

| 项 | 值 |
| --- | --- |
| 路径 | `dist/releases/0.4.1/ShuoYueJi-v0.4.1+6401-arm64-release.apk` |
| 大小 | 40,845,392 B |
| SHA-256 | `20532ae52e9136201f646959e86d16bd1380bee3bb1eb9abb2ec1c5cd05c1d4a` |
| versionName / versionCode | `0.4.1` / `6401` |
| applicationId / label | `com.peakvision.between_us` / `烁悦纪` |
| minSdk / targetSdk | 24 / 36 |
| ABI | arm64-v8a（另有 armeabi-v7a / x86_64 桩库） |
| 签名 | APK Signature Scheme v2；证书 `CN=PeakVision Between Us…`，SHA-256 `61277bce…15b75`（与 0.3.7–0.4.0 同一张） |
| 生产地址检查 | `libapp.so` 命中 `jkkwbguoslsndjepcrlw.supabase.co`；无 `10.0.2.2:54321`、无本地 JWT secret、无 `service_role`、无 `sb_secret_` |
| 旧包保护 | `dist/*.apk`、`release-delivery/*.apk` mtime 未变 |

## 五、真机回归清单（本窗口未执行，NOT TESTED）

1. 覆盖安装（保留数据）后启动，确认登录态仍在、本地快照可用；
2. 计划/随记列表首屏 → 下拉刷新 → 断网重进（应出现错误态 + 重试按钮，恢复后点重试能刷新）；
3. 每日问答历史页：首屏加载 → 滑到底加载更早 → 断网下滑（不该崩溃，应有错误态）；
4. 点通知进入已删除的计划/随记：应提示「这条内容已被删除或暂时不可见」，不白屏；
5. 分别用 1.0 / 1.3 / 1.5 字号打开历史问答与计划列表，确认无溢出；
6. 系统动画关闭（开发者选项 → 动画 0）后进日历/纪念日页，确认无卡顿/无残留动画；
7. 后台挂起 10 分钟后回前台，历史页月份与「回到今天」正确。

## 六、风险

1. **真机未验证**：本版所有结论均来自本地分析与自动化测试，真机 UI 表现需按上表回归。
2. **状态组件替换只做了 1 个页面**：其余页面仍用各自的空态/错误提示，视觉尚未完全统一（0.5.0 会随新页面继续收敛，不做大范围重构以避免回归）。
3. **焦点重试窗口**（20 帧 ≈ 330ms）对超慢网络的首次加载可能偏短；若用户在网络极慢时点通知，可能看到「已删除」提示而非正确内容——属于可接受的降级（点一下重试即可）。
4. `_applyFocus` 的提示文案是新增第五条，只做了 zhCn/zhTw/en/ja/ko 五语言，未接入其他语言（app 仅此五语）。
5. 未做「上传进度」改造：本版未改动 Storage 上传链路。

## 七、下一步

进入 v0.5.0（回忆体验增强版）：全局搜索、时间线筛选与快速定位、去年的今天、纪念日回顾入口。**不执行任何生产迁移**；若需新增库结构只生成迁移文件并列为审批阻断项。
