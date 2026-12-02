# 纪念日提醒调度方案（Phase C）

状态：**未实现生产调度 / 需要审批**
现有实现：客户端打开消息中心时调用 `generate_anniversary_notifications()` RPC，幂等生成 7 天内提醒。
问题：用户不打开 App 就不会生成，**不属于可靠定时提醒**。

## 1. 平台能力选择

优先级：

1. **Supabase Cron（pg_cron）**：数据库内每日定时执行，维护成本最低，不需要额外服务。
2. Supabase Scheduled Edge Function：若项目 Cron 不使用 pg_cron，可用定时器调用 Edge Function；需要部署/密钥。
3. 外部 Cron 调用受保护 RPC：仅在以上不可用时考虑；不推荐增加外部依赖。

生产部署任何方案均需审批；本轮未部署 Cron/Edge Function。

## 2. 推荐方案：pg_cron + 全空间函数

现 RPC 依赖 `auth.uid()`，只服务当前用户；需要新增仅服务端可执行的全空间函数。

拟新增函数（不提交生产执行）：

```sql
create or replace function public.generate_all_anniversary_notifications()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_count integer := 0;
  v_row record;
  v_next date;
begin
  for v_row in
    select a.id, a.couple_space_id, a.title, a.date, m.profile_id
    from public.anniversaries a
    join public.couple_memberships m
      on m.couple_space_id = a.couple_space_id
     and m.status = 'active'
    left join public.notification_preferences p
      on p.profile_id = m.profile_id
    where coalesce(p.anniversaries_enabled, true)
  loop
    -- 与现有 RPC 相同的“下一次发生日期”与 7 天窗口计算；
    -- 2/29 按当年/次年当月最后一天安全处理。
    -- insert ... on conflict (recipient_profile_id, dedupe_key) do nothing;
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$$;

revoke all on function public.generate_all_anniversary_notifications()
  from public, anon, authenticated;
-- 只由 cron 的 postgres 角色或 service_role 调用
```

Cron 建议（UTC 01:15，即中国时间 09:15）：

```sql
create extension if not exists pg_cron;

select cron.schedule(
  'shuoyueji-anniversary-daily',
  '15 1 * * *',
  $$select public.generate_all_anniversary_notifications();$$
);
```

## 3. 时区

- 项目现有 `anniversaries.date` 为日期，没有用户时区字段；当前按 UTC 日期计算。
- 中国情侣建议以 `Asia/Shanghai` 的“当天”计算；若生产数据库时区为 UTC，需在函数中显式使用 `timezone('Asia/Shanghai', now())::date` 或在 Edge Function 中换算。
- 迁移前需要确认：双方跨时区时以谁的时区为准；本轮没有用户时区数据，不能擅自假设。
- 建议产品层固定“情侣空间时区”（默认 Asia/Shanghai）后再启用。

## 4. 幂等/偏好

- 继续使用 `anniversary:<anniversary_id>:<year>` 去重键；
- 尊重 `notification_preferences.anniversaries_enabled`（默认 true）；
- 不重复生成；Provider 推送层也要使用 delivery_logs 唯一键去重；
- 纪念日只生成站内通知；本轮不接远程推送，因此仍不会唤醒进程。

## 5. 审批需要的变更

1. 新增全空间函数；
2. 启用 `pg_cron`（若未启用）；
3. 新增每日 Cron 任务；
4. 时区定义；
5. 低峰时段与回滚（`cron.unschedule`）。

**部署影响分析：** 每日一次全空间扫描；按当前用户/纪念日规模（4 profiles、5 anniversaries）开销极小；随规模增长需分页/限流。失败任务需监控。

## 6. 当前状态

| 项 | 状态 |
|---|---|
| 客户端 RPC 幂等生成 | PASS（本地） |
| 服务端可靠每日调度 | **BLOCKED（未部署，需审批）** |
| 时区定义 | **未确定（需要用户确认）** |
| 推送唤醒 | 未接远程推送，无法唤醒终止进程 |
