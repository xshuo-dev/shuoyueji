-- v0.6.5 每日问答：允许「对方已作答、自己漏写」时补写
--
-- 背景：
--   现网规则只允许今天 / 昨天作答；一旦过了昨天，漏写的一方再也无法补写，
--   而先写的一方会一直停在「等 TA 写完」，双方都看不到彼此答案。
--
-- 本迁移只改三个函数的作答窗口，不新增表、不改 RLS、不改已解锁规则：
--   * 今天 / 昨天：保持原行为，双方都可以写（含改自己的答案）。
--   * 更早的日期：仅当「对方（当前活跃伴侣）已经作答、自己还没作答」时开放补写。
--   * 补写成功后，answered_count 达到 2，仍由既有 daily_answers_unlocked 规则解锁，
--     双方看到彼此答案。
--
-- 隐私：
--   * 只判断「对方是否作答」，不返回未解锁答案正文；can_answer 不泄露内容。
--   * 不改变 answers_already_unlocked（解锁后不能再改）语义。
--
-- 幂等性：可重复执行。

begin;

-- ════════════════════════════════════════════════════════════════════
-- 1. 今日 / 往期题目：把「对方已作答」纳入 can_answer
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
  v_question public.couple_daily_questions;
  v_prompt text;
  v_mine text;
  v_partner text;
  v_count integer;
  v_unlocked boolean;
  v_partner_answered boolean := false;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_couple_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;
  if v_day > v_today then
    raise exception 'question_date_in_future' using errcode = '22023';
  end if;

  v_question := public.pick_daily_question(p_couple_space_id, v_day);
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

  return jsonb_build_object(
    'question_date', v_day,
    'question_id', v_question.question_id,
    'prompt', v_prompt,
    'my_answer', v_mine,
    'partner_answer', v_partner,
    'unlocked', v_unlocked,
    'answered_count', v_count,
    'server_today', v_today,
    'is_today', v_day = v_today,
    -- 今天 / 昨天照常开放；更早的日期只有「对方已写、自己没写」时补写。
    'can_answer', v_day <= v_today
      and not v_unlocked
      and (v_day >= v_today - 1 or v_partner_answered)
  );
end;
$$;

revoke all on function public.get_daily_question(uuid, date) from public, anon;
grant execute on function public.get_daily_question(uuid, date) to authenticated;

-- ════════════════════════════════════════════════════════════════════
-- 2. 提交答案：允许对方已作答的往期补写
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
  v_question public.couple_daily_questions;
  v_existing public.couple_daily_answers;
  v_unlocked_before boolean;
  v_unlocked boolean;
  v_count integer;
  v_partner_answered boolean := false;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_couple_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;

  if p_question_date is not null then
    select exists (
      select 1
      from public.couple_daily_answers a
      where a.couple_space_id = p_couple_space_id
        and a.question_date = p_question_date
        and a.author_profile_id = any (
          public.active_partner_profile_ids(p_couple_space_id)
        )
    ) into v_partner_answered;
  end if;

  -- 今天 / 昨天开放；更早的日期仅在对方已作答时补写。
  if p_question_date is null
     or p_question_date > v_today
     or (p_question_date < v_today - 1 and not v_partner_answered) then
    raise exception 'answer_date_out_of_window' using errcode = '22023';
  end if;
  if char_length(v_answer) = 0 or char_length(v_answer) > 500 then
    raise exception 'invalid_answer_length' using errcode = '22001';
  end if;

  v_question := public.pick_daily_question(p_couple_space_id, p_question_date);
  v_unlocked_before := public.daily_answers_unlocked(
    p_couple_space_id, p_question_date
  );

  select * into v_existing
  from public.couple_daily_answers a
  where a.couple_space_id = p_couple_space_id
    and a.question_date = p_question_date
    and a.author_profile_id = v_uid;
  if v_existing.id is not null and v_unlocked_before then
    raise exception 'answers_already_unlocked' using errcode = 'P0001';
  end if;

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

  perform public.emit_couple_qa_event(
    p_couple_space_id, p_question_date, 'answer_submitted'
  );
  if v_unlocked and not v_unlocked_before then
    perform public.emit_couple_qa_event(
      p_couple_space_id, p_question_date, 'answers_unlocked'
    );
  end if;

  return jsonb_build_object(
    'question_date', p_question_date,
    'answered_count', v_count,
    'unlocked', v_unlocked,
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
-- 3. 单日详情：与今日接口保持同一套作答窗口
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
  v_question public.couple_daily_questions;
  v_prompt text;
  v_mine text;
  v_partner text;
  v_count integer;
  v_unlocked boolean;
  v_partner_answered boolean := false;
  v_comment_count integer := 0;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_couple_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;
  if p_question_date is null then
    raise exception 'question_date_required' using errcode = '22023';
  end if;
  if p_question_date > v_today then
    raise exception 'question_date_in_future' using errcode = '22023';
  end if;

  select * into v_question
  from public.couple_daily_questions q
  where q.couple_space_id = p_couple_space_id
    and q.question_date = p_question_date;

  -- 只对今天/昨天补题；更早的空日期保持「当天没有问答」，不伪造历史。
  if v_question.question_id is null and p_question_date >= v_today - 1 then
    v_question := public.pick_daily_question(p_couple_space_id, p_question_date);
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
      'comment_count', 0,
      'has_comments', false
    );
  end if;

  select count(*) into v_active_count
  from public.couple_memberships cm
  where cm.couple_space_id = p_couple_space_id
    and cm.status = 'active'
    and cm.left_at is null;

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

  v_unlocked := v_active_count = 2 and v_count = 2;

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
    'can_answer', p_question_date <= v_today
      and not v_unlocked
      and (p_question_date >= v_today - 1 or v_partner_answered),
    'comment_count', v_comment_count,
    'has_comments', v_comment_count > 0
  );
end;
$$;

revoke all on function public.get_daily_qa_day(uuid, date) from public, anon;
grant execute on function public.get_daily_qa_day(uuid, date) to authenticated;

commit;
