# 计划/随记评论线程升级 · 生产迁移审批包（2026-10-26）

> **已被 Phase C-Security 重签取代。**
> 新 SHA-256：`867534c8250a3761331b1c4d7c1d6417782758e5bfdfaff36ea2ed9c00222249`
> 变更：父评论删除不再级联回复；恢复 tombstone + 回复树 UI。
> 生产执行以 `PRODUCTION_MIGRATION_APPROVAL.md` 为准；旧哈希作废。

状态：**已实现并本地验证；生产数据库尚未迁移，等待授权。**
授权边界：本文只描述变更与执行/回滚方案，未对生产执行任何写操作。

## 1. 迁移文件

| 项 | 值 |
|---|---|
| 文件 | `supabase/migrations/20261026100000_v030_comment_threads.sql` |
| SHA-256 | `66277a85ed0ccf59e1f0fe6aea60eb42f1c14a0bfcb84eba8f3770deed2d8a73` |
| 类型 | 纯增量：新增列/索引/函数/触发器/策略调整 |
| 依赖 | 先有 `20261025120000_v030_entry_comments.sql`（生产已于 2026-10-25 应用） |

## 2. 数据库结构变更

在既有 `public.entry_comments` 上：

- 新增 `parent_comment_id uuid references entry_comments(id) on delete set null`
- 新增 `reply_to_profile_id uuid references profiles(id) on delete set null`
- 新增部分索引 `entry_comments_parent_idx`
- 新增 `public.is_entry_owner(text, uuid, uuid)`（security definer，判断 plan 创建者 / note 作者）
- 替换 `validate_entry_comment_target()`：校验评论目标属于同一情侣空间、回复父级必须是同一笔记/计划下的根评论、作者必须等于 `auth.uid()`（服务端/无 JWT 时不强制）、trim 内容、长度 1–1000
- 新增 `guard_entry_comment_update()`：内容/作者/父级/归属不可变；只允许 `deleted_at` 从 null 置为非 null；删除时正文改为 `[deleted]`；禁止恢复已删除评论
- 新增 `cascade_entry_comment_delete()`：删除根评论时同一软删除级联到其回复
- 替换 SELECT 策略 `entry_comments_read_active_members`：允许 active couple 成员读取 tombstone（供 UPDATE RETURNING / Realtime 删除同步）；Flutter 端过滤已删除行
- 替换 UPDATE 策略为 `entry_comments_soft_delete_author_or_owner`：评论作者 **或** 笔记/计划创建者可软删除；WITH CHECK 要求 `deleted_at IS NOT NULL`
- Realtime publication 已在 `20261025120000` 中启用，本迁移无需再改
- 既有评论行默认 `parent_comment_id=null`，视为根评论；不重写正文/作者/时间

### 删除规则

| 操作者 | 可删自己的评论 | 可删对方在自己笔记下的评论 | 可删对方笔记下的评论 |
|---|---|---|---|
| 评论作者 | 是 | 不适用（不是条目所有者） | 否 |
| 笔记/计划创建者 | 是 | 是 | 是（仅自己创建的条目下所有评论） |
| 其他成员 | 仅自己的 | 否 | 否 |

父评论被删除：根评论与全部回复同时 `deleted_at`，正文均为 `[deleted]`；客户端全部隐藏，不产生孤儿回复。

## 3. 影响分析

- 现有数据：不删除、不改写既有评论；新列可空。
- 旧客户端：仍可正常读取/发送普通评论（插入不携带新字段）；旧版本看不到回复/内嵌 UI。
- 新客户端：未执行本迁移时，普通评论仍可用；回复、笔记创建者删除对方评论会失败（数据库拒绝/列不存在），因此**新 APK 必须在迁移执行后再发布**。
- 安全：删除权限在数据库层强制；禁止改作者/正文/父级/笔记归属；跨笔记伪造父级被触发器拒绝；非成员读写被 RLS 拒绝。
- Realtime：现有 publication 已包含 `entry_comments`；tombstone 可投递，客户端过滤并刷新计数。
- 风险：SELECT 策略允许同空间成员读取 tombstone（正文已 redacted）；如需更严格可改为 RPC-only 读取，但会增加客户端复杂度。

## 4. 执行前检查清单（生产）

- [ ] 项目 ref 确认为 `jkkwbguoslsndjepcrlw`（东京）
- [ ] `supabase migration list --linked` 确认当前 41/41，最新 `20261025120000`
- [ ] 对数据库做迁移前全量备份（schema + data dump），记录 SHA-256/时间
- [ ] 确认 `entry_comments` 当前行数（应保持迁移前后一致；本迁移不修改既有行）
- [ ] 确认无需 Storage 变更（本迁移不触碰 Storage）
- [ ] 选择低活跃时间窗；旧客户端无需强制升级
- [ ] 批准后执行 `supabase db push --linked`
- [ ] 仅读复核：两列/索引/函数/3 策略/2 触发器存在；历史评论行数不变
- [ ] 仅读验证：`parent_comment_id` 全部为 NULL（既有数据），`reply_to_profile_id` 同样
- [ ] 再用隔离测试账号做评论/回复/删除权限 smoke（不得用真实情侣账号自动写）

### 备份命令（仓库外目录，示例）

```powershell
$dir = "F:\between-us-backups\20261026_comment_threads"
supabase db dump --linked -f "$dir\schema_pre_threads.sql"
supabase db dump --linked --data-only --use-copy -f "$dir\data_pre_threads.sql"
Get-FileHash "$dir\*.sql" -Algorithm SHA256
```

## 5. 本地验证记录（已执行）

- 迁移已应用到本地 Docker Supabase；列/索引/函数/策略/触发器存在。
- SQL 模拟（psql + `request.jwt.claims`，事务内 rollback）：
  - 根评论插入成功；回复写入 `parent_comment_id` / `reply_to_profile_id` 成功。
  - 跨笔记父评论 → `invalid_parent_comment` 拒绝。
  - 条目创建者删除对方根评论 → UPDATE 1；级联回复 deleted + 正文 `[deleted]`。
  - 评论作者删除自己的评论 → UPDATE 1。
  - 条目创建者删除自己随记下对方评论 → UPDATE 1。
  - 非条目所有者尝试删除对方评论 → UPDATE 0（RLS 不变）。
  - 尝试修改评论正文 → `entry_comment_immutable` 拒绝。
  - 非成员读取评论 → 0 行；非成员插入 → RLS 拒绝。
- Flutter：`entry_comments_section_test` 4 用例（空态/折叠展开/回复模式与父级、删除入口权限）+ 模型解析测试全部通过；全量 **625 PASS**；`flutter analyze` 干净。
- 模拟器实测：计划与随记卡片内嵌评论、回复显示“A 回复 B”、回复写库（parent/reply 正确）；截图见 `docs/agent_handoff/comment_upgrade_evidence/`。

## 6. 回滚方案（仅在获批且确有需要时执行）

1. 首选：用迁移前全量 dump 恢复到维护窗口（会丢失迁移后新增评论）。
2. 仅撤本迁移（确认无新客户端使用回复后）：

```sql
begin;
drop policy if exists entry_comments_soft_delete_author_or_owner on public.entry_comments;
drop trigger if exists entry_comments_cascade_delete on public.entry_comments;
drop trigger if exists entry_comments_guard_update on public.entry_comments;
drop function if exists public.cascade_entry_comment_delete();
drop function if exists public.guard_entry_comment_update();
drop function if exists public.is_entry_owner(text, uuid, uuid);
alter table public.entry_comments drop column if exists reply_to_profile_id;
alter table public.entry_comments drop column if exists parent_comment_id;
drop index if exists public.entry_comments_parent_idx;

drop policy if exists entry_comments_read_active_members on public.entry_comments;
create policy entry_comments_read_active_members
  on public.entry_comments for select to authenticated
  using (public.is_active_couple_member(couple_space_id, auth.uid()) and deleted_at is null);

drop policy if exists entry_comments_soft_delete_author_or_owner on public.entry_comments;
create policy entry_comments_update_own
  on public.entry_comments for update to authenticated
  using (author_profile_id = auth.uid())
  with check (author_profile_id = auth.uid());
commit;
```

注意：
- 旧 `validate_entry_comment_target` 函数需用 `20261025120000` 中的定义恢复（或恢复备份）。
- 已删除评论正文已被 redact 为 `[deleted]`，回滚无法恢复原文；需用备份。
- 回滚前导出新增列/评论数据。

## 7. 审批清单

- [ ] 批准执行 `20261026100000_v030_comment_threads.sql`
- [ ] 确认已完成第 4 节备份并记录哈希
- [ ] 接受 tombstone 可读 + 正文 redacted 的删除策略
- [ ] 接受父评论删除时级联隐藏全部回复
- [ ] 指定执行窗口与执行人
- [ ] 迁移完成后授权构建/分发 0.3.4 APK

当前状态：**LOCAL DEV PASS / PRODUCTION MIGRATION BLOCKED（等待授权）**。
