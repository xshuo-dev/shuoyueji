-- v0.7.0 每日问答：无限期补答 + 修改自己的答案
--
-- 产品规则：
--   * 只有「已经存在原始题目记录」的历史日期才可补答；不自动生成历史题目。
--   * 任意历史日期都可以补答；不再要求「对方已作答」。
--   * 双方都有有效答案后，由既有 daily_answers_unlocked 规则解锁。
--   * 本人可以修改自己的答案，包括解锁之后；不能修改对方答案。
--   * 未解锁前，任何 RPC 都不返回对方答案正文。
--
-- 安全边界（不改变）：
--   * 不新增表、不改答案表结构、不改 RLS、不增加 authenticated 的写权限。
--   * 答案写入仍然只通过 security-definer RPC。
--   * 不把答案表加入 Realtime publication；事件仍只发到 couple_qa_events。
--   * 题库 365 道不修改。
--
-- 幂等：可重复执行（函数 create or replace；旧的三参历史分页函数会被替换）。

begin;

-- 允许「仍在该空间中、但空间只有 1 人」的成员读取自己的数据；
-- 是否可补答/解锁由 space_ready 单独判断，避免异常空间直接抛 not-member。
create or replace function public.is_active_space_member(
  p_couple_space_id uuid,
  p_profile_id uuid default auth.uid()
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.is_active_profile(p_profile_id)
    and exists (
      select 1
      from public.couple_memberships memberships
      join public.couple_spaces spaces
        on spaces.id = memberships.couple_space_id
      where memberships.couple_space_id = p_couple_space_id
        and memberships.profile_id = p_profile_id
        and memberships.status = 'active'
        and memberships.left_at is null
        and spaces.status = 'active'
        and spaces.closed_at is null
    );
$$;

revoke all on function public.is_active_space_member(uuid, uuid) from public, anon, authenticated;

-- ════════════════════════════════════════════════════════════════════
-- 1. 今日 / 往期题目：has_question / can_answer / can_edit / space_ready
-- ════════════════════════════════════════════════════════════════════
create or replace function public.get_daily_question(
  p_couple_space_id uuid,
  p_question_date date default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_today date := public.qa_today();
  v_day date := coalesce(p_question_date, v_today);
  v_active_count integer;
  v_space_ready boolean;
  v_question public.couple_daily_questions;
  v_prompt text;
  v_mine text;
  v_partner text;
  v_count integer := 0;
  v_unlocked boolean := false;
  v_partner_answered boolean := false;
  v_can_answer boolean := false;
  v_can_edit boolean := false;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_space_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;
  if v_day > v_today then
    raise exception 'question_date_in_future' using errcode = '22023';
  end if;

  select count(*) into v_active_count
  from public.couple_memberships cm
  where cm.couple_space_id = p_couple_space_id
    and cm.status = 'active'
    and cm.left_at is null;
  v_space_ready := v_active_count = 2;

  select * into v_question
  from public.couple_daily_questions q
  where q.couple_space_id = p_couple_space_id
    and q.question_date = v_day;

  -- 只对今天 / 昨天正常生成题目；更早的日期没有原始题目时保持「没有问答」。
  if v_question.question_id is null and v_day >= v_today - 1 then
    v_question := public.pick_daily_question(p_couple_space_id, v_day);
  end if;

  if v_question.question_id is null then
    return jsonb_build_object(
      'question_date', v_day,
      'has_question', false,
      'question_id', null,
      'prompt', null,
      'my_answer', null,
      'partner_answer', null,
      'unlocked', false,
      'answered_count', 0,
      'server_today', v_today,
      'is_today', v_day = v_today,
      'can_answer', false,
      'can_edit', false,
      'partner_answered', false,
      'space_ready', v_space_ready,
      'comment_count', 0,
      'has_comments', false
    );
  end if;

  select b.prompt into v_prompt
  from public.couple_question_bank b
  where b.id = v_question.question_id;

  select a.answer into v_mine
  from public.couple_daily_answers a
  where a.couple_space_id = p_couple_space_id
    and a.question_date = v_day
    and a.author_profile_id = v_uid;

  select count(distinct a.author_profile_id) into v_count
  from public.couple_daily_answers a
  join public.couple_memberships m
    on m.couple_space_id = a.couple_space_id
   and m.profile_id = a.author_profile_id
   and m.status = 'active'
   and m.left_at is null
  where a.couple_space_id = p_couple_space_id
    and a.question_date = v_day;

  select exists (
    select 1
    from public.couple_daily_answers a
    where a.couple_space_id = p_couple_space_id
      and a.question_date = v_day
      and a.author_profile_id = any (
        public.active_partner_profile_ids(p_couple_space_id)
      )
  ) into v_partner_answered;

  v_unlocked := public.daily_answers_unlocked(p_couple_space_id, v_day);

  if v_unlocked then
    select a.answer into v_partner
    from public.couple_daily_answers a
    where a.couple_space_id = p_couple_space_id
      and a.question_date = v_day
      and a.author_profile_id = any (
        public.active_partner_profile_ids(p_couple_space_id)
      )
    limit 1;
  end if;

  v_can_answer := v_space_ready
    and v_day <= v_today
    and not v_unlocked
    and v_mine is null;
  v_can_edit := v_space_ready
    and v_day <= v_today
    and v_mine is not null;

  return jsonb_build_object(
    'question_date', v_day,
    'has_question', true,
    'question_id', v_question.question_id,
    'prompt', v_prompt,
    'my_answer', v_mine,
    'partner_answer', v_partner,
    'unlocked', v_unlocked,
    'answered_count', v_count,
    'server_today', v_today,
    'is_today', v_day = v_today,
    'can_answer', v_can_answer,
    'can_edit', v_can_edit,
    'partner_answered', v_partner_answered,
    'space_ready', v_space_ready
  );
end;
$$;

revoke all on function public.get_daily_question(uuid, date) from public, anon;
grant execute on function public.get_daily_question(uuid, date) to authenticated;

-- ════════════════════════════════════════════════════════════════════
-- 2. 提交 / 修改答案
-- ════════════════════════════════════════════════════════════════════
create or replace function public.submit_daily_answer(
  p_couple_space_id uuid,
  p_question_date date,
  p_answer text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_today date := public.qa_today();
  v_answer text := btrim(coalesce(p_answer, ''));
  v_active_count integer;
  v_question public.couple_daily_questions;
  v_existing public.couple_daily_answers;
  v_unlocked_before boolean;
  v_unlocked boolean;
  v_count integer;
  v_partner_answered boolean := false;
  v_edited boolean := false;
  v_changed boolean := false;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_space_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;

  select count(*) into v_active_count
  from public.couple_memberships cm
  where cm.couple_space_id = p_couple_space_id
    and cm.status = 'active'
    and cm.left_at is null;
  if v_active_count <> 2 then
    raise exception 'space_not_ready' using errcode = 'P0001';
  end if;

  if p_question_date is null or p_question_date > v_today then
    raise exception 'answer_date_out_of_window' using errcode = '22023';
  end if;
  if char_length(v_answer) = 0 or char_length(v_answer) > 500 then
    raise exception 'invalid_answer_length' using errcode = '22001';
  end if;

  -- 同一对情侣同一天的提交串行化：双设备/重复点击不会产生重复记录，
  -- 也能保证第二个提交能看到第一个提交后的解锁状态。
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'daily_qa_answer:' || p_couple_space_id::text || ':' ||
      p_question_date::text,
      0
    )
  );

  select * into v_question
  from public.couple_daily_questions q
  where q.couple_space_id = p_couple_space_id
    and q.question_date = p_question_date;

  -- 今天 / 昨天允许正常生成；更早的日期必须已有原始题目记录。
  if v_question.question_id is null and p_question_date >= v_today - 1 then
    v_question := public.pick_daily_question(
      p_couple_space_id, p_question_date
    );
  end if;
  if v_question.question_id is null then
    raise exception 'question_not_found' using errcode = '22023';
  end if;

  select exists (
    select 1
    from public.couple_daily_answers a
    where a.couple_space_id = p_couple_space_id
      and a.question_date = p_question_date
      and a.author_profile_id = any (
        public.active_partner_profile_ids(p_couple_space_id)
      )
  ) into v_partner_answered;

  v_unlocked_before := public.daily_answers_unlocked(
    p_couple_space_id, p_question_date
  );

  select * into v_existing
  from public.couple_daily_answers a
  where a.couple_space_id = p_couple_space_id
    and a.question_date = p_question_date
    and a.author_profile_id = v_uid;

  v_edited := v_existing.id is not null;
  v_changed := v_existing.id is null or v_existing.answer is distinct from v_answer;

  -- 允许修改自己的答案，包括解锁之后；只写自己的行，不触碰对方答案。
  insert into public.couple_daily_answers (
    couple_space_id, question_date, question_id, author_profile_id, answer
  )
  values (
    p_couple_space_id, p_question_date, v_question.question_id, v_uid, v_answer
  )
  on conflict (couple_space_id, question_date, author_profile_id) do update
    set answer = excluded.answer,
        updated_at = pg_catalog.timezone('utc', pg_catalog.now());

  select count(distinct a.author_profile_id) into v_count
  from public.couple_daily_answers a
  join public.couple_memberships m
    on m.couple_space_id = a.couple_space_id
   and m.profile_id = a.author_profile_id
   and m.status = 'active'
   and m.left_at is null
  where a.couple_space_id = p_couple_space_id
    and a.question_date = p_question_date;

  v_unlocked := public.daily_answers_unlocked(
    p_couple_space_id, p_question_date
  );

  if v_changed then
    perform public.emit_couple_qa_event(
      p_couple_space_id, p_question_date, 'answer_submitted'
    );
  end if;
  if v_unlocked and not v_unlocked_before then
    perform public.emit_couple_qa_event(
      p_couple_space_id, p_question_date, 'answers_unlocked'
    );
  end if;

  return jsonb_build_object(
    'question_date', p_question_date,
    'answered_count', v_count,
    'unlocked', v_unlocked,
    'edited', v_edited,
    'changed', v_changed,
    'partner_answered', v_partner_answered,
    'server_today', v_today,
    'date_stale', p_question_date <> v_today
  );
end;
$$;

revoke all on function public.submit_daily_answer(uuid, date, text)
  from public, anon;
grant execute on function public.submit_daily_answer(uuid, date, text)
  to authenticated;

-- ════════════════════════════════════════════════════════════════════
-- 3. 单日详情
-- ════════════════════════════════════════════════════════════════════
create or replace function public.get_daily_qa_day(
  p_couple_space_id uuid,
  p_question_date date
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_today date := public.qa_today();
  v_active_count integer;
  v_space_ready boolean;
  v_question public.couple_daily_questions;
  v_prompt text;
  v_mine text;
  v_partner text;
  v_count integer := 0;
  v_unlocked boolean := false;
  v_partner_answered boolean := false;
  v_can_answer boolean := false;
  v_can_edit boolean := false;
  v_comment_count integer := 0;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_space_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;
  if p_question_date is null then
    raise exception 'question_date_required' using errcode = '22023';
  end if;
  if p_question_date > v_today then
    raise exception 'question_date_in_future' using errcode = '22023';
  end if;

  select count(*) into v_active_count
  from public.couple_memberships cm
  where cm.couple_space_id = p_couple_space_id
    and cm.status = 'active'
    and cm.left_at is null;
  v_space_ready := v_active_count = 2;

  select * into v_question
  from public.couple_daily_questions q
  where q.couple_space_id = p_couple_space_id
    and q.question_date = p_question_date;

  -- 只对今天 / 昨天补题；更早的空日期保持「当天没有问答」。
  if v_question.question_id is null and p_question_date >= v_today - 1 then
    v_question := public.pick_daily_question(
      p_couple_space_id, p_question_date
    );
  end if;

  if v_question.question_id is null then
    return jsonb_build_object(
      'question_date', p_question_date,
      'has_question', false,
      'is_today', p_question_date = v_today,
      'server_today', v_today,
      'unlocked', false,
      'answered_count', 0,
      'can_answer', false,
      'can_edit', false,
      'partner_answered', false,
      'space_ready', v_space_ready,
      'comment_count', 0,
      'has_comments', false
    );
  end if;

  select b.prompt into v_prompt
  from public.couple_question_bank b
  where b.id = v_question.question_id;

  select a.answer into v_mine
  from public.couple_daily_answers a
  where a.couple_space_id = p_couple_space_id
    and a.question_date = p_question_date
    and a.author_profile_id = v_uid;

  select count(distinct a.author_profile_id) into v_count
  from public.couple_daily_answers a
  join public.couple_memberships m
    on m.couple_space_id = a.couple_space_id
   and m.profile_id = a.author_profile_id
   and m.status = 'active'
   and m.left_at is null
  where a.couple_space_id = p_couple_space_id
    and a.question_date = p_question_date;

  select exists (
    select 1
    from public.couple_daily_answers a
    where a.couple_space_id = p_couple_space_id
      and a.question_date = p_question_date
      and a.author_profile_id = any (
        public.active_partner_profile_ids(p_couple_space_id)
      )
  ) into v_partner_answered;

  v_unlocked := public.daily_answers_unlocked(
    p_couple_space_id, p_question_date
  );

  if v_unlocked then
    select a.answer into v_partner
    from public.couple_daily_answers a
    where a.couple_space_id = p_couple_space_id
      and a.question_date = p_question_date
      and a.author_profile_id = any (
        public.active_partner_profile_ids(p_couple_space_id)
      )
    limit 1;
  end if;

  if public.qa_entry_comments_available() then
    execute
      'select count(*) from public.entry_comments c
        where c.couple_space_id = $1
          and c.entry_type = ''daily_question''
          and c.question_date = $2
          and c.deleted_at is null'
    into v_comment_count
    using p_couple_space_id, p_question_date;
  end if;

  v_can_answer := v_space_ready
    and p_question_date <= v_today
    and not v_unlocked
    and v_mine is null;
  v_can_edit := v_space_ready
    and p_question_date <= v_today
    and v_mine is not null;

  return jsonb_build_object(
    'question_date', p_question_date,
    'has_question', true,
    'question_id', v_question.question_id,
    'prompt', v_prompt,
    'my_answer', v_mine,
    'partner_answer', v_partner,
    'answered_count', v_count,
    'unlocked', v_unlocked,
    'is_today', p_question_date = v_today,
    'server_today', v_today,
    'can_answer', v_can_answer,
    'can_edit', v_can_edit,
    'partner_answered', v_partner_answered,
    'space_ready', v_space_ready,
    'comment_count', v_comment_count,
    'has_comments', v_comment_count > 0
  );
end;
$$;

revoke all on function public.get_daily_qa_day(uuid, date) from public, anon;
grant execute on function public.get_daily_qa_day(uuid, date) to authenticated;

-- ════════════════════════════════════════════════════════════════════
-- 4. 往期分页：待补答筛选 + 完整 pending_count
-- ════════════════════════════════════════════════════════════════════
-- 旧的三参签名先移除，避免与带默认值的四参函数在调用时产生歧义。
drop function if exists public.list_daily_qa_history_page(uuid, date, integer);

create or replace function public.list_daily_qa_history_page(
  p_couple_space_id uuid,
  p_before_date date default null,
  p_limit integer default 20,
  p_pending_only boolean default false
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_today date := public.qa_today();
  v_limit integer := least(greatest(coalesce(p_limit, 20), 1), 60);
  v_cursor date;
  v_active_count integer;
  v_space_ready boolean;
  v_pending_count integer := 0;
  v_items jsonb := '[]'::jsonb;
  v_has_more boolean := false;
  v_next_cursor date;
  v_comment_counts jsonb := '{}'::jsonb;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_space_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;

  v_cursor := coalesce(p_before_date, v_today);

  select count(*) into v_active_count
  from public.couple_memberships cm
  where cm.couple_space_id = p_couple_space_id
    and cm.status = 'active'
    and cm.left_at is null;
  v_space_ready := v_active_count = 2;

  -- 完整待补答总数：不受游标、分页和 pending 筛选影响。
  if v_space_ready then
    select count(*) into v_pending_count
    from public.couple_daily_questions q
    where q.couple_space_id = p_couple_space_id
      and q.question_date < v_today
      and not exists (
        select 1
        from public.couple_daily_answers a
        where a.couple_space_id = q.couple_space_id
          and a.question_date = q.question_date
          and a.author_profile_id = v_uid
      );
  end if;

  with active_members as (
    select cm.profile_id
    from public.couple_memberships cm
    where cm.couple_space_id = p_couple_space_id
      and cm.status = 'active'
      and cm.left_at is null
  ),
  day_answers as (
    select
      a.question_date,
      count(distinct a.author_profile_id)
        filter (where am.profile_id is not null) as active_answered
    from public.couple_daily_answers a
    left join active_members am on am.profile_id = a.author_profile_id
    where a.couple_space_id = p_couple_space_id
      and a.question_date < v_cursor
    group by a.question_date
  )
  select coalesce(
    jsonb_agg(row_to_json(entry)::jsonb order by entry.question_date desc),
    '[]'::jsonb
  )
  into v_items
  from (
    select
      q.question_date,
      q.question_id,
      b.prompt,
      mine.answer as my_answer,
      mine.answer is not null as my_answered,
      coalesce(da.active_answered, 0) as answered_count,
      (v_active_count = 2 and coalesce(da.active_answered, 0) = 2) as unlocked,
      case
        when v_active_count = 2 and coalesce(da.active_answered, 0) = 2
        then partner.answer
        else null
      end as partner_answer,
      (partner_any.author_profile_id is not null) as partner_answered,
      (
        v_space_ready
        and mine.answer is null
        and not (v_active_count = 2 and coalesce(da.active_answered, 0) = 2)
      ) as can_answer,
      (v_space_ready and mine.answer is not null) as can_edit
    from public.couple_daily_questions q
    join public.couple_question_bank b on b.id = q.question_id
    left join day_answers da on da.question_date = q.question_date
    left join lateral (
      select a.answer
      from public.couple_daily_answers a
      where a.couple_space_id = q.couple_space_id
        and a.question_date = q.question_date
        and a.author_profile_id = v_uid
      limit 1
    ) mine on true
    left join lateral (
      select a.answer
      from public.couple_daily_answers a
      where a.couple_space_id = q.couple_space_id
        and a.question_date = q.question_date
        and a.author_profile_id = any (
          public.active_partner_profile_ids(p_couple_space_id)
        )
      limit 1
    ) partner on true
    left join lateral (
      select a.author_profile_id
      from public.couple_daily_answers a
      where a.couple_space_id = q.couple_space_id
        and a.question_date = q.question_date
        and a.author_profile_id = any (
          public.active_partner_profile_ids(p_couple_space_id)
        )
      limit 1
    ) partner_any on true
    where q.couple_space_id = p_couple_space_id
      and q.question_date < v_cursor
      and (not p_pending_only or mine.answer is null)
    order by q.question_date desc
    limit v_limit + 1
  ) entry;

  if jsonb_array_length(v_items) > v_limit then
    v_has_more := true;
    v_items := v_items - v_limit;
  end if;
  if v_has_more and jsonb_array_length(v_items) > 0 then
    v_next_cursor := (v_items -> -1 ->> 'question_date')::date;
  end if;

  if jsonb_array_length(v_items) > 0 and public.qa_entry_comments_available() then
    execute
      'select coalesce(jsonb_object_agg(t.question_date::text, t.cnt), ''{}''::jsonb)
         from (select c.question_date, count(*) as cnt
                 from public.entry_comments c
                where c.couple_space_id = $1
                  and c.entry_type = ''daily_question''
                  and c.deleted_at is null
                  and c.question_date < $2
                group by c.question_date) t'
    into v_comment_counts
    using p_couple_space_id, v_cursor;

    select coalesce(jsonb_agg(
             x.i || jsonb_build_object(
               'comment_count', coalesce((v_comment_counts ->> (x.i ->> 'question_date'))::int, 0),
               'has_comments', coalesce((v_comment_counts ->> (x.i ->> 'question_date'))::int, 0) > 0
             ) order by x.ord
           ), '[]'::jsonb)
    into v_items
    from jsonb_array_elements(v_items) with ordinality as x(i, ord);
  end if;

  return jsonb_build_object(
    'server_today', v_today,
    'items', v_items,
    'has_more', v_has_more,
    'next_cursor', v_next_cursor,
    'page_size', v_limit,
    'pending_count', v_pending_count,
    'space_ready', v_space_ready
  );
end;
$$;

revoke all on function public.list_daily_qa_history_page(
  uuid, date, integer, boolean
) from public, anon;
grant execute on function public.list_daily_qa_history_page(
  uuid, date, integer, boolean
) to authenticated;

-- ════════════════════════════════════════════════════════════════════
-- 5. 月视图：可补答 / 可编辑 / 对方已答
-- ════════════════════════════════════════════════════════════════════
create or replace function public.list_daily_qa_month(
  p_couple_space_id uuid,
  p_month_start date default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_today date := public.qa_today();
  v_month_start date;
  v_month_end date;
  v_active_count integer;
  v_space_ready boolean;
  v_pending_count integer := 0;
  v_days jsonb;
  v_comment_by_date jsonb := '{}'::jsonb;
  v_day jsonb;
  v_days_out jsonb := '[]'::jsonb;
  v_count integer;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_space_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;

  v_month_start := pg_catalog.date_trunc(
    'month',
    coalesce(p_month_start, v_today)
  )::date;
  if v_month_start > pg_catalog.date_trunc('month', v_today)::date then
    v_month_start := pg_catalog.date_trunc('month', v_today)::date;
  end if;
  v_month_end := (v_month_start + interval '1 month')::date;

  select count(*) into v_active_count
  from public.couple_memberships cm
  where cm.couple_space_id = p_couple_space_id
    and cm.status = 'active'
    and cm.left_at is null;
  v_space_ready := v_active_count = 2;

  if v_space_ready then
    select count(*) into v_pending_count
    from public.couple_daily_questions q
    where q.couple_space_id = p_couple_space_id
      and q.question_date < v_today
      and not exists (
        select 1
        from public.couple_daily_answers a
        where a.couple_space_id = q.couple_space_id
          and a.question_date = q.question_date
          and a.author_profile_id = v_uid
      );
  end if;

  with active_members as (
    select cm.profile_id
    from public.couple_memberships cm
    where cm.couple_space_id = p_couple_space_id
      and cm.status = 'active'
      and cm.left_at is null
  ),
  day_answers as (
    select
      a.question_date,
      count(distinct a.author_profile_id)
        filter (where am.profile_id is not null) as active_answered
    from public.couple_daily_answers a
    left join active_members am on am.profile_id = a.author_profile_id
    where a.couple_space_id = p_couple_space_id
      and a.question_date >= v_month_start
      and a.question_date < v_month_end
    group by a.question_date
  )
  select coalesce(
    jsonb_agg(row_to_json(entry)::jsonb order by entry.question_date),
    '[]'::jsonb
  )
  into v_days
  from (
    select
      q.question_date,
      coalesce(da.active_answered, 0) as answered_count,
      (v_active_count = 2 and coalesce(da.active_answered, 0) = 2) as unlocked,
      (mine.answer is not null) as my_answered,
      (partner_any.author_profile_id is not null) as partner_answered,
      (
        v_space_ready
        and mine.answer is null
        and not (v_active_count = 2 and coalesce(da.active_answered, 0) = 2)
        and q.question_date <= v_today
      ) as can_answer,
      (v_space_ready and mine.answer is not null) as can_edit
    from public.couple_daily_questions q
    left join day_answers da on da.question_date = q.question_date
    left join lateral (
      select a.answer
      from public.couple_daily_answers a
      where a.couple_space_id = q.couple_space_id
        and a.question_date = q.question_date
        and a.author_profile_id = v_uid
      limit 1
    ) mine on true
    left join lateral (
      select a.author_profile_id
      from public.couple_daily_answers a
      where a.couple_space_id = q.couple_space_id
        and a.question_date = q.question_date
        and a.author_profile_id = any (
          public.active_partner_profile_ids(p_couple_space_id)
        )
      limit 1
    ) partner_any on true
    where q.couple_space_id = p_couple_space_id
      and q.question_date >= v_month_start
      and q.question_date < v_month_end
  ) entry;

  if public.qa_entry_comments_available() and jsonb_array_length(v_days) > 0 then
    execute
      'select coalesce(jsonb_object_agg(d.key, d.cnt), ''{}''::jsonb)
         from (
           select c.question_date::text as key, count(*) as cnt
           from public.entry_comments c
           where c.couple_space_id = $1
             and c.entry_type = ''daily_question''
             and c.deleted_at is null
             and c.question_date >= $2
             and c.question_date < $3
           group by c.question_date
         ) d'
    into v_comment_by_date
    using p_couple_space_id, v_month_start, v_month_end;
  end if;

  for v_day in select value from pg_catalog.jsonb_array_elements(v_days)
  loop
    v_count := coalesce(
      (v_comment_by_date ->> (v_day ->> 'question_date'))::integer,
      0
    );
    v_days_out := v_days_out || pg_catalog.jsonb_build_array(
      v_day || pg_catalog.jsonb_build_object(
        'comment_count', v_count,
        'has_comments', v_count > 0
      )
    );
  end loop;

  return jsonb_build_object(
    'server_today', v_today,
    'month_start', v_month_start,
    'month_end', v_month_end,
    'days', v_days_out,
    'pending_count', v_pending_count,
    'space_ready', v_space_ready
  );
end;
$$;

revoke all on function public.list_daily_qa_month(uuid, date) from public, anon;
grant execute on function public.list_daily_qa_month(uuid, date) to authenticated;

-- ════════════════════════════════════════════════════════════════════
-- 6. 首页：待补答数量
-- ════════════════════════════════════════════════════════════════════
create or replace function public.get_today_together(
  p_couple_space_id uuid,
  p_headline_date date default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_server_today date := public.qa_today();
  v_today date := coalesce(p_headline_date, v_server_today);
  v_active_count integer;
  v_space_ready boolean;
  v_misses integer;
  v_partner_misses integer;
  v_my_mood jsonb;
  v_partner_mood jsonb;
  v_question jsonb;
  v_qa_pending jsonb;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_space_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;
  if p_headline_date is not null and p_headline_date > v_server_today then
    raise exception 'headline_date_in_future' using errcode = '22023';
  end if;

  select count(*) into v_active_count
  from public.couple_memberships cm
  where cm.couple_space_id = p_couple_space_id
    and cm.status = 'active'
    and cm.left_at is null;
  v_space_ready := v_active_count = 2;

  select count(*) into v_misses
  from public.couple_misses m
  where m.couple_space_id = p_couple_space_id
    and m.recipient_profile_id = v_uid
    and m.seen_at is null;

  select count(*) into v_partner_misses
  from public.couple_misses m
  where m.couple_space_id = p_couple_space_id
    and m.sender_profile_id = v_uid
    and m.created_at > pg_catalog.timezone('utc', pg_catalog.now()) - interval '1 day';

  select to_jsonb(m) into v_my_mood
  from public.couple_moods m
  where m.couple_space_id = p_couple_space_id
    and m.author_profile_id = v_uid
    and m.mood_date = v_today;

  select to_jsonb(m) into v_partner_mood
  from public.couple_moods m
  where m.couple_space_id = p_couple_space_id
    and m.author_profile_id <> v_uid
    and m.mood_date = v_today
    and m.visibility = 'shared'
    and m.author_profile_id = any (
      public.active_partner_profile_ids(p_couple_space_id)
    )
  limit 1;

  begin
    v_question := public.get_daily_question(p_couple_space_id, v_today);
  exception
    when others then
      v_question := null;
  end;

  if v_space_ready then
    select jsonb_build_object(
      'count', count(*),
      'partner_answered_count', count(*) filter (
        where exists (
          select 1
          from public.couple_daily_answers pa
          where pa.couple_space_id = q.couple_space_id
            and pa.question_date = q.question_date
            and pa.author_profile_id = any (
              public.active_partner_profile_ids(p_couple_space_id)
            )
        )
      )
    )
    into v_qa_pending
    from public.couple_daily_questions q
    where q.couple_space_id = p_couple_space_id
      and q.question_date < v_today
      and not exists (
        select 1
        from public.couple_daily_answers a
        where a.couple_space_id = q.couple_space_id
          and a.question_date = q.question_date
          and a.author_profile_id = v_uid
      );
  end if;

  return jsonb_build_object(
    'date', v_today,
    'server_today', v_server_today,
    'unread_misses', v_misses,
    'misses_sent_last_day', v_partner_misses,
    'my_mood', v_my_mood,
    'partner_mood', v_partner_mood,
    'daily_question', v_question,
    'daily_qa_pending', coalesce(
      v_qa_pending,
      jsonb_build_object('count', 0, 'partner_answered_count', 0)
    )
  );
end;
$$;

revoke all on function public.get_today_together(uuid, date) from public, anon;
grant execute on function public.get_today_together(uuid, date) to authenticated;

commit;
