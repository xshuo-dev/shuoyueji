-- v0.3.8 daily-question comments:
--   * reuse entry_comments instead of creating a second comment system
--   * tie a daily-question comment to (space, question_date, bank question id)
--   * require the server-side "both active partners answered" unlock condition
--   * keep the existing tombstone/reply/soft-delete contract
--   * extend notifications with a daily_question target and date
--
-- This migration is additive. It does not modify or delete historical rows.

begin;

-- 1. Existing comments gain one nullable date key. Plans and notes keep null.
alter table public.entry_comments
  add column if not exists question_date date;

alter table public.entry_comments
  drop constraint if exists entry_comments_entry_type_check;
alter table public.entry_comments
  add constraint entry_comments_entry_type_check
  check (entry_type in ('plan', 'note', 'daily_question'));

alter table public.entry_comments
  drop constraint if exists entry_comments_question_date_target_check;
alter table public.entry_comments
  add constraint entry_comments_question_date_target_check
  check (
    (entry_type = 'daily_question' and question_date is not null)
    or (entry_type in ('plan', 'note') and question_date is null)
  );

create index if not exists entry_comments_question_target_idx
  on public.entry_comments (
    couple_space_id, entry_type, entry_id, question_date, created_at
  );

-- 2. Reads and inserts are gated by the same server-side unlock function used
--    by the answer RPCs. A client cannot turn the UI state into permission.
drop policy if exists entry_comments_read_active_members on public.entry_comments;
create policy entry_comments_read_active_members
  on public.entry_comments
  for select
  to authenticated
  using (
    public.is_active_couple_member(couple_space_id, auth.uid())
    and (
      entry_type <> 'daily_question'
      or public.daily_answers_unlocked(couple_space_id, question_date)
    )
  );

drop policy if exists entry_comments_insert_own on public.entry_comments;
create policy entry_comments_insert_own
  on public.entry_comments
  for insert
  to authenticated
  with check (
    author_profile_id = auth.uid()
    and public.is_active_couple_member(couple_space_id, auth.uid())
    and (
      entry_type <> 'daily_question'
      or public.daily_answers_unlocked(couple_space_id, question_date)
    )
  );

-- 3. The validator checks the exact daily-question row, date and unlock state.
create or replace function public.validate_entry_comment_target()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_exists boolean := false;
  v_parent public.entry_comments;
begin
  if new.entry_type = 'plan' then
    if new.question_date is not null then
      raise exception 'question_date_not_allowed' using errcode = '22023';
    end if;
    select exists (
      select 1 from public.plans p
      where p.id = new.entry_id
        and p.couple_space_id = new.couple_space_id
        and p.deleted_at is null
    ) into v_exists;
  elsif new.entry_type = 'note' then
    if new.question_date is not null then
      raise exception 'question_date_not_allowed' using errcode = '22023';
    end if;
    select exists (
      select 1 from public.notes n
      where n.id = new.entry_id
        and n.couple_space_id = new.couple_space_id
        and n.deleted_at is null
    ) into v_exists;
  elsif new.entry_type = 'daily_question' then
    if new.question_date is null then
      raise exception 'question_date_required' using errcode = '22023';
    end if;
    select exists (
      select 1
      from public.couple_daily_questions q
      where q.couple_space_id = new.couple_space_id
        and q.question_date = new.question_date
        and q.question_id = new.entry_id
    ) into v_exists;
    if not v_exists then
      raise exception 'entry_comment_target_not_found' using errcode = '23503';
    end if;
    if not public.daily_answers_unlocked(
      new.couple_space_id,
      new.question_date
    ) then
      raise exception 'daily_qa_comments_locked' using errcode = '42501';
    end if;
  else
    raise exception 'invalid_entry_type' using errcode = '22023';
  end if;

  if not v_exists then
    raise exception 'entry_comment_target_not_found' using errcode = '23503';
  end if;

  new.body := btrim(new.body);
  if new.body is null or char_length(new.body) = 0 then
    raise exception 'empty_entry_comment' using errcode = '22023';
  end if;
  if char_length(new.body) > 1000 then
    raise exception 'entry_comment_too_long' using errcode = '22001';
  end if;

  if auth.uid() is not null
     and new.author_profile_id is distinct from auth.uid() then
    raise exception 'entry_comment_author_mismatch' using errcode = '42501';
  end if;

  if new.parent_comment_id is null then
    if new.reply_to_profile_id is not null then
      raise exception 'reply_target_without_parent' using errcode = '22023';
    end if;
    return new;
  end if;

  select * into v_parent
  from public.entry_comments c
  where c.id = new.parent_comment_id
    and c.deleted_at is null;

  if v_parent.id is null
     or v_parent.couple_space_id <> new.couple_space_id
     or v_parent.entry_type <> new.entry_type
     or v_parent.entry_id <> new.entry_id
     or v_parent.question_date is distinct from new.question_date
     or v_parent.parent_comment_id is not null then
    raise exception 'invalid_parent_comment' using errcode = '23503';
  end if;

  if new.reply_to_profile_id is null then
    new.reply_to_profile_id := v_parent.author_profile_id;
  end if;
  return new;
end;
$$;

-- 4. Question date is part of the immutable target identity.
create or replace function public.guard_entry_comment_update()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if old.deleted_at is not null and new.deleted_at is null then
    raise exception 'entry_comment_restore_forbidden' using errcode = '42501';
  end if;
  if new.id <> old.id
     or new.couple_space_id <> old.couple_space_id
     or new.entry_type <> old.entry_type
     or new.entry_id <> old.entry_id
     or new.question_date is distinct from old.question_date
     or new.author_profile_id <> old.author_profile_id
     or new.created_at <> old.created_at
     or new.parent_comment_id is distinct from old.parent_comment_id
     or new.reply_to_profile_id is distinct from old.reply_to_profile_id then
    raise exception 'entry_comment_immutable' using errcode = '42501';
  end if;

  if old.deleted_at is null and new.deleted_at is not null then
    new.body := '[deleted]';
  elsif new.body <> old.body then
    raise exception 'entry_comment_immutable' using errcode = '42501';
  end if;
  return new;
end;
$$;

-- 5. Notifications can point back to an exact question date.
alter table public.notifications
  add column if not exists target_date date;

alter table public.notifications
  drop constraint if exists notifications_target_type_check;
alter table public.notifications
  add constraint notifications_target_type_check
  check (target_type in ('plan', 'note', 'anniversary', 'daily_question'));

alter table public.notifications
  drop constraint if exists notifications_target_date_check;
alter table public.notifications
  add constraint notifications_target_date_check
  check (
    (target_type = 'daily_question' and target_date is not null)
    or (target_type <> 'daily_question' and target_date is null)
  );

-- The old 10-argument helper is replaced by an 11-argument helper. Dropping
-- first avoids Postgres resolving calls to the stale overload.
drop function if exists public.create_notification_for(
  uuid, uuid, uuid, text, text, uuid, text, text, text, uuid
);

create or replace function public.create_notification_for(
  p_space_id uuid,
  p_recipient_id uuid,
  p_actor_id uuid,
  p_type text,
  p_target_type text,
  p_target_id uuid,
  p_title text,
  p_body text,
  p_dedupe_key text,
  p_target_comment_id uuid default null,
  p_target_date date default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_recipient_id is null or p_recipient_id = p_actor_id then
    return;
  end if;
  if not exists (
    select 1 from public.couple_memberships m
    where m.couple_space_id = p_space_id
      and m.profile_id = p_recipient_id
      and m.status = 'active'
  ) or not exists (
    select 1 from public.couple_memberships m
    where m.couple_space_id = p_space_id
      and m.profile_id = p_actor_id
      and m.status = 'active'
  ) then
    return;
  end if;
  insert into public.notifications (
    couple_space_id, recipient_profile_id, actor_profile_id, type,
    target_type, target_id, target_comment_id, target_date,
    title, body, dedupe_key
  ) values (
    p_space_id, p_recipient_id, p_actor_id, p_type,
    p_target_type, p_target_id, p_target_comment_id, p_target_date,
    left(p_title, 200), left(coalesce(p_body, ''), 500), p_dedupe_key
  )
  on conflict (recipient_profile_id, dedupe_key) do nothing;
end;
$$;

revoke all on function public.create_notification_for(
  uuid, uuid, uuid, text, text, uuid, text, text, text, uuid, date
) from public, anon, authenticated;

create or replace function public.notify_entry_comment()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_owner uuid;
  v_recipient uuid;
  v_title text;
  v_type text;
  v_target_date date;
begin
  if new.entry_type = 'plan' then
    select p.created_by into v_owner
    from public.plans p
    where p.id = new.entry_id and p.deleted_at is null;
  elsif new.entry_type = 'note' then
    select n.author_profile_id into v_owner
    from public.notes n
    where n.id = new.entry_id and n.deleted_at is null;
  elsif new.entry_type = 'daily_question' then
    -- A daily question has no single owner; the partner is the root target.
    v_owner := public.notification_partner(
      new.couple_space_id,
      new.author_profile_id
    );
    v_target_date := new.question_date;
  end if;
  if v_owner is null then
    return new;
  end if;

  if new.parent_comment_id is null then
    v_recipient := v_owner;
    v_title := '新的评论';
    v_type := 'comment';
  else
    v_recipient := coalesce(new.reply_to_profile_id, v_owner);
    v_title := '新的回复';
    v_type := 'reply';
  end if;

  perform public.create_notification_for(
    new.couple_space_id, v_recipient, new.author_profile_id, v_type,
    new.entry_type, new.entry_id, v_title,
    -- Never copy comment text into notification storage.
    '',
    v_type || ':' || new.id::text, new.id, v_target_date
  );
  return new;
end;
$$;

revoke all on function public.notify_entry_comment() from public, anon, authenticated;

commit;
