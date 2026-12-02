# 生产环境只读审计报告（Phase C）

> **Phase C-Security 更新：** 两份迁移已修改，旧 SHA-256 作废。
> 新哈希：
> - comment_threads: `867534c8250a3761331b1c4d7c1d6417782758e5bfdfaff36ea2ed9c00222249`
> - notifications: `1d4060e0bc1d6582c3bdeef11e170ed209199fbfc6a433364d93d97767a3d434`
> 变更：父评论删除保留回复；评论/回复通知不保存正文。
> 最新审批包：`PRODUCTION_MIGRATION_APPROVAL.md`；隐私报告：`COMMENT_DELETION_PRIVACY_AUDIT.md`。

日期：2026-10-26 14:00（Asia/Shanghai）
项目：烁悦纪 / Between-Us
生产项目：`jkkwbguoslsndjepcrlw`（Northeast Asia / Tokyo）
审计结论：**生产结构可接受增量迁移；尚未执行任何生产写操作。**

## 1. Git / 工程

| 项 | 值 |
|---|---|
| 分支 | `master` |
| HEAD | `9348729 docs(notifications): mark anniversary scheduling as partial` |
| 未提交改动 | 本轮修改的 Flutter/Android/迁移/文档（见最终交付报告）；历史未跟踪资料保留 |
| Flutter | 3.47.3 / Dart 3.13.3 |
| applicationId | `com.peakvision.between_us` |
| 正式签名 | `android/key.properties` 存在；证书 SHA-256 `61277bce57e38eb049dc525d5ea2b62247099279070ec27ceacb949c0f315b75` |
| 现有候选 APK | `release-delivery\ShuoYueJi-Notifications-Release-Candidate.apk`（0.3.5+4015，本轮前构建） |

## 2. Supabase 连接与迁移台账

- `supabase projects list` 显示唯一 linked 项目为 `between-us` / `jkkwbguoslsndjepcrlw` / Tokyo。未连接其他项目。
- `supabase migration list --linked`：**41 个迁移已应用**（最新 `20261025120000`）。
- 待应用：
  1. `20261026100000_v030_comment_threads.sql`
  2. `20261026130000_v030_notifications.sql`

## 3. 生产结构只读检查

通过 `supabase db dump --linked`（只读）生成 schema 与数据备份，在隔离库恢复并审查。

生产 `public` 表共 21 张；关键表结构：

- `entry_comments`：旧结构，只有 `id/couple_space_id/entry_type/entry_id/author_profile_id/body/created_at/deleted_at`；
  **没有** `parent_comment_id`、`reply_to_profile_id`。
- 不存在 `notifications`、`notification_preferences`、`user_push_tokens`、`notification_delivery_logs`。
- 评论旧 RLS：
  - select：active couple + `deleted_at is null`；
  - insert：author = auth.uid + active couple；
  - update：author only。
- `plans` / `notes` / `anniversaries` / `couple_memberships` 等现有结构完整。
- `supabase_realtime` publication 存在，包含现有业务表；尚未包含 notifications。

生产数据量（来自备份 COPY 行数）：

| 表 | 行数 |
|---|---:|
| profiles | 4 |
| couple_spaces | 2 |
| couple_memberships | 4 |
| plans | 12 |
| notes | 16 |
| entry_comments | 17（全部 parent 为空） |
| anniversaries | 5 |
| calendar_events | 11 |
| 其他情侣业务表 | 0–20 |

**结论：** 迁移前不存在需要删除/重建的历史评论；17 条评论将保留为根评论。

## 4. 迁移安全性审查

### 4.1 评论线程迁移

- 仅 `ALTER TABLE ADD COLUMN` 两列 + 部分索引；
- 新增/替换函数：`is_entry_owner`、`validate_entry_comment_target`、`guard_entry_comment_update`；
- 无级联删除函数：父评论删除只标记根评论，回复保留（Phase C-Security 修复）。
- 替换 SELECT 策略（允许 tombstone，客户端过滤；正文 delete 时 redact）；
- 替换 UPDATE 策略为“作者或条目创建者软删”；
- 新触发器均 `SECURITY DEFINER` + `SET search_path = ''`；
- 不删除评论/照片/笔记/计划/情侣关系。

### 4.2 通知迁移

- 新增 4 张表；不修改既有业务表数据；
- 幂等键 `(recipient_profile_id,dedupe_key)`；
- 内部 helper `REVOKE EXECUTE`，触发器仍可执行；
- 通知 SELECT/UPDATE RLS 限制本人；
- 依赖评论线程迁移的两列（生产必须先应用评论迁移）；
- Realtime publication 添加 notifications。

### 4.3 隔离预演发现并修复的问题

首次在“生产结构克隆库”执行通知迁移时发现：

- 迁移中 `REVOKE ... create_partner_notification(...)` 位于函数创建之前；
- 在已有本地库重复执行时被掩盖；在全新库会 **`function does not exist` 并整体回滚**。

已修复：把所有内部函数 REVOKE 移到函数创建完成之后。
修复后迁移 SHA-256（Phase C-Security 前值）：`da46a598…69aa5`；
最终隐私修复后的通知迁移为 `1d4060e0bc1d6582c3bdeef11e170ed209199fbfc6a433364d93d97767a3d434`，见最新审批包。
随后在克隆库重新预演通过。

## 5. 备份（已生成，未提交 Git）

目录（仓库外）：`F:\between-us-backups\20261026_phase_c`

| 文件 | 大小 | SHA-256 |
|---|---:|---|
| `prod_schema_all.sql` | 196,780 B | `F89EAC047A47C23DDDD424CD07C2AA8B68B95A8A4D8129731246024CCBB25C33` |
| `prod_schema.sql` | 184,416 B | `C90C569DE7F1B791E30EAD9D519A6659DD8E986471D765064BED1AC24FEE67D4` |
| `prod_data_public.sql` | 36,655 B | `E00F155503761BAAADAEBD6C913448570BDF68A2A5EE08C647B5E729740E7446` |

备份已通过隔离恢复：schema 21 张 public 表；业务数据行数与备份 COPY 行数一致（comments 17、plans 12、notes 16、profiles 4、spaces 2、members 4、anniversaries 5）。
备份文件位于仓库外，未提交 Git。

## 6. 隔离迁移预演

克隆库：`between_us_rehearsal`（本地 Docker PostgreSQL，从生产 schema + public data 恢复）。

结果：

- 评论线程迁移：成功，耗时约 **0.14s**；
- 通知迁移（修复后）：成功，耗时约 **0.15s**；
- 历史数据行数迁移前后一致；
- `entry_comments` 新列存在；17 条历史评论 `parent_comment_id` 全为空；
- 通知 4 表、9 条策略、3 个关键触发器存在；
- publication 已加入 notifications；
- 内部 `create_partner_notification` 的 authenticated EXECUTE = false；
- `generate_anniversary_notifications` authenticated EXECUTE = true（有意保留）；
- 模拟真实账号在克隆库评论/回复：生成 comment/reply 通知，未产生自身通知；事务回滚不污染数据。

预演环境说明：克隆库没有生产 `auth.users` 与原有 `supabase_realtime` publication；预演时补了最小 auth stub 与 publication，属于隔离模拟，不影响生产结论。

## 7. 风险 / 门禁

1. **未获生产迁移授权** → 不得执行 `supabase db push`。
2. 生产现有 17 条真实评论/照片/笔记必须保留；备份已完成。
3. 评论 SELECT 策略会从“过滤 tombstone”改为“可读 tombstone（正文 redact）”；旧客户端仍过滤 `deleted_at`。
4. 通知迁移依赖评论迁移；顺序错误会失败。
5. 迁移表中的 ALTER TABLE 会短暂持有表锁；当前表数据量小，预计秒级，但生产执行仍应在低活跃窗口。
6. 迁移不包含任何 Edge Function/Cron 部署；纪念日定时调度、远程推送仍是后续独立审批项。

## 8. 审计结论

**PRECHECK PASS（只读）/ PRODUCTION WRITE BLOCKED（等待具体审批）。**
迁移 SQL 已在生产结构克隆库预演通过；未对生产执行任何写操作。

证据文件：
- 备份：上述仓库外目录
- 预演日志：`dist\rehearsal_comment.log`、`dist\rehearsal_notifications3.log`
- 迁移审批包：`docs/agent_handoff/PRODUCTION_MIGRATION_APPROVAL.md`
