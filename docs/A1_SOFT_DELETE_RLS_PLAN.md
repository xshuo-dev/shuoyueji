# 计划 / 随记软删除 RLS 修复草案

状态：仅草案。未修改 `supabase/migrations/`，未对本地或云端数据库执行任何变更。
日期：2026-10-22

## 1. 问题与根因

现象：删除计划或随记时，客户端把 `deleted_at` 更新为当前时间，PostgREST 返回
`42501 new row violates row-level security policy`。此前为规避失败，客户端已移除
删除入口，菜单只保留「恢复为想做 / 编辑」。

根因：PostgreSQL 的 `UPDATE` 在 RLS 下会同时校验两件事：

1. 旧行能通过 `UPDATE ... USING` 策略；
2. 更新后的新行能通过该表的 `SELECT` 策略（以及 `WITH CHECK`）。

当前策略（`supabase/migrations/20260603120000_restrict_shared_reads_to_active_couple.sql`）：

```sql
create policy "plans_select_active_couple" on public.plans
  for select to authenticated
  using (deleted_at is null and public.is_active_couple_member(couple_space_id));

create policy "notes_select_active_couple" on public.notes
  for select to authenticated
  using (deleted_at is null and public.is_active_couple_member(couple_space_id));
```

软删除写入 `deleted_at = now()` 后，新行必然不再满足 `deleted_at is null`，
即使 `UPDATE` 策略匹配也会失败。这与 2026-06-06 日历事件、周期记录遇到的
问题完全一致；当时的修复方式是允许作者看到自己的已删除行。

已有先例：

- `supabase/migrations/20260606133009_fix_calendar_events_soft_delete_rls.sql`
- `supabase/migrations/20260606143204_fix_cycle_records_soft_delete_rls.sql`

客户端查询已全部显式过滤 `deleted_at is null`（首页、时间线、控制器实时订阅），
因此「作者可见自己的已删除行」不会让已删除内容重新出现在 UI 中。

## 2. 推荐方案（A：沿用既有先例，只放宽 SELECT）

优点：改动最小，与日历/周期记录行为一致；无需 SECURITY DEFINER，不扩大权限面；
删除仍保持作者本人可操作。缺点：策划删除入口若对另一半开放，对方删除会失败
（因为新行的 `created_by` 仍是原作者，不是当前用户）。

```sql
begin;

drop policy if exists "plans_select_active_couple" on public.plans;
create policy "plans_select_active_couple"
  on public.plans
  for select
  to authenticated
  using (
    public.is_active_couple_member(couple_space_id)
    and (
      deleted_at is null
      or created_by = auth.uid()
    )
  );

drop policy if exists "notes_select_active_couple" on public.notes;
create policy "notes_select_active_couple"
  on public.notes
  for select
  to authenticated
  using (
    public.is_active_couple_member(couple_space_id)
    and (
      deleted_at is null
      or author_profile_id = auth.uid()
    )
  );

commit;
```

说明：

- 计划：`plans_update_active_couple` 允许任一活动成员更新，但软删除后的新行只有
  原作者能通过 SELECT，因此实际上软删除为「作者本人」；客户端删除入口也只对
  作者展示，语义一致。
- 随记：`notes_update_active_couple_author` 本就限作者，放宽后完全对齐。
- 不新增表、不新增列、不影响插入与更新策略、不影响实时订阅的可见行集合
  （订阅端仍按 `deleted_at is null` 过滤）。

回滚（恢复 2026-06-03 版本的严格 SELECT）：

```sql
begin;

drop policy if exists "plans_select_active_couple" on public.plans;
create policy "plans_select_active_couple"
  on public.plans
  for select
  to authenticated
  using (
    deleted_at is null
    and public.is_active_couple_member(couple_space_id)
  );

drop policy if exists "notes_select_active_couple" on public.notes;
create policy "notes_select_active_couple"
  on public.notes
  for select
  to authenticated
  using (
    deleted_at is null
    and public.is_active_couple_member(couple_space_id)
  );

commit;
```

## 3. 备选方案（B：SECURITY DEFINER RPC）

若希望「任意一方都能删除共同内容」，或希望 SELECT 策略保持绝对严格，可新增
`soft_delete_plan(uuid)` / `soft_delete_note(uuid)`：

- 函数内校验 `auth.uid()`、目标行属于当前活动空间、调用者是否为作者（或按产品
  规则允许双方）；
- `security definer set search_path = public`，全部对象写全名；
- `revoke all from public, anon`，仅 `grant execute to authenticated`；
- 由 RPC 写入 `deleted_at`，绕过 RLS 但对调用者做显式校验。

代价：新增服务端逻辑与授权面，需要单独的权限矩阵测试。当前 UI 是作者专属菜单，
方案 A 已足够，因此推荐 A。

## 4. 应用侧配套（同样待批准后执行）

- 恢复计划/随记的「删除」菜单项与二次确认，仅作者可见；
- 删除失败时保留条目并提示，不做乐观移除；
- 若计划带图片，先软删除元数据，再异步清理 Storage 对象（不能先删图导致坏引用）；
- 不把 `service_role` 或密钥放入客户端。

## 5. 验收清单（批准后在本地独立库执行）

1. 作者软删除计划/随记：返回 204/200，无 42501；
2. 对方账号查询：看不到已删除行；
3. 作者账号查询（不加过滤）：能看到自己的已删除行；App UI 仍不显示；
4. 非成员 / 跨空间 ID：更新 0 行或被 RLS 拒绝；
5. 实时订阅：对方不收到可见的删除后内容，作者刷新后列表一致；
6. 回滚 SQL 执行后立即恢复原行为；
7. 全程不接触生产库，不在日志中打印 token/URL。

## 6. 需要用户授权

- 是否执行该策略变更（本地测试库 / 云端生产库分别授权）；
- 计划是否允许双方删除，还是仅作者删除（影响选 A 或 B）；
- 批准后再恢复客户端删除入口。
