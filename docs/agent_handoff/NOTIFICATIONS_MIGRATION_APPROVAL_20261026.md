# 消息通知数据库迁移审批包（2026-10-26）

> **已被 Phase C-Security 重签取代。**
> 新 SHA-256：`1d4060e0bc1d6582c3bdeef11e170ed209199fbfc6a433364d93d97767a3d434`
> 变更：评论/回复通知不再复制评论正文；旧哈希作废。
> 生产执行以 `PRODUCTION_MIGRATION_APPROVAL.md` 为准。

状态：**已实现并本地验证；生产未执行，等待明确授权。**
未对生产数据库执行任何写操作。

## 1. 迁移文件与依赖

| 顺序 | 文件 | SHA-256 |
|---|---|---|
| 1（前置） | `supabase/migrations/20261026100000_v030_comment_threads.sql` | `66277a85ed0ccf59e1f0fe6aea60eb42f1c14a0bfcb84eba8f3770deed2d8a73` |
| 2（本迁移） | `supabase/migrations/20261026130000_v030_notifications.sql` | `da46a59807ac7cf48987aa2e2aa4c30324494c9b6724c7e4288f63b25e769aa5` |

> 注：该哈希为本轮修复“REVOKE 在函数创建之前导致全新库回滚”后的版本；
> 生产以 `PRODUCTION_MIGRATION_APPROVAL.md` 为准。

**必须先应用评论线程迁移**：通知触发器读取 `entry_comments.parent_comment_id` 与 `reply_to_profile_id`，否则创建评论通知会失败。

## 2. 结构变更

新增四张表：

- `notifications`：recipient/actor/type/target/title/body/dedupe_key/read_at；唯一约束 `(recipient_profile_id, dedupe_key)`；已加入 Realtime publication。
- `notification_preferences`：push/comments/replies/plans/anniversaries 开关，按 profile 一行。
- `user_push_tokens`：token 唯一、profile/space/platform/last_seen/revoked_at。
- `notification_delivery_logs`：notification + token 唯一，服务端专用，记录 pending/sent/failed/skipped 和 attempts。

新增函数：

- `notification_partner(space, actor)`：返回另一 active 成员。
- `create_partner_notification(...)` / `create_notification_for(...)`：仅触发器使用的 security definer 写入函数；已 REVOKE 客户端 EXECUTE，防止 RPC 伪造。
- `notify_plan_created/updated`、`notify_note_created/updated`、`notify_entry_comment`：业务事件触发器。
- `generate_anniversary_notifications()`：客户端可调用的幂等 RPC（7 天内纪念日提醒，按 recipient+年份去重）。
- `guard_notification_update()`：只允许把 `read_at` 从 null 改为非 null，禁止改收件人/内容/发送者。
- `revoke_tokens_on_membership_end()`：成员离开时撤销该空间 token。

触发器：plans/notes 创建与变更、entry_comments 插入、couple_memberships 离开。

RLS：

- notifications：只能读/更新自己的、同 active 情侣空间的行；客户端无 INSERT/DELETE 权限。
- notification_preferences：仅自己。
- user_push_tokens：仅自己，且插入要求 active 成员。
- notification_delivery_logs：无 anon/authenticated 权限，仅 service role/服务端访问。

幂等：业务事件唯一键 `plan-created:<id>`、`comment:<id>`、`reply:<id>`、`anniversary:<id>:<year>` 等；重复触发器写 `ON CONFLICT DO NOTHING`。

## 3. 影响分析

- 不修改既有 plans/notes/entry_comments/anniversaries 表结构。
- 新增表与函数，旧客户端不受影响；新客户端在迁移前打开消息中心会显示错误态（不会崩溃）。
- 触发器在每次 plan/note/comment 写入时插入通知；单次写入开销很小，已有目标索引。
- 不删除历史数据；不覆盖已有 profile/space。
- 推送投递未包含在迁移内：通知持久化与 FCM 发送解耦，需另行部署 Edge Function 并提供凭据。
- 解除情侣关系后：notifications SELECT/INSERT 受 active 成员限制；token 触发器撤销；dispatcher 仍需运行时校验成员状态。

## 4. 本地验证（已执行）

- 本地迁移应用成功；四表/函数/触发器/策略存在。
- 计划创建 → 对方收到 `plan_created` 通知。
- 评论 → 条目创建者收到 `comment`；回复 → 被回复者收到 `reply`；自己操作不通知自己。
- 计划连续更新两次 → 同一幂等键只保留 1 条通知。
- 非成员读取 0 行、插入被 RLS 拒绝。
- 用户不能读/更新对方通知；正文/收件人字段被 guard 拒绝；自己的已读更新可用。
- 非成员无法写 token；成员离开后 token `revoked_at` 置位。
- 纪念日 RPC 生成通知，重复调用不重复插入。
- 内部 helper 的客户端 EXECUTE 已撤销（直接 RPC 返回 permission denied），触发器仍正常写入。

## 5. 生产执行前检查

- [ ] 用户明确授权执行数据库迁移
- [ ] 确认项目 ref `jkkwbguoslsndjepcrlw`（东京）
- [ ] 确认生产台账 41/41；先应用评论线程迁移，再应用本迁移
- [ ] 执行前全量备份并记录 SHA-256/时间
- [ ] 记录 `entry_comments`/`plans`/`notes`/`anniversaries` 行数
- [ ] 低活跃时间窗执行 `supabase db push --linked`
- [ ] 只读复核四表、函数、触发器、策略、Realtime publication
- [ ] 隔离测试账号 smoke（不得用真实情侣账号自动写入）
- [ ] Edge Function/FCM 凭据就绪后再宣称系统推送完成

备份示例：

```powershell
$dir = "F:\between-us-backups\20261026_notifications"
supabase db dump --linked -f "$dir\schema_pre.sql"
supabase db dump --linked --data-only --use-copy -f "$dir\data_pre.sql"
Get-FileHash "$dir\*.sql" -Algorithm SHA256
```

## 6. 回滚方案

1. 首选：恢复迁移前全量 dump（会丢失迁移后新建通知/token）。
2. 仅撤本迁移（先导出 notifications/device 数据）：

```sql
begin;
drop trigger if exists entry_comments_notify on public.entry_comments;
drop trigger if exists plans_notify_created on public.plans;
drop trigger if exists plans_notify_updated on public.plans;
drop trigger if exists notes_notify_created on public.notes;
drop trigger if exists notes_notify_updated on public.notes;
drop trigger if exists couple_memberships_revoke_push_tokens on public.couple_memberships;
drop trigger if exists couple_memberships_revoke_push_tokens_delete on public.couple_memberships;
drop function if exists public.notify_entry_comment();
drop function if exists public.notify_plan_created();
drop function if exists public.notify_plan_updated();
drop function if exists public.notify_note_created();
drop function if exists public.notify_note_updated();
drop function if exists public.generate_anniversary_notifications();
drop function if exists public.revoke_tokens_on_membership_end();
drop function if exists public.guard_notification_update();
drop function if exists public.create_notification_for(uuid,uuid,uuid,text,text,uuid,text,text,text,uuid);
drop function if exists public.create_partner_notification(uuid,uuid,text,text,uuid,text,text,text,uuid);
drop function if exists public.notification_partner(uuid,uuid);
drop table if exists public.notification_delivery_logs;
drop table if exists public.user_push_tokens;
drop table if exists public.notification_preferences;
drop table if exists public.notifications;
alter publication supabase_realtime drop table public.notifications;
commit;
```

注意：`drop table notifications` 会丢失已生成通知，执行前必须导出；父评论迁移（20261026100000）保持独立，不随本迁移回滚。

## 7. 审批

- [ ] 批准按顺序应用两个迁移
- [ ] 确认备份完成并记录哈希
- [ ] 确认推送服务另行阻塞，不将本迁移视为推送完成
- [ ] 迁移后授权构建/分发新的通知 APK
