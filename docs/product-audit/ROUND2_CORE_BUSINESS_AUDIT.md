# 第二轮深度审计 · 核心业务与数据链路核验

> 审计对象：`F:\Between-Us`（Flutter + Supabase，`pubspec.yaml` 版本 `0.8.0+8000`）
> 审计方式：**只读**。未修改任何 Dart 业务代码、Migration、CLAUDE.md/AGENTS.md，未删除任何文件，未执行 git clean/reset/checkout/stash，未提交。
> 审计时间：2026-12-02
> 基线提交：`16b632b chore(ui23): development freeze`
> 工作区状态：15 个已跟踪文件被修改 + 大量未跟踪文件（详见 `UNCOMMITTED_CHANGES_REVIEW.md`）

---

## 0. 结论摘要

第一轮摸底的三条结论得到修正：

| 第一轮结论 | 第二轮核验结果 | 证据 |
| --- | --- | --- |
| "文档只描述 4 tab 早期结构" | **成立**。CLAUDE.md 完全未提 memories / longterm / notifications / search / daily QA | CLAUDE.md 全文 148 行，`lib/features/` 实际有 12 个目录 |
| "7 张核心表" | **严重低估**。真实 **27 张表**、**74 个 RPC**、48 个 Migration | 见 §2 |
| "有本地优先架构" | **部分成立，但被高估**。Outbox 只是"网络失败后的补写队列"，不是离线优先；**没有本地写库** | `write_outbox.dart:161-165` 自述"只排队 create" |

---

## 1. 实际功能模块数量

`lib/features/` 共 **12 个目录 / 11 个真实模块**（`wishlist/` 只剩一行注释）：

| # | 目录 | 文件数 | 状态 | 说明 |
| --- | --- | --- | --- | --- |
| 1 | `anniversaries/` | 1 | ✅ 已落地 | 日历/纪念日/周期记录，1670+ 行单文件 |
| 2 | `auth/` | 5 | ✅ 已落地 | Email OTP、手机号密码、注册、首屏资料 |
| 3 | `calendar/` | 2 | ✅ 已落地 | 中国节假日、农历日标签 |
| 4 | `home/` | 18 | ✅ 已落地 | 封面相册/裁剪/轮播、每日问答、轻互动、今日同行 |
| 5 | `longterm/` | 4 | ✅ 已落地 | 年度报告、节日、记忆导出 |
| 6 | `memories/` | 8 | ✅ 已落地 | Bucket List、时光信箱、回忆时间轴、那年今日 |
| 7 | `notifications/` | 4 | ⚠️ 部分落地 | 站内通知完整，推送未部署 |
| 8 | `profile/` | 1 | ⚠️ 遗留 | 已迁移到 `settings/profile_screen.dart` |
| 9 | `search/` | 2 | ✅ 已落地 | 纯本地内存搜索 |
| 10 | `settings/` | 12 | ✅ 已落地 | 账号安全、隐私、通知、数据导出、同步健康 |
| 11 | `timeline/` | 5 | ✅ 已落地 | 计划与随记主界面 + 评论 |
| 12 | `wishlist/` | 1 | ❌ 空壳 | 仅 `// Legacy path kept...` 一行 |

代码规模：`lib/` **151 个 Dart 文件 / 59,974 行**；`test/` **83 个 `*_test.dart`**。

---

## 2. 数据库真实表数量与结构

**48 个 Migration**（`supabase/migrations/`），最新为 `20261112000000_v035_daily_qa_unlimited_late_answers.sql`。
**27 张表**（26 张 public + 1 张 private），**74 个 RPC**。

### 2.1 表清单

| 域 | 表 | 来源 Migration |
| --- | --- | --- |
| 身份与空间 | `profiles` | `shared_foundation_v1` |
| | `couple_spaces` | 同上 |
| | `couple_memberships` | 同上 |
| | `couple_invites` | 同上 |
| | `couple_space_exit_requests` | `20260604140000` |
| | `account_deletion_requests` | `20260609064043` |
| | `private.account_recovery_email_challenges` | `20260609152812` |
| 内容 | `calendar_events` | `shared_foundation_v1` |
| | `plans` / `notes` | 同上 |
| | `anniversaries` | `20260605100000` |
| | `cycle_records` | `20260606110847` |
| | `entry_comments` | `20261025120000` + `20261026100000`（线程） |
| 封面 | `couple_covers` | `20261023190000` |
| | `couple_cover_photos` | `20261024120000` |
| 每日问答 v1/v2 | `couple_daily_questions` | `20261024150000` |
| | `couple_daily_answers` | 同上 |
| | `couple_question_bank` | 同上 |
| | `couple_qa_events` | `20261029000000` |
| 轻互动 | `couple_moods` / `couple_misses` | `20261024150000` |
| 回忆 | `couple_bucket_items` | `20261024160000` |
| | `couple_time_letters` | 同上 |
| 通知 | `notifications` | `20261026130000` |
| | `notification_preferences` | 同上 |
| | `user_push_tokens` | 同上 |
| | `notification_delivery_logs` | 同上 |

### 2.2 关键结构约束（实际读到）

- `notifications`：`constraint notifications_recipient_dedupe_unique unique (recipient_profile_id, dedupe_key)`，`type in ('comment','reply','plan_created','plan_updated','note_created','note_updated','anniversary')`；写入走 `create_notification_for(...)` + `on conflict (recipient_profile_id, dedupe_key) do nothing`（`20261026130000:225-256`）。**去重是真实的、数据库级的**。
- `notification_delivery_logs`：`unique (notification_id, user_push_token_id)`，有 pending 索引（同文件 `:64-78`）。
- `entry_comments`：`deleted_at` 软删 + `parent_comment_id` 单层回复约束（`20261026100000:107-157`，第二层回复会 `raise exception 'invalid_parent_comment'`）。已加入 `supabase_realtime` publication（`20261025120000:105`）。
- `couple_daily_answers`：读策略依赖 `daily_answers_unlocked(space, date)`，只有 `v_count >= 2` 才解锁对方答案（`20261024150000:401-538`）。**"双方都答完才可见"是服务端强制的，不是 UI 假象**。
- `user_push_tokens`：`token text not null unique`；RLS 仅本人可读写。

---

## 3. Supabase Migration 版本

| 项 | 值 |
| --- | --- |
| Migration 文件数 | 48 |
| 最新文件 | `20261112000000_v035_daily_qa_unlimited_late_answers.sql` |
| 当前 schema 语义版本 | v0.3.5（daily QA v2 系列） |
| 已链接项目 | `supabase/.temp/linked-project.json` 存在（仅本地 CLI 链接状态，**未连库核验远端是否已 push**） |
| 远端实际应用状态 | **NOT VERIFIED** —— 本轮禁止连生产/未执行 `supabase migration list` |

> 注意：`notifications_repository.dart:185-190` 对 `generate_anniversary_notifications` 的失败做静默吞掉，注释明说"Production may not have this migration yet"。这说明**代码作者自己也不确定远端 schema 是否领先于代码**。这是一个需要显式核验的点。

---

## 4. 本地优先写入架构是否真正运行

**部分运行，且范围远小于"本地优先"这个词通常的含义。**

实际存在 **7 套**独立的本地状态设施：

| 设施 | 文件 | 覆盖范围 | 是否真的在跑 |
| --- | --- | --- | --- |
| `WriteOutbox` | `lib/data/write_outbox.dart` | plans / notes 的 **create** | ✅ 有 12 个单测，全部通过 |
| `LocalSnapshotCache` | `lib/data/local_snapshot_cache.dart` | plans / notes **首页**快照 | ✅ 7 个单测通过 |
| `MediaCache` | `lib/data/media_cache.dart` | 私有 Storage 图片字节 | ✅ 12+ 单测通过 |
| `SignedUrlCache` | `lib/data/signed_url_cache.dart` | 签名 URL，TTL 24h（`kSignedMediaUrlTtlSeconds = 86400`） | ✅ |
| `HomeSnapshotCache` | `lib/features/home/home_snapshot_cache.dart` | 首页快照 | ✅（登出时 `clearUser`） |
| `CoverUploadQueue` | `lib/data/cover_upload_queue.dart` | 封面上传任务 + 字节草稿 | ✅ 7 单测通过 |
| `ComposerDraftStore` | `lib/data/composer_draft_store.dart` | 半写入的编辑草稿 | ✅ |

**关键否定结论（重要）：**

> 系统里**不存在本地数据库**（无 sqflite / drift / isar / hive 依赖）。所谓"本地写入"是**先发网络、失败再排队**，不是"先落本地、再后台同步"。
> 证据：`plans_notes_repository.dart:368-390`，`_insertQueued` 第一步就是 `await _client.from(table).insert(payload)`，只有抛异常后才 `enqueue`。

因此离线时：用户点"发布"→ UI 报错 → 文本进 outbox 排队。**用户看到的是"失败"而不是"已保存待同步"**。这直接影响本地优先的产品承诺。

---

## 5. `write_outbox` 逐项核验

| 环节 | 实现 | 证据 |
| --- | --- | --- |
| **入队** | `enqueue()`，按 `id` 去重（`removeWhere(id==)` 后 add），容量上限 200，超限从头部丢弃 | `write_outbox.dart:225-233` |
| **幂等键** | 有。客户端生成 `id`（UUID）即主键；服务端返回 `23505` 视为成功 | `write_outbox.dart:11-13`、`plans_notes_repository.dart:64-65`；单测 `plans_notes_idempotency_test.dart` "accepts a unique-violation from PostgREST" |
| **重试** | `flush()` 逐条 replay，`maxAttempts = 5`；每次 `attempts+1` 并记录 `lastError`（**只存 `error.runtimeType`，不存消息**） | `write_outbox.dart:297-320` |
| **成功确认** | replay 无异常即 `removeWhere` 并计入 `replayed` | `:299-301` |
| **失败处理** | `<5` 次保留并计数；`>=5` 次 **`current.removeAt(index)` + `dropped++`** | `:306-311` |
| **触发时机** | 只在 `fetchPlans` / `fetchNotes` 开头 `_flushQueuedWrites`，即"用户下拉/进页面"时 | `plans_notes_repository.dart:259, 280, 426` |
| **手动重试** | 同步健康页 `_retry()` | `sync_health_screen.dart:96+` |
| **登出清理** | `clearForUser(userId)` | `:248-253`，`app_controller.dart` `_clearAuthenticatedState` 中调用 |
| **崩溃恢复** | SharedPreferences 持久化，`entries()` 重新解析；坏 JSON 直接清空重来 | `:183-209` |
| **并发保护** | ❌ **无**。`flush()` 无 `_flushing` 互斥，两次并发 flush 会各自读同一份 `current` 并互相覆盖 `_save` | 全文件无互斥字段 |

### 5.1 已确认的缺陷

1. **静默丢数据**：第 5 次失败后条目被删除，只有 `debugPrint`（`:447-451` 只在有计数时打印）。用户可能在同步面板看到"失败 1"后它就消失了，文本永久丢失，且提示文案只教用户"手动复制内容"。
2. **覆盖面极窄**：只有 `plans` 和 `notes` 的 create 会入队。`entry_comments`、daily QA 回答、Bucket List、时光信箱、封面上传之外的写操作**离线即失败**。
3. **编辑/删除不入队**：作者自述"Edits and deletes are cheap to repeat by hand"（`:163-165`）。这是产品决策，但对"计划"类内容（用户可能改了很久）风险偏高。
4. **无并发锁**：见上表最后一行。
5. **`lastError` 只记类型**（如 `SocketException`），排障时无法区分 DNS/超时/证书。

---

## 6. Snapshot Cache 读写机制

- **写**：仅在网络请求成功且 `offset == 0`（首页）时 `unawaited(_writePage(...))`，内容 `{rows, hasMore}`，`savedAt = now(UTC)`。`plans_notes_repository.dart:619-629, 656-666`。
- **读（兜底）**：请求抛异常且 `offset == 0` 时读快照；超过 `_maxCacheAge = 30 天` 视为无效（`:744-746`）。
- **读（预热）**：`readCachedPlans/readCachedNotes` 由 `timeline_screen.dart:353-380` 通过 `is PlansNotesLocalReader` 探测调用，先画缓存再刷新。
- **隔离**：key 为 `local_first_snapshot_v1.<namespace>.<userId>.<spaceId|account>`（`:76-82`），`clearSpace` / `clearUser` / `clearAll` 三档清理。
- **刻意不缓存**：注释明确"never comments, never Storage bytes, never daily-QA partner answers"（`:571-577`）。这与"每日问答对方答案不得落盘"的隐私要求一致，**是有意设计而非遗漏**。
- **测试**：`plans_notes_local_first_test.dart` 7 项全部通过（含"离线空缓存仍抛错"、"挂起请求超时回落缓存"）。

**缺陷**：只有首页快照，第 2 页起离线不可见；`hasMore` 为 true 时用户无法翻页（离线只看到第一页，且没有"仅显示已缓存"的提示）。

---

## 7. Media Cache 缓存与失效策略

| 层 | 参数 | 失效方式 |
| --- | --- | --- |
| 内存 LRU | `maxBytes = 32MB`，`maxEntries = 120`，`LinkedHashMap` 手工 LRU | 超额逐出最旧 |
| 磁盘 | `<app support>/media_cache`，`maxTotalBytes = 200MB`，temp+rename 原子写 | `pruneToBudget()` 按 **mtime** 删除最旧 |
| 完整性 | `isCompleteCoverImage` 检查，半个文件直接删除 | 读时校验 |
| Key | `scope/bucket/objectPath`（`mediaCacheKey`，`:66-67`） | scope 变更时 `purgePrefix('$previous/')` |
| 并发 | `Semaphore(maxConcurrentDownloads: 3)` 手写信号量 | — |
| 超时 | 下载 20s，连接 10s | 超时返回 null，UI 显示占位 |
| 签名 URL | 独立 24h TTL + 10 分钟 skew 提前刷新 | `SignedUrlCache` |

**失效策略的真实缺口：缓存字节本身没有 TTL。** 同一 `objectPath` 的图片若被替换（例如用户重新上传同一路径），磁盘层会一直返回旧字节，直到 `invalidate()`/`forceRefresh`/`setScope` 触发。注释只说"the network copy stays authoritative"，但没有任何版本戳让磁盘层知道"网络端变了"。

`setScope` 在 `app_controller.dart:673-674` 被调用，且主动 `clearDecodedCache()` 清 Flutter 图像缓存 —— 这是**隐私必要项**（注释 `media_cache.dart:531-535` 明确说明否则会画出上一个情侣的照片），实现正确。

---

## 8. 评论 / 每日问答 / 回忆 业务链路

### 8.1 评论（`entry_comments`）

```
PlansNotesScreen / NoteDetail / DailyQaDetail
  → PlansNotesRepository.fetchComments(spaceId, entryType, entryId)
  → Supabase.entry_comments WHERE couple_space_id + entry_type + entry_id
  → parseEntryComments → EntryComment
  ← Realtime: watchComments(spaceId) 全空间流，屏幕侧再过滤
```

- 三种 `entry_type`：plan / note / daily_question，**共用一张表**。
- 幂等：`createComment` **没有**客户端 id（`payload` 不含 `id`，`:544-557`）→ 重复提交会产生重复行。仅每日问答路径 `daily_qa_comments_repository.dart:86-89` 用 `_retryIds` 内存 Map 做幂等。
- **缺陷 A**：`_retryIds` 是**内存 Map**，App 被杀后丢失 → 超时重试会产生重复评论。
- **缺陷 B**：plan/note 评论路径完全没有幂等键，双击/超时重发都产生重复。
- 软删：`archiveComment` → `deleted_at`；DB 侧 `guard_entry_comment_update` 保护不可变字段。
- 测试：`entry_comments_section_test.dart`、`entry_comment_test.dart`、`daily_qa_comments_test.dart`。

### 8.2 每日问答（v0.3.3 - v0.3.5）

```
TodayTogetherCard / DailyQaDetail
  → LightInteractionsRepository.fetchDailyQuestion → RPC 'get_daily_question'
  → submitAnswer → RPC 'submit_daily_answer'
  → RPC 内部写 couple_daily_answers + emit_couple_qa_event
  → 对方答案在 daily_answers_unlocked 为 true 前不可读（RLS）
  → 评论：daily_qa_comments_repository（locked 状态 UI 显示'等你们都回答后，悄悄话就打开'）
```

- 题目池：`couple_question_bank`，v0.3.3 扩充分类/难度并新增大量题目（`20261029000000:87+`），**不改历史 prompt**（迁移注释明确）。
- 迟到补答：v0.3.4 / v0.3.5 两次迁移逐步放开限制。
- 测试：`daily_qa_v2_test.dart`、`daily_qa_v2_perf_test.dart`、`daily_qa_late_answer_test.dart`、`daily_qa_history_screen_test.dart`、`daily_qa_comments_test.dart`、`today_together_test.dart` —— 是全项目测试密度最高的模块。

### 8.3 回忆

```
MemoriesScreen / BucketListScreen / TimeLettersScreen / MemoryTimelineScreen
  → MemoriesRepository（fetchBucketItems / createLetter / openLetter / fetchTimeline）
  → couple_bucket_items（直连表）| couple_time_letters（走 RPC：create_time_letter / open_time_letter / delete_time_letter）
  → Realtime: watchMemoryTables(spaceId, ['couple_bucket_items'|'couple_time_letters'])
```

- 时光信箱**服务端控制开启时间**：`open_time_letter` RPC，客户端不判断 `deliver_at`（正确做法）。
- Bucket 照片：`bucket_photo_service.dart` → 私有 `note-images` bucket。
- 测试：`memories_test.dart`、`on_this_day_test.dart`、`memory_search_test.dart`。

---

## 9. 通知的生成、去重、状态同步

| 环节 | 实现 | 证据 | 状态 |
| --- | --- | --- | --- |
| **生成（站内）** | DB 触发器 + `create_notification_for(space, recipient, type, target, dedupe_key)` | `20261026130000:225-256`；`notify_entry_comment` / `notify_plan_created` / `notify_note_created` 等 | ✅ 真实存在 |
| **去重** | `unique(recipient_profile_id, dedupe_key)` + `on conflict do nothing` | 同上 `:250-256` | ✅ 数据库级 |
| **纪念日通知** | 客户端进入通知页时调 RPC `generate_anniversary_notifications` | `notifications_screen.dart:122` | ⚠️ 依赖远端有该 RPC，失败静默返回 0 |
| **读取** | `fetchPage` / `fetchUnreadCount`（`count: exact`） | `notifications_repository.dart:112-148` | ✅ |
| **已读** | `markRead` 校验 `recipient_profile_id` 命中，未命中抛 `StateError` | `:150-164` | ✅ 有归属校验 |
| **全部已读** | `markAllRead` 按 space + recipient | `:166-178` | ✅ |
| **推送** | **无实现**。`supabase/functions/notify-dispatch/` 只有 `README.md` | README 自述"没有可执行实现"，阻塞原因：无 FCM 项目、无国内厂商推送账号、无生产迁移授权 | ❌ BLOCKED |
| **投递日志** | `notification_delivery_logs` 表已建（含唯一约束与 pending 索引） | `20261026130000:64-78` | 🟡 表在，无人写 |
| **推送 token** | `registerPushToken` / `revokePushToken` 已实现 | `notifications_repository.dart:215-238` | 🟡 能存，发不出去 |
| **偏好同步** | `NotificationPreferencesSync`：dirty 时以本地为准，否则拉云端合并 | `notification_preferences_sync.dart:21-42` | ✅ 有测试 |
| **本地通知** | `LocalNotificationService.show()`（非 zonedSchedule） | `local_notification_service.dart:258-275` | 🟡 只能即时弹，**无定时提醒调度** |

> 结论：**站内通知闭环完整，推送链路整段缺失**。日历"提醒"类型目前在数据层存在（`CalendarEntryType.reminder`），但没有任何本地定时通知调度代码 —— 打开 App 才能看到。

---

## 10. 数据导出与恢复

| 能力 | 实现 | 状态 |
| --- | --- | --- |
| 明文导出 | `MemoryExportBuilder` + `SupabaseMemoryExportDataSource`（分页拉 notes/plans/comments/anniversaries/dailyQa） | ✅ |
| 服务端签名包 | RPC `export_memory_bundle` | ✅ |
| 加密备份格式 | `SecureBackupCodec`：magic `SYJBACKUP` + ver 1 + header(JSON) + AES-256-GCM + Argon2id(19MiB/2/1) | ✅ `secure_backup.dart` |
| AAD 防篡改 | header 作为 GCM AAD | ✅ `:29-34` |
| 密码策略 | 最少 10 字符 | ✅ `kMinBackupPasswordLength` |
| 附件 | 附件字节进加密 payload，缺失报 `missingAttachment` | ✅ |
| **恢复 / 导入** | **不存在** | ❌ `export_flow.dart:65-66` 原文："the app has no restore path" |

> **这是本轮最严重的单点问题**：用户辛苦加密导出的 `.syjbackup` 文件，**官方 App 无法读回**。密码、格式、校验都做了，唯独缺解码回灌。备份在产品语义上不是备份，是"归档快照"。

---

## 11. 逐项验证结论表

| # | 第一轮说法 | 判定 | 依据 |
| --- | --- | --- | --- |
| 1 | 功能模块数量被低估 | ✅ 成立 | 11 个真实模块 vs 文档 4 个 |
| 2 | 数据库表数量被低估 | ✅ 成立（更严重） | 27 张 vs 文档 7 张 |
| 3 | Migration 版本落后 | ✅ 成立 | v035，文档未提 |
| 4 | 本地优先架构"已运行" | ⚠️ 部分成立 | 无本地 DB；outbox 是失败补偿队列 |
| 5 | outbox 完整 | ⚠️ 有 5 项缺陷 | 见 §5.1 |
| 6 | Snapshot Cache | ✅ 成立 | 仅首页；30 天过期 |
| 7 | Media Cache | ✅ 成立 | 但无字节 TTL |
| 8 | 评论/QA/回忆链路完整 | ⚠️ 部分 | 评论缺幂等键；QA 完整；回忆完整 |
| 9 | 通知完整 | ❌ 部分 | 站内✅ / 推送❌ |
| 10 | 导出与恢复 | ❌ 只有导出 | 无恢复路径 |

---

## 12. 本轮执行的测试证据

```
flutter test test/write_outbox_test.dart test/plans_notes_local_first_test.dart
             test/plans_notes_idempotency_test.dart test/media_cache_test.dart
             test/exit_space_test.dart test/daily_qa_v2_test.dart
             test/notifications_screen_test.dart
→ All tests passed! (+75)

flutter test test/petal_drift_test.dart test/ambient_effect_test.dart
             test/ambient_background3_test.dart test/scene_chrome_test.dart
             test/romantic_scene_test.dart test/maple_leaf_drift_test.dart
             test/meteor_shower_test.dart test/moonlit_lake_plate_goldens_test.dart
→ All tests passed! (+110)

flutter test test/ambient_goldens_test.dart
→ All tests passed! (+4)
```

> 说明：未提交的 UI 2.3.1 改动**当前是绿的**，golden 已随改动更新。这排除了"工作区处于半成品编译不过"的猜测。

未验证项（环境不具备，标记 **NOT VERIFIED**）：
- 远端 Supabase schema 是否已推到 v035
- 真实双账号 RLS 行为
- FCM / 厂商推送实际送达
- 真机离线 → 恢复的端到端一致性
