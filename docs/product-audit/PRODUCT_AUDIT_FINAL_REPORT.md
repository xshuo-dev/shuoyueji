# 产品审计最终报告（第二轮核验版）

> 版本：Round 2，基于基线 `16b632b`，版本号 `0.8.0+8000`
> 审计方式：只读。无业务代码、Migration、文档规范的修改；无 git 写操作；无生产写入。
> 配套文档：
> - [ROUND2_CORE_BUSINESS_AUDIT.md](ROUND2_CORE_BUSINESS_AUDIT.md) —— 模块/表/链路核验
> - [LOCAL_FIRST_ARCHITECTURE_AUDIT.md](LOCAL_FIRST_ARCHITECTURE_AUDIT.md) —— 本地优先架构专项
> - [DUAL_USER_SYNC_AUDIT.md](DUAL_USER_SYNC_AUDIT.md) —— A/B 双人协作专项
> - [UNCOMMITTED_CHANGES_REVIEW.md](UNCOMMITTED_CHANGES_REVIEW.md) —— 未提交变更逐项审查
> - [NEXT_PHASE_ROADMAP.md](NEXT_PHASE_ROADMAP.md) —— 下一阶段十项任务

---

## 一、项目实际规模（修正第一轮）

| 维度 | 数值 | 第一轮估计 | 偏差 |
| --- | --- | --- | --- |
| 真实功能模块 | **11 个**（+1 个空壳 `wishlist/`） | 4 个 tab | 严重低估 |
| 数据库表 | **27 张**（26 public + 1 private） | 7 张 | **接近 4 倍** |
| RPC 函数 | **74 个** | 未统计 | — |
| Migration | **48 个**，最新 `v035` | 未统计 | — |
| `lib/` 代码 | 151 文件 / **59,974 行** | — | — |
| 测试文件 | **83 个** | 3 个（文档记载） | 严重低估 |
| Edge Functions | 3 个（`delete-account` 可用、`send-recovery-email-otp` 可用、`notify-dispatch` **仅 README**） | 未提 | — |

> 第一轮"文档严重过期"的判断**完全成立且更严重**：CLAUDE.md 记载 7 表 3 测试，实际 27 表 83 测试。

---

## 二、功能分类（八项交付要求之 1–5）

### 2.1 已完成（端到端，含服务端约束与测试）

| # | 功能 | 页面 | Repository | 表 / RPC | 测试 |
| --- | --- | --- | --- | --- | --- |
| 1 | 邮箱 OTP 注册/登录 | `auth/email_otp_sign_in_screen` | `AppController.sendEmailOtp` / `verifyOTP`（`:827, :1038`） | Supabase Auth | `recovery_email_delivery_test` 等 |
| 2 | 首屏资料设置 | `auth/first_profile_setup_screen` | `AppController.saveProfileSetup` | `profiles` | `display_name_test` |
| 3 | 情侣空间创建 | `couple_space_guard` | `rpc('create_couple_space')`（`:2774`） | RPC | `couple_space_guard_test` |
| 4 | 邀请生成/接受/撤销 | `settings/settings_screen` | `rpc('create_couple_invite')`（`:1067`）、`rpc('accept_couple_invite')`（`:200`） | `couple_invites` | `invite_flow_test` |
| 5 | 成员退出（双向审批） | `SpaceStatusScreen` | `rpc('request_couple_space_exit')` / `approve_couple_space_exit` | `couple_space_exit_requests` | `exit_space_test` **12 项通过** |
| 6 | 首页封面 + 相册 | `home/cover_*` | `HomeCoverRepository` / `CoverAlbumRepository` | `couple_covers`、`couple_cover_photos` + 4 RPC | `home_cover_*`、`cover_album_*` 多套 |
| 7 | 封面上传队列（含离线） | `cover_album_controller` | `CoverUploadQueue` | Storage + RPC | `cover_upload_queue_test` **7 项通过** |
| 8 | 每日问答 v2 | `home/today_together_card`、`daily_qa_*` | `LightInteractionsRepository` | `couple_daily_question/answer`、`couple_qa_events`，RPC `get_daily_question` / `submit_daily_answer` | `daily_qa_v2*` **全项目最密** |
| 9 | 问答"双方答完才可见" | 同上 | — | RLS `daily_answers_unlocked`（服务端强制） | `daily_qa_late_answer_test` |
| 10 | 日历 + 纪念日 + 周期记录 | `anniversaries/anniversaries_screen` | 内联 Supabase | `calendar_events`、`anniversaries`、`cycle_records` | `calendar_screen_test` 10+ 项 |
| 11 | 计划（共同编辑） | `timeline/timeline_screen` | `SupabasePlansNotesRepository` | `plans` + Realtime | `plans_notes_write_test` 等 |
| 12 | 随记（作者专属编辑） | 同上 | 同上 | `notes` + Realtime | 同上 |
| 13 | 评论 + 单层回复 | `entry_comments_section` | `fetchComments` / `createComment` | `entry_comments` | `entry_comments_section_test` |
| 14 | Bucket List | `memories/bucket_list_screen` | `MemoriesRepository` | `couple_bucket_items` | `memories_test` |
| 15 | 时光信箱（定时解锁） | `memories/time_letters_screen` | 同上 | `couple_time_letters` + `open_time_letter` RPC（服务端判时） | `memories_test` |
| 16 | 回忆时间轴 / 那年今日 | `memory_timeline_screen`、`on_this_day` | `fetchTimeline` | RPC `get_memory_timeline` | `on_this_day_test` |
| 17 | 年度报告 | `longterm/annual_report_screen` | `SupabaseLongTermRepository` | RPC `get_annual_report` | `longterm_test` |
| 18 | 节日 | `longterm/festival_screen` | 同上 | RPC `get_upcoming_festivals` | `longterm_test` |
| 19 | 站内通知（含去重） | `notifications/notifications_screen` | `SupabaseNotificationsRepository` | `notifications` + DB 唯一约束 | `notifications_screen_test` |
| 20 | 搜索（纯本地） | `search/memory_search_screen` | `MemorySearch`（纯函数） | 无网络 | `memory_search_test` |
| 21 | 数据导出（明文） | `settings/data_export_screen` | `MemoryExportBuilder` | 多表分页 + RPC `export_memory_bundle` | `data_export_test` |
| 22 | 加密备份（导出） | `settings/secure_export_screen` | `SecureBackupCodec` AES-GCM + Argon2id | 本地文件 | `secure_backup_test` |
| 23 | 账号删除 | `account_security_screen` | `AppController.deleteAccount` → Edge `delete-account` | `account_deletion_requests` + `prepare_account_deletion` | `account_security` 相关 |
| 24 | 恢复邮箱 | `account_security_screen` | `requestRecoveryEmailChange` | `private.account_recovery_email_challenges` + Edge `send-recovery-email-otp` | `recovery_email_delivery_test`、`recovery_email_sql_test` |
| 25 | 周期记录隐私共享开关 | `privacy_settings_screen` | `setCycleSharingEnabled` | `cycle_records` + `can_read_partner_cycle_record` | `cycle_record_test` |
| 26 | 同步健康面板 | `settings/sync_health_screen` | `WriteOutbox.entries()` | 本地 | `sync_health_test` 4 项 |
| 27 | 本地优先（计划/随记首页） | 时间轴 | `CachingPlansNotesRepository` | SharedPreferences | `plans_notes_local_first_test` 7 项 |

### 2.2 部分完成

| 功能 | 完成度 | 缺什么 |
| --- | --- | --- |
| **推送通知** | 站内 100%，推送 0% | `notify-dispatch` 只有 README；无 FCM；无厂商通道。`user_push_tokens` 能存，无处可发 |
| **提醒 / 日历提醒** | 数据层有 `CalendarEntryType.reminder` | `LocalNotificationService` 只有 `show()`，**无 `zonedSchedule`**，关掉 App 不会提醒 |
| **本地优先写入** | 仅 plans/notes create + 封面上传 + 草稿 | 无本地 DB；评论/QA/Bucket/信箱离线即失败；无 connectivity 自动重放 |
| **备份** | 导出 100%，**恢复 0%** | 无 import/restore 路径（`export_flow.dart:65-66` 明说） |
| **评论幂等** | 每日问答有（内存 Map） | plan/note 评论无客户端 id；QA 的内存 Map 进程重启失效 |
| **多空间** | 支持"退出→重建" | 不支持多空间并存/切换（可能是有意） |
| **实时同步** | plans/notes/calendar/comments 已订阅 | `anniversaries`/`notifications`/`memories` 表**未见 publication 迁移** |

### 2.3 只有 UI（无真实数据链）

| 项 | 证据 | 说明 |
| --- | --- | --- |
| `wishlist/wishlist_screen.dart` | 全文仅一行注释 | 空壳 |
| `profile/profile_screen.dart` | 遗留占位 | 已由 `settings/profile_screen.dart` 取代 |
| `notify-dispatch` 目录 | 只有 README（自述"没有可执行实现"） | 不是 UI，但同样"只有壳" |
| 锁屏/通知预览开关 | `notificationPreviewEnabled` 仅存本地偏好 | 无推送则无实际效果 |

> 说明：本项目"纯 UI 假功能"极少 —— 绝大多数页面都有真实 Supabase 调用。这比第一轮担心的要好。

### 2.4 存在缺陷

| # | 功能 | 缺陷 | 证据 | 严重度 |
| --- | --- | --- | --- | --- |
| D1 | Outbox | 5 次失败后**静默删除**用户文本 | `write_outbox.dart:306-311` | 🔴 |
| D2 | Outbox | 超 200 条从头部静默丢弃 | `:229-231` | 🔴 |
| D3 | Outbox | `flush()` 无互斥，并发覆盖 | 全文件无锁字段 | 🟠 |
| D4 | 协作 | 无任何冲突检测（LWW 覆盖） | 全仓无版本比较 | 🟠 |
| D5 | 评论 | plan/note 评论无幂等键，重复提交产生重复行 | `plans_notes_repository.dart:544-557` | 🟠 |
| D6 | 备份 | 有加密导出，**无恢复** | `export_flow.dart:65-66` | 🔴（产品语义） |
| D7 | 媒体缓存 | 磁盘字节无 TTL/版本戳，同路径换图后仍返回旧图 | `media_cache.dart:278-289` | 🟡 |
| D8 | 发布失败文案 | 离线被提示为"这条记录已被更新，请刷新后重试" | `:29-33` | 🟡 |
| D9 | 通知生成 | `generate_anniversary_notifications` 失败静默返回 0 | `notifications_repository.dart:185-190` | 🟡 |
| D10 | 快照 | 只缓存首页，离线无法翻页且无"仅缓存"提示 | `:619-666` | 🟡 |
| D11 | 性能 | 首页粒子 10→70（7 倍），离屏探针 26–65ms/frame | `ambient_effect.dart`、`ambient_background3_test` 实测 | 🟠（待真机） |
| D12 | 构建 | `gradle.properties` 堆内存 8G→3G，可能 OOM | `git diff` | 🟡 |
| D13 | 仓库卫生 | `lib/` `test/` 内散落 10+ `.dsh-ops-update-*.lock`，根目录 10+ `.log` 与临时脚本 | `git status` | 🟡 |
| D14 | 文档 | CLAUDE.md 与实际严重不符（7 表 vs 27 表） | — | 🟠 |

### 2.5 未验证（NOT VERIFIED / BLOCKED）

| 项 | 状态 | 原因 |
| --- | --- | --- |
| 远端 Supabase schema 是否等于 v035 | **NOT VERIFIED** | 禁止连库 |
| Realtime publication 是否覆盖 anniversaries/notifications/memories | **NOT VERIFIED** | 需查远端 `pg_publication_tables` |
| `plans`/`notes` 的 tombstone SELECT 策略最终形态 | **NOT VERIFIED** | 两次迁移语义冲突 |
| 双账号 A/B 读写/同时改/删/退出 | **BLOCKED** | 无双设备双账号 |
| 推送真实送达 | **BLOCKED** | 无 FCM / 厂商账号 |
| 弱网恢复端到端一致性 | **BLOCKED** | — |
| Outbox 并发 flush 覆盖的实际时序 | **NOT VERIFIED** | 需注入延迟复现 |
| 首页 70 粒子的真机 FPS | **NOT VERIFIED** | 探针为离屏渲染 |
| golden 是否依赖固定随机种子 | **NOT VERIFIED** | 未逐行核 `buildAmbientParticles` 的 Random |

---

## 三、当前最严重的五项技术风险（交付要求之 6）

### R1 🔴 "备份不可恢复" —— 隐私承诺与产品语义的裂缝

用户付出密码成本导出了 `.syjbackup`（AES-256-GCM + Argon2id），App 却**没有导入路径**。
- 影响：一旦用户误删数据 / 退出空间 / 换机，加密备份是一堆无法解读的字节。
- 更糟的是 UI 用"备份"一词，会让用户以为有救。
- 证据：`lib/features/settings/export_flow.dart:65-66` 原文 "the app has no restore path"。

### R2 🔴 离线写入会静默丢失用户内容

- Outbox 覆盖极窄（仅 plans/notes create），评论、QA、Bucket、信箱、心情离线即失败。
- 即便在覆盖范围内，第 5 次失败或第 201 条会被**静默删除**，只有 `debugPrint`。
- 没有死信队列、没有"待同步内容"视图、没有导出残留草稿。
- 证据：`write_outbox.dart:229-231, 306-311`；`LOCAL_FIRST_ARCHITECTURE_AUDIT.md` §2.3。

### R3 🟠 双人并发无冲突检测，且部分表可能根本收不到实时推送

- 同时编辑同一 plan → last-write-wins，先写方无感知。
- 代码对 `anniversaries` / `notifications` / `members` 都调了 `.stream()`，但仓库内**找不到这些表的 `alter publication` 迁移**。若远端未手工补，表现为"对方改了我不刷新"。
- 证据：`DUAL_USER_SYNC_AUDIT.md` §2.2、§3。

### R4 🟠 UI 2.3.1 的视觉升级带来未量化的性能与提交完整性风险

- 首页粒子 3/5/2 → 6/42/22（**70 片**），每片新增 veins path + edge stroke；离屏探针 `milkyWay` 已 65ms/frame。
- 性能探针**只 print 不断言**，掉帧不会被 CI 拦。
- 15 个已跟踪修改**依赖 3 个未跟踪 Dart 文件 + 1 个 691KB PNG**，若只提交已跟踪部分会得到编译失败/缺图的提交。
- 证据：`UNCOMMITTED_CHANGES_REVIEW.md` §1.6、§2。

### R5 🟠 文档与仓库卫生已偏离到"会误导后续决策"的程度

- `CLAUDE.md` 记载 7 表 / 3 测试 / 4 模块，实际 27 表 / 83 测试 / 11 模块。任何 AI 或新成员按文档工作都会犯结构性错误。
- `lib/`、`test/` 内混入 10+ `.dsh-ops-update-*.lock`；根目录 10+ `.log`、`_patch_today*.py`、`whitelist...patch`。说明有工具往源码目录写状态文件。
- 证据：`git status`、`CLAUDE.md` 全文。

> 说明：第 6 项候选"推送未部署"未被列入前五，因为它是**已知且被明确标记为 BLOCKED 的缺口**，而 R1–R5 是"看起来正常但实际会出事"的类型。

---

## 四、审计的元结论

1. **工程质量高于产品文档所呈现的水平**：RLS 收口、软删、幂等键、AAD、Argon2id、缓存 scope 隔离，这些都是有经验的实现，不是草稿。
2. **产品叙事高于工程事实**："本地优先""备份""提醒"三个词在当前实现里都只兑现了一部分。
3. **最大风险不在代码质量，在"承诺与实现的差额"**：R1 和 R2 都是"用户以为安全，实际不安全"。
4. **本轮的验证边界必须被承认**：所有 ✅ 都是"代码与 SQL 层设计通过"，没有一条是真机双账号跑通。R3 中的 Realtime 缺口尤其可能是一个"代码写了但从来没生效过"的功能。

---

## 五、下一阶段

详见 [NEXT_PHASE_ROADMAP.md](NEXT_PHASE_ROADMAP.md)：十项任务、优先级、依赖关系。

**本轮结束，暂停等待审核。未开始任何功能开发。**
