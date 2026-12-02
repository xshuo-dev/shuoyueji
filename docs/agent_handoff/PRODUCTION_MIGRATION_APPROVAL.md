# 生产迁移审批包（Phase C-Security 重签）

日期：2026-10-26
状态：**EXECUTED / PASS（仅这两份迁移）**
执行记录：`docs/agent_handoff/PHASE_C_PRODUCTION_EXECUTION.md`

本轮隐私审计修改了两个待执行迁移，因此**此前审批包中的所有 SHA-256 均作废**。生产写操作仅按本文件范围执行。

## 1. 执行范围（仅此两项，按顺序）

| 顺序 | 文件 | 新 SHA-256 | 本地/预演 | 生产 |
|---|---|---|---|---|
| 1 | `supabase/migrations/20261026100000_v030_comment_threads.sql` | `867534c8250a3761331b1c4d7c1d6417782758e5bfdfaff36ea2ed9c00222249` | PASS | **已应用** |
| 2 | `supabase/migrations/20261026130000_v030_notifications.sql` | `1d4060e0bc1d6582c3bdeef11e170ed209199fbfc6a433364d93d97767a3d434` | PASS | **已应用** |

生产项目：`jkkwbguoslsndjepcrlw`（Tokyo）
生产台账：**43/43**（本轮仅增加 `20261026100000`、`20261026130000`）。

## 2. 本轮隐私修复带来的语义变化

### 评论线程
- 父评论软删除**不再级联删除/隐藏其他用户的回复**。
- 父评论 tombstone 显示“这条评论已删除”；其下回复继续显示。
- 新回复不能指向已删除父评论（触发器拒绝）。
- 客户端 API 现在会取回 tombstone 以构建占位与回复树；正文由触发器 redact 为 `[deleted]`。
- 已删除根评的回复保留 `parent_comment_id`，不会产生孤儿数据删除。

### 通知
- 评论/回复通知**不再复制评论正文**到 `notifications.body`。
- 删除评论不会在通知表/Android 通知中留下原文摘要。
- 历史通知只保留类型、actor、目标 ID 与通用标题。
- 正文预览设置仍存在，但评论正文已不在通知存储中。

## 3. 影响对象与数据安全

- `entry_comments`：仅新增列/索引/函数/触发器/策略；不删除/不改写现有行（17 条真实评论保留）。
- 新增 notifications 四张表；不触碰既有业务表数据。
- 无 `DELETE FROM`、`TRUNCATE`、`DROP TABLE`、`db reset`。
- 现有生产 17 条评论中已删除为 0；不会暴露历史 deleted 正文。
- 迁移后客户端软删除会 redact 正文，属不可逆内容删除（依赖备份恢复原文）。

## 4. 备份（未变）

目录：`F:\between-us-backups\20261026_phase_c`（仓库外）

| 文件 | 大小 | SHA-256 |
|---|---:|---|
| `prod_schema_all.sql` | 196,780 | `f89eac047a47c23dddd424cd07c2aa8b68b95a8a4d8129731246024ccbb25c33` |
| `prod_schema.sql` | 184,416 | `c90c569de7f1b791e30ead9d519a6659dd8e986471d765064bed1ac24fee67d4` |
| `prod_data_public.sql` | 36,655 | `e00f155503761baaadaebd6c913448570bdf68a2a5ee08c647b5e729740e7446` |

限制：public schema/data；不含 auth.users、storage 对象（迁移不触碰这些对象）。

## 5. 预演结果（生产结构克隆库，2026-10-26）

- 评论迁移：PASS，历史评论 17 条保留；
- 通知迁移：PASS，通知表/策略/触发器/publication 建立；
- 级联触发器已不存在（`cascade_entry_comment_delete` 计数 0）；
- 根评论删除后：body `[deleted]`，子回复仍 active、parent 保留；
- 通知 body 为空（不复制评论正文）；
- 内部通知 helper 的 authenticated EXECUTE = false；
- REST/Realtime 隐私专项已验证（见 `COMMENT_DELETION_PRIVACY_AUDIT.md`）。

## 6. 风险与失败恢复

- ADD COLUMN/索引会短暂锁表；生产 17 评论/12 计划/16 随记，预计秒级。
- 评论迁移失败：事务回滚，原策略/数据保留。
- 评论成功、通知失败：评论线程保留；通知事务回滚；可重试通知迁移。
- 全量回滚：恢复 public 备份；redact 后的评论正文不可逆，需备份。
- 生产执行前需再次确认哈希与台账。

## 7. 执行前审批清单

- [ ] 批准这两个新 SHA-256 的具体迁移
- [ ] 确认接受 tombstone 显示与父删除保留回复的产品语义
- [ ] 确认接受评论/回复通知不保存正文摘要
- [ ] 确认备份仅为 public schema/data 的限制
- [ ] 确认低峰窗口与隔离测试账号 smoke
- [ ] 授权执行 `supabase db push --linked`

**当前授权：未获得。生产零写入。**
