begin;

-- 每日恋爱问答 P0 加固
-- 1. 删除空间只允许受信任的服务端路径执行。
-- 2. 题目选择仅由受控的 definer RPC 内部调用，并验证成员与日期。
-- 3. 每日边界统一为 Asia/Shanghai（北京时间 00:00）。
-- 4. 解锁只认可当前两名活跃成员的答案，退出成员/历史作者不能触发解锁。
-- 5. RLS 只允许读取当前活跃伴侣的答案，历史作者答案不因解锁而暴露。

create or replace function public.qa_today()
returns date
language sql
stable
security definer
set search_path = ''
as $$
  select pg_catalog.timezone('Asia/Shanghai', pg_catalog.now())::date;
$$;

revoke all on function public.qa_today() from public;
revoke all on function public.qa_today() from anon;
revoke all on function public.qa_today() from authenticated;

comment on function public.qa_today() is
  'Server-authoritative Daily QA calendar day in Asia/Shanghai.';

-- delete_closed_space 仍可由 accept_couple_invite 的 definer 调用；
-- 但不能再由任意 authenticated 客户端凭空间 UUID 直接触发。
revoke all on function public.delete_closed_space(uuid) from public;
revoke all on function public.delete_closed_space(uuid) from anon;
revoke all on function public.delete_closed_space(uuid) from authenticated;
grant execute on function public.delete_closed_space(uuid) to service_role;

comment on function public.delete_closed_space(uuid) is
  'Hard-deletes a closed space. Trusted server/internal cleanup only; not exposed to authenticated clients.';

-- Both answers are submitted => partner row becomes readable (server truth).
-- Active count must be exactly two and both answer authors must be those two
-- active members. A former member's historical answer never unlocks a day.
create or replace function public.daily_answers_unlocked(
  p_couple_space_id uuid,
  p_question_date date
)
returns boolean
language sql
security definer
set search_path = ''
as $$
  with active_members as (
    select cm.profile_id
    from public.couple_memberships cm
    where cm.couple_space_id = p_couple_space_id
      and cm.status = 'active'
      and cm.left_at is null
  ),
  active_answers as (
    select distinct a.author_profile_id
    from public.couple_daily_answers a
    join active_members m on m.profile_id = a.author_profile_id
    where a.couple_space_id = p_couple_space_id
      and a.question_date = p_question_date
  )
  select public.is_active_couple_member(p_couple_space_id)
    and (select count(*) from active_members) = 2
    and (select count(*) from active_answers) = 2;
$$;

revoke all on function public.daily_answers_unlocked(uuid, date) from public;
revoke all on function public.daily_answers_unlocked(uuid, date) from anon;
grant execute on function public.daily_answers_unlocked(uuid, date)
  to authenticated;

drop policy if exists couple_daily_answers_read_unlocked
  on public.couple_daily_answers;
create policy couple_daily_answers_read_unlocked
  on public.couple_daily_answers
  for select
  to authenticated
  using (
    public.is_active_couple_member(couple_space_id)
    and (
      author_profile_id = auth.uid()
      or (
        public.daily_answers_unlocked(couple_space_id, question_date)
        and author_profile_id = any (
          public.active_partner_profile_ids(couple_space_id)
        )
      )
    )
  );

-- Internal selector. Existing historical rows are returned unchanged; new
-- rows can only be created for today or yesterday (Asia/Shanghai). Direct
-- client execution is removed; get_daily_question/submit_daily_answer call it
-- as SECURITY DEFINER.
create or replace function public.pick_daily_question(
  p_couple_space_id uuid,
  p_question_date date
)
returns public.couple_daily_questions
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_today date := public.qa_today();
  v_existing public.couple_daily_questions;
  v_question_id uuid;
  v_count integer;
  v_offset integer;
begin
  if p_couple_space_id is null or p_question_date is null then
    raise exception 'question_date_required' using errcode = '22023';
  end if;

  select * into v_existing
  from public.couple_daily_questions q
  where q.couple_space_id = p_couple_space_id
    and q.question_date = p_question_date;
  if found then
    return v_existing;
  end if;

  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_couple_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;
  if p_question_date < v_today - 1 or p_question_date > v_today then
    raise exception 'question_date_out_of_window' using errcode = '22023';
  end if;

  select count(*) into v_count
  from public.couple_question_bank b
  where b.active;
  if v_count = 0 then
    raise exception 'question_bank_empty' using errcode = 'P0001';
  end if;
  v_offset := abs(hashtext(p_couple_space_id::text || ':' || p_question_date::text))
              % v_count;
  select b.id into v_question_id
  from public.couple_question_bank b
  where b.active
  order by b.sort_index
  offset v_offset
  limit 1;

  insert into public.couple_daily_questions (
    couple_space_id, question_date, question_id
  )
  values (p_couple_space_id, p_question_date, v_question_id)
  on conflict (couple_space_id, question_date) do nothing;
  select * into v_existing
  from public.couple_daily_questions q
  where q.couple_space_id = p_couple_space_id
    and q.question_date = p_question_date;
  return v_existing;
end;
$$;

revoke all on function public.pick_daily_question(uuid, date) from public;
revoke all on function public.pick_daily_question(uuid, date) from anon;
revoke all on function public.pick_daily_question(uuid, date) from authenticated;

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
    'answered_count', v_count
  );
end;
$$;

revoke all on function public.get_daily_question(uuid, date) from public;
revoke all on function public.get_daily_question(uuid, date) from anon;
grant execute on function public.get_daily_question(uuid, date) to authenticated;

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
  v_unlocked boolean;
  v_count integer;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_couple_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;
  if p_question_date is null
     or p_question_date < v_today - 1
     or p_question_date > v_today then
    raise exception 'answer_date_out_of_window' using errcode = '22023';
  end if;
  if char_length(v_answer) = 0 or char_length(v_answer) > 500 then
    raise exception 'invalid_answer_length' using errcode = '22001';
  end if;

  v_question := public.pick_daily_question(p_couple_space_id, p_question_date);
  select * into v_existing
  from public.couple_daily_answers a
  where a.couple_space_id = p_couple_space_id
    and a.question_date = p_question_date
    and a.author_profile_id = v_uid;
  if found and public.daily_answers_unlocked(p_couple_space_id, p_question_date) then
    raise exception 'answers_already_unlocked' using errcode = 'P0001';
  end if;

  insert into public.couple_daily_answers (
    couple_space_id, question_date, question_id, author_profile_id, answer
  )
  values (p_couple_space_id, p_question_date, v_question.question_id, v_uid, v_answer)
  on conflict (couple_space_id, question_date, author_profile_id) do update
    set answer = excluded.answer,
        updated_at = timezone('utc', now());

  select count(distinct a.author_profile_id) into v_count
  from public.couple_daily_answers a
  join public.couple_memberships m
    on m.couple_space_id = a.couple_space_id
   and m.profile_id = a.author_profile_id
   and m.status = 'active'
   and m.left_at is null
  where a.couple_space_id = p_couple_space_id
    and a.question_date = p_question_date;

  v_unlocked := public.daily_answers_unlocked(p_couple_space_id, p_question_date);
  return jsonb_build_object(
    'question_date', p_question_date,
    'answered_count', v_count,
    'unlocked', v_unlocked
  );
end;
$$;

revoke all on function public.submit_daily_answer(uuid, date, text) from public;
revoke all on function public.submit_daily_answer(uuid, date, text) from anon;
grant execute on function public.submit_daily_answer(uuid, date, text)
  to authenticated;

create or replace function public.list_daily_qa_history(
  p_couple_space_id uuid,
  p_limit integer default 20
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_limit integer := least(greatest(coalesce(p_limit, 20), 1), 60);
  v_today date := public.qa_today();
  v_result jsonb;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_couple_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(row_to_json(entry)::jsonb order by entry.question_date desc), '[]'::jsonb)
  into v_result
  from (
    select
      q.question_date,
      b.prompt,
      (select a.answer from public.couple_daily_answers a
        where a.couple_space_id = q.couple_space_id
          and a.question_date = q.question_date
          and a.author_profile_id = v_uid) as my_answer,
      case when public.daily_answers_unlocked(q.couple_space_id, q.question_date)
        then (select a.answer from public.couple_daily_answers a
              where a.couple_space_id = q.couple_space_id
                and a.question_date = q.question_date
                and a.author_profile_id = any (
                  public.active_partner_profile_ids(q.couple_space_id)
                )
              limit 1)
        else null end as partner_answer
    from public.couple_daily_questions q
    join public.couple_question_bank b on b.id = q.question_id
    where q.couple_space_id = p_couple_space_id
      and q.question_date < v_today
    order by q.question_date desc
    limit v_limit
  ) entry;

  return v_result;
end;
$$;

revoke all on function public.list_daily_qa_history(uuid, integer) from public;
revoke all on function public.list_daily_qa_history(uuid, integer) from anon;
grant execute on function public.list_daily_qa_history(uuid, integer)
  to authenticated;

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
  v_misses integer;
  v_partner_misses integer;
  v_my_mood jsonb;
  v_partner_mood jsonb;
  v_question jsonb;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_couple_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;
  if p_headline_date is not null and p_headline_date > v_server_today then
    raise exception 'headline_date_in_future' using errcode = '22023';
  end if;

  select count(*) into v_misses
  from public.couple_misses m
  where m.couple_space_id = p_couple_space_id
    and m.recipient_profile_id = v_uid
    and m.seen_at is null;

  select count(*) into v_partner_misses
  from public.couple_misses m
  where m.couple_space_id = p_couple_space_id
    and m.sender_profile_id = v_uid
    and m.created_at > timezone('utc', now()) - interval '1 day';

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
  exception when others then
    v_question := null;
  end;

  return jsonb_build_object(
    'date', v_today,
    'unread_misses', v_misses,
    'misses_sent_last_day', v_partner_misses,
    'my_mood', v_my_mood,
    'partner_mood', v_partner_mood,
    'daily_question', v_question
  );
end;
$$;

revoke all on function public.get_today_together(uuid, date) from public;
revoke all on function public.get_today_together(uuid, date) from anon;
grant execute on function public.get_today_together(uuid, date) to authenticated;

commit;
