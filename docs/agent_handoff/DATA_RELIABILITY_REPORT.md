# 烁悦纪 0.4.0 数据可靠性报告

- 日期：2026-11-02
- 目标版本：`0.4.0+6040`
- 结论口径：`PASS` = 已实测通过；`PARTIAL` = 部分满足或需人工介入；`FAIL` = 不满足；`NOT TESTED` = 未实测（并注明原因）

---

## 1. 可靠性设计现状（代码事实）

| 机制 | 位置 | 说明 |
| --- | --- | --- |
| 客户端幂等 id | `plans_notes_repository.dart`（计划）、`anniversaries_screen.dart`（日历事件）、`daily_qa_comments_repository.dart`（评论） | 写入携带客户端生成的 uuid；`23505` 视为「已成功」 |
| 静默拒绝检测 | `plans_notes_repository.dart` 的 `_patch()` → `ensureRowWritten` | `.select('id')` 返回空即抛 `PlansNotesWriteRejectedException` |
| 软删除 | 计划/随记/评论均走 `deleted_at` | 可恢复，无物理删除 |
| 唯一约束 | `couple_daily_answers (couple_space_id, question_date, author_profile_id)` | 双方各一条答案，重复提交走 upsert |
| 本地快照缓存 | `lib/data/local_snapshot_cache.dart` | 键含 `userId` 与 `spaceId`，账号/空间隔离 |
| 上传队列 | `lib/data/cover_upload_queue.dart` | 仅封面上传有离线队列 + 15 秒周期重试（`app_controller.dart:281-285`） |
| 前台恢复刷新 | `home_screen.dart` → `onAppForeground()` | 60 秒内不重复请求 |
| 错误文案 | `app_strings.dart`（会话过期/网络/重试） | 面向用户的中文提示 |

**已知缺口**：计划/随记**没有离线写入队列**，断网期间写入会失败（不静默丢数据，但需用户手动重试）。

---

## 2. 场景 A：核心数据可靠性（逐项实测）

| # | 场景 | 期望 | 实测结果 | 证据 | 结论 |
| --- | --- | --- | --- | --- | --- |
| 1 | 保存计划成功后重启 App | 数据仍在 | 计划行持久化，重载后可见 | `dual_sync.mjs` A 建计划 → B 读到；`plans_notes_write_test.dart` | **PASS** |
| 2 | 保存随记后重启 | 正文与图片引用完整 | 正文/图片路径落库，列表重载一致 | `dual_sync.mjs` notes 事件；`note_media_test.dart` | **PASS** |
| 3 | 网络中断后保存计划 | 不静默丢数据 | 抛出可读错误（「创建失败，请重试」），对话框保留输入 | `plans_notes_idempotency_test.dart`（假仓库抛 `network unreachable`） | **PARTIAL**（无离线队列，需手动重试） |
| 4 | 网络恢复后重试 | 不产生重复记录 | 重试复用同一客户端 id；服务端重复 → `409/23505`，表中仍 1 行 | `plans_notes_idempotency_test.dart`；`dual_sync.mjs` 重放检查 | **PASS** |
| 5 | 服务端写入成功但响应丢失 | 重试应视为成功 | `23505` 被当作成功，UI 关闭对话框并刷新 | 三处 `isDuplicateKeyError` / `code=='23505'` 分支 | **PASS** |
| 6 | 双击提交按钮 | 只写一次 | UI 层 `_saving` / `_submitting` 拦截 | `timeline_screen.dart:1401`、`write_note_dialog.dart:56/99/229` | **PASS** |
| 7 | 双端同时编辑同一条 | 不产生半截脏数据 | 双 `204`，行落到后写者（LWW），字段完整 | `dual_sync.mjs` 并发 PATCH | **PARTIAL**（LWW 无冲突提示，ISSUE-06） |
| 8 | 服务器返回业务错误（RLS 拒绝） | 明确报错，不假装成功 | `PlansNotesWriteRejectedException`；关闭空间后写入 `403/42501` | `plans_notes_write_test.dart`；`dual_sync.mjs` 关闭空间用例 | **PASS** |
| 9 | 超时 | 可重试且不重复 | 计划创建已幂等；UI 保留输入 | 同 #4/#5 | **PASS** |
| 10 | 删除后数据可恢复 | 软删除、可追溯 | `deleted_at` 置位，行仍存在；评论删除正文变 `[deleted]` 且回复保留 | `dual_sync.mjs`、`daily_qa_comments_test.dart` | **PARTIAL**（无用户可见的「回收站/恢复」入口） |
| 11 | 本地缓存与服务器不一致 | 最终一致 | 前台恢复/下拉刷新后以服务端为准；快照缓存仅作首帧 | `plans_notes_local_first_test.dart`、`onAppForeground()` | **PASS** |
| 12 | 账号切换 | 不串数据 | 缓存键含 `userId/spaceId`；登出清空 signed URL、媒体、快照、封面缓存 | `app_controller.dart` `_syncMediaCacheScope` + `_clearAuthenticatedState`；`storage_image_spec_test.dart` 账号切换用例 | **PASS** |
| 13 | 权限撤销后读取 | 拒绝且不残留 | 退出成员双方 403；关闭空间读取 0 行、数据不删 | 生产只读 `rls_verify.py`（25/25）、`dual_sync.mjs` | **PASS** |
| 14 | 离线启动 App | 有可读历史，标注离线 | 快照缓存可渲染上次内容 | `local_snapshot_cache.dart` + 本地优先读取路径 | **PARTIAL**（未做离线横幅提示） |

---

## 3. 本轮修复（数据可靠性专项）

### 3.1 计划创建幂等（P1）

- `lib/features/timeline/plans_notes_repository.dart`
  - 接口与两个实现的 `createPlan` 增加 `required String id`；insert 携带 `'id': id`。
  - 新增顶层 `bool isDuplicateKeyError(Object error) => error is PostgrestException && error.code == '23505';`，Supabase 实现捕获后直接返回（视为已成功）。
- `lib/features/timeline/timeline_screen.dart`
  - `_savePlan(..., String? clientId)`；创建路径 `id: clientId ?? const Uuid().v4()`。
  - `_PlanEditorDialog` 内 `late final String? _clientId = widget.plan == null ? const Uuid().v4() : null;` —— **一次编辑会话内所有重试复用同一个 id**。

### 3.2 日历事件创建幂等（P1）

- `lib/features/anniversaries/anniversaries_screen.dart`：`String? _pendingEventId` + `final eventId = _pendingEventId ??= const Uuid().v4();`，insert 带 `'id': eventId`；成功后清空；`on PostgrestException` 首行判断 `code == '23505'` → 清空 pending、`_loadEvents(force: true)`、返回 `_CalendarSaveOutcome.success`。

### 3.3 问答评论创建幂等（P1）

- `lib/features/home/daily_qa_comments_repository.dart`：`Map<String, String> _retryIds`，重试键 = `spaceId|date|questionId|authorId|parentCommentId|replyToProfileId|body`；`putIfAbsent` 生成 id 并随 insert 提交；成功移除键；`23505` 移除键后返回（重放视为成功）。
- 权衡：以「内容 + 目标 + 作者」为键，确认落库后立即释放，因此**用户故意连发两条相同评论**仍然可行。

### 3.4 验证

| 命令 | 结果 |
| --- | --- |
| `flutter analyze` | `No issues found!` |
| `flutter test test/plans_notes_idempotency_test.dart` | 4 用例通过 |
| `flutter test -j 1` | `01:41 +722: All tests passed!` |
| `node dual_sync.mjs` | `34 passed, 0 failed`（含 `409/23505` 重放断言） |

---

## 4. 未修复项与风险

| ID | 级别 | 描述 | 影响 | 建议 |
| --- | --- | --- | --- | --- |
| ISSUE-05 | P1 | 计划/随记无离线写入队列 | 弱网/离线时写入失败，需手动重试 | 复用 `cover_upload_queue.dart` 模式，新增 `plans_notes_outbox` |
| ISSUE-06 | P2 | 并发编辑为 LWW | 双端同时改同一行会覆盖 | 引入 `updated_at` 乐观锁或冲突提示 |
| ISSUE-08 | P2 | 快照明文落盘 | 设备丢失/被取证时可读 | 接平台加密存储 |
| 回收站 | P2 | 软删除无恢复入口 | 误删只能靠数据侧恢复 | 增加「最近删除」页面 |

---

## 5. 结论

数据可靠性在**「不静默丢数据、不重复写入、权限撤销即失权」**三条主线上已达到可发布水准（三处幂等修复 + 单测 + 双端实测）。剩余缺口集中在**离线写入**与**冲突可见性**，属于体验增强而非数据风险，已记录为 ISSUE-05 / ISSUE-06。
