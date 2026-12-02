-- v0.1.7 light interactions (V017-A):
--   * 想你了      couple_misses   + send/mark-seen RPCs (dedupe + rate limit)
--   * 今日心情    couple_moods    + set/withdraw RPCs (private/shared visibility)
--   * 每日恋爱问答 couple_question_bank / couple_daily_questions / couple_daily_answers
--                 + get/submit/history RPCs, partner answer server-unlocked only
--   * 今日彼此    get_today_together summary RPC for the home page
--
-- Design notes:
--   * clients get SELECT only; every write goes through a SECURITY DEFINER RPC
--     so rate limits, idempotency and unlock rules cannot be bypassed by a
--     modified client;
--   * partner answers are never exposed before both members submitted;
--   * Realtime is enabled for the four live tables so both devices converge.

begin;

-- ─── 想你了 ────────────────────────────────────────────────────────────
create table if not exists public.couple_misses (
  id uuid primary key default gen_random_uuid(),
  couple_space_id uuid not null references public.couple_spaces (id) on delete cascade,
  sender_profile_id uuid not null references public.profiles (id),
  recipient_profile_id uuid not null references public.profiles (id),
  note text,
  client_request_id uuid not null,
  created_at timestamptz not null default timezone('utc', now()),
  seen_at timestamptz,
  constraint couple_misses_note_check check (
    note is null or char_length(note) <= 120
  ),
  constraint couple_misses_request_key unique (client_request_id)
);

create index if not exists idx_couple_misses_space_created
  on public.couple_misses (couple_space_id, created_at desc);
create index if not exists idx_couple_misses_unseen
  on public.couple_misses (recipient_profile_id, seen_at)
  where seen_at is null;

alter table public.couple_misses enable row level security;
revoke all on public.couple_misses from anon;
revoke insert, update, delete on public.couple_misses from authenticated;
grant select on public.couple_misses to authenticated;

drop policy if exists couple_misses_read_active_members on public.couple_misses;
create policy couple_misses_read_active_members
  on public.couple_misses
  for select
  to authenticated
  using (public.is_active_couple_member(couple_space_id));

create or replace function public.active_partner_profile_ids(
  p_couple_space_id uuid
)
returns uuid[]
language sql
security definer
set search_path = ''
as $$
  select coalesce(array_agg(cm.profile_id), array[]::uuid[])
  from public.couple_memberships cm
  where cm.couple_space_id = p_couple_space_id
    and cm.status = 'active'
    and cm.profile_id <> auth.uid();
$$;

revoke all on function public.active_partner_profile_ids(uuid) from public;
revoke all on function public.active_partner_profile_ids(uuid) from anon;
grant execute on function public.active_partner_profile_ids(uuid) to authenticated;

create or replace function public.send_couple_miss(
  p_couple_space_id uuid,
  p_client_request_id uuid,
  p_note text default null
)
returns public.couple_misses
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_sender uuid := auth.uid();
  v_partner uuid;
  v_miss public.couple_misses;
  v_last timestamptz;
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
begin
  if v_sender is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_couple_member(p_couple_space_id, v_sender) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;
  if p_client_request_id is null then
    raise exception 'client_request_id required' using errcode = '22023';
  end if;

  -- Idempotent retry: the same client request returns the original row.
  select * into v_miss
  from public.couple_misses m
  where m.client_request_id = p_client_request_id;
  if found then
    if v_miss.sender_profile_id <> v_sender then
      raise exception 'client request belongs to another sender'
        using errcode = '42501';
    end if;
    return v_miss;
  end if;

  v_partner := (public.active_partner_profile_ids(p_couple_space_id))[1];
  if v_partner is null then
    raise exception 'partner_not_joined' using errcode = 'P0001';
  end if;
  if v_note is not null and char_length(v_note) > 120 then
    raise exception 'miss_note_too_long' using errcode = '22001';
  end if;

  select max(m.created_at) into v_last
  from public.couple_misses m
  where m.couple_space_id = p_couple_space_id
    and m.sender_profile_id = v_sender;
  if v_last is not null
     and v_last > timezone('utc', now()) - interval '60 seconds' then
    raise exception 'miss_rate_limited' using errcode = 'P0001';
  end if;

  insert into public.couple_misses (
    couple_space_id, sender_profile_id, recipient_profile_id,
    note, client_request_id
  )
  values (p_couple_space_id, v_sender, v_partner, v_note, p_client_request_id)
  returning * into v_miss;
  return v_miss;
end;
$$;

revoke all on function public.send_couple_miss(uuid, uuid, text) from public;
revoke all on function public.send_couple_miss(uuid, uuid, text) from anon;
grant execute on function public.send_couple_miss(uuid, uuid, text) to authenticated;

create or replace function public.mark_couple_misses_seen(
  p_couple_space_id uuid
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_count integer;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_couple_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;
  update public.couple_misses
  set seen_at = timezone('utc', now())
  where couple_space_id = p_couple_space_id
    and recipient_profile_id = v_uid
    and seen_at is null;
  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

revoke all on function public.mark_couple_misses_seen(uuid) from public;
revoke all on function public.mark_couple_misses_seen(uuid) from anon;
grant execute on function public.mark_couple_misses_seen(uuid) to authenticated;

-- ─── 今日心情 ──────────────────────────────────────────────────────────
create table if not exists public.couple_moods (
  id uuid primary key default gen_random_uuid(),
  couple_space_id uuid not null references public.couple_spaces (id) on delete cascade,
  author_profile_id uuid not null references public.profiles (id),
  mood_date date not null,
  mood_key text not null,
  note text,
  visibility text not null default 'shared',
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now()),
  constraint couple_moods_key_check check (
    mood_key in (
      'happy', 'calm', 'tired', 'sad', 'missing', 'excited', 'grateful', 'quiet'
    )
  ),
  constraint couple_moods_visibility_check check (
    visibility in ('private', 'shared')
  ),
  constraint couple_moods_note_check check (
    note is null or char_length(note) <= 140
  ),
  constraint couple_moods_day_key unique (
    couple_space_id, author_profile_id, mood_date
  )
);

create index if not exists idx_couple_moods_space_date
  on public.couple_moods (couple_space_id, mood_date desc);

alter table public.couple_moods enable row level security;
revoke all on public.couple_moods from anon;
revoke insert, update, delete on public.couple_moods from authenticated;
grant select on public.couple_moods to authenticated;

drop policy if exists couple_moods_read_active_members on public.couple_moods;
create policy couple_moods_read_active_members
  on public.couple_moods
  for select
  to authenticated
  using (
    public.is_active_couple_member(couple_space_id)
    and (author_profile_id = auth.uid() or visibility = 'shared')
  );

create or replace function public.set_couple_mood(
  p_couple_space_id uuid,
  p_mood_date date,
  p_mood_key text,
  p_note text default null,
  p_visibility text default 'shared'
)
returns public.couple_moods
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_today date := timezone('utc', now())::date;
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_mood public.couple_moods;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_couple_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;
  if p_mood_date is null or abs(p_mood_date - v_today) > 1 then
    raise exception 'mood_date_out_of_window' using errcode = '22023';
  end if;
  if p_visibility not in ('private', 'shared') then
    raise exception 'invalid_visibility' using errcode = '22023';
  end if;
  if v_note is not null and char_length(v_note) > 140 then
    raise exception 'mood_note_too_long' using errcode = '22001';
  end if;

  insert into public.couple_moods (
    couple_space_id, author_profile_id, mood_date, mood_key, note, visibility
  )
  values (p_couple_space_id, v_uid, p_mood_date, p_mood_key, v_note, p_visibility)
  on conflict (couple_space_id, author_profile_id, mood_date) do update
    set mood_key = excluded.mood_key,
        note = excluded.note,
        visibility = excluded.visibility,
        updated_at = timezone('utc', now())
  returning * into v_mood;
  return v_mood;
end;
$$;

revoke all on function public.set_couple_mood(uuid, date, text, text, text)
  from public;
revoke all on function public.set_couple_mood(uuid, date, text, text, text)
  from anon;
grant execute on function public.set_couple_mood(uuid, date, text, text, text)
  to authenticated;

create or replace function public.withdraw_couple_mood(
  p_couple_space_id uuid,
  p_mood_date date
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_today date := timezone('utc', now())::date;
  v_count integer;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_couple_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;
  if p_mood_date is null or abs(p_mood_date - v_today) > 1 then
    raise exception 'mood_date_out_of_window' using errcode = '22023';
  end if;
  delete from public.couple_moods
  where couple_space_id = p_couple_space_id
    and author_profile_id = v_uid
    and mood_date = p_mood_date;
  get diagnostics v_count = row_count;
  return v_count > 0;
end;
$$;

revoke all on function public.withdraw_couple_mood(uuid, date) from public;
revoke all on function public.withdraw_couple_mood(uuid, date) from anon;
grant execute on function public.withdraw_couple_mood(uuid, date) to authenticated;

-- ─── 每日恋爱问答 ──────────────────────────────────────────────────────
create table if not exists public.couple_question_bank (
  id uuid primary key default gen_random_uuid(),
  prompt text not null unique,
  sort_index integer not null,
  active boolean not null default true
);

insert into public.couple_question_bank (prompt, sort_index) values
  ('今天有哪个瞬间，让你突然想起了我？', 1),
  ('如果今天可以重来一次，你最想和我一起做什么？', 2),
  ('最近有没有一件小事，让你觉得「有你真好」？', 3),
  ('我们在一起之后，你觉得自己最大的变化是什么？', 4),
  ('你最想和我一起去哪个城市？为什么？', 5),
  ('今天最想对我说的一句话是什么？', 6),
  ('我做的哪件小事，其实一直被你记在心里？', 7),
  ('如果现在能收到我的一样东西，你最想要什么？', 8),
  ('你心里理想的一个普通周末是什么样的？', 9),
  ('最近你在偷偷期待什么？', 10),
  ('今天有没有什么委屈，想让我抱抱你？', 11),
  ('你最喜欢我们之间哪种相处方式？', 12),
  ('哪一首歌最近让你想起我们？', 13),
  ('如果我明天突然出现，你最想带我去哪里？', 14),
  ('你觉得我们之间最像电视剧的一幕是什么？', 15),
  ('最近你为我们的未来悄悄做了什么准备？', 16),
  ('你希望明年这个时候，我们在做什么？', 17),
  ('今天想被我用什么方式夸奖一下？', 18),
  ('有什么事你一直想做，但还没告诉我？', 19),
  ('用三个词形容今天的心情，再告诉我原因。', 20)
on conflict (prompt) do nothing;

alter table public.couple_question_bank enable row level security;
revoke all on public.couple_question_bank from anon;
grant select on public.couple_question_bank to authenticated;

drop policy if exists couple_question_bank_read_active on public.couple_question_bank;
create policy couple_question_bank_read_active
  on public.couple_question_bank
  for select
  to authenticated
  using (active);

create table if not exists public.couple_daily_questions (
  couple_space_id uuid not null references public.couple_spaces (id) on delete cascade,
  question_date date not null,
  question_id uuid not null references public.couple_question_bank (id),
  created_at timestamptz not null default timezone('utc', now()),
  primary key (couple_space_id, question_date)
);

alter table public.couple_daily_questions enable row level security;
revoke all on public.couple_daily_questions from anon;
revoke insert, update, delete on public.couple_daily_questions from authenticated;
grant select on public.couple_daily_questions to authenticated;

drop policy if exists couple_daily_questions_read_active_members
  on public.couple_daily_questions;
create policy couple_daily_questions_read_active_members
  on public.couple_daily_questions
  for select
  to authenticated
  using (public.is_active_couple_member(couple_space_id));

create table if not exists public.couple_daily_answers (
  id uuid primary key default gen_random_uuid(),
  couple_space_id uuid not null,
  question_date date not null,
  question_id uuid not null references public.couple_question_bank (id),
  author_profile_id uuid not null references public.profiles (id),
  answer text not null,
  submitted_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now()),
  constraint couple_daily_answers_length check (
    char_length(btrim(answer)) between 1 and 500
  ),
  constraint couple_daily_answers_day_key unique (
    couple_space_id, question_date, author_profile_id
  ),
  constraint couple_daily_answers_question_fk foreign key (
    couple_space_id, question_date
  ) references public.couple_daily_questions (couple_space_id, question_date)
    on delete cascade
);

create index if not exists idx_couple_daily_answers_space_date
  on public.couple_daily_answers (couple_space_id, question_date desc);

alter table public.couple_daily_answers enable row level security;
revoke all on public.couple_daily_answers from anon;
revoke insert, update, delete on public.couple_daily_answers from authenticated;
grant select on public.couple_daily_answers to authenticated;

-- Both answers are submitted => partner row becomes readable (server truth).
create or replace function public.daily_answers_unlocked(
  p_couple_space_id uuid,
  p_question_date date
)
returns boolean
language sql
security definer
set search_path = ''
as $$
  select public.is_active_couple_member(p_couple_space_id)
    and (
      select count(distinct a.author_profile_id) >= 2
      from public.couple_daily_answers a
      where a.couple_space_id = p_couple_space_id
        and a.question_date = p_question_date
    );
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
      or public.daily_answers_unlocked(couple_space_id, question_date)
    )
  );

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
  v_existing public.couple_daily_questions;
  v_question_id uuid;
  v_count integer;
  v_offset integer;
begin
  select * into v_existing
  from public.couple_daily_questions q
  where q.couple_space_id = p_couple_space_id
    and q.question_date = p_question_date;
  if found then
    return v_existing;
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
grant execute on function public.pick_daily_question(uuid, date) to authenticated;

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
  v_day date := coalesce(p_question_date, timezone('utc', now())::date);
  v_today date := timezone('utc', now())::date;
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
  where a.couple_space_id = p_couple_space_id
    and a.question_date = v_day;
  v_unlocked := v_count >= 2;

  if v_unlocked then
    select a.answer into v_partner
    from public.couple_daily_answers a
    where a.couple_space_id = p_couple_space_id
      and a.question_date = v_day
      and a.author_profile_id <> v_uid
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
  v_today date := timezone('utc', now())::date;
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
  if p_question_date is null or abs(p_question_date - v_today) > 1 then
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
  where a.couple_space_id = p_couple_space_id
    and a.question_date = p_question_date;
  v_unlocked := v_count >= 2;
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
  v_today date := timezone('utc', now())::date;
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
                and a.author_profile_id <> v_uid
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

-- ─── 今日彼此（首页摘要）────────────────────────────────────────────────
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
  v_today date := coalesce(p_headline_date, timezone('utc', now())::date);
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

-- ─── Realtime ──────────────────────────────────────────────────────────
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public' and tablename = 'couple_misses'
  ) then
    alter publication supabase_realtime add table public.couple_misses;
  end if;
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public' and tablename = 'couple_moods'
  ) then
    alter publication supabase_realtime add table public.couple_moods;
  end if;
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public' and tablename = 'couple_daily_answers'
  ) then
    alter publication supabase_realtime add table public.couple_daily_answers;
  end if;
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public' and tablename = 'couple_daily_questions'
  ) then
    alter publication supabase_realtime add table public.couple_daily_questions;
  end if;
end
$$;

commit;
