-- QQ-style in-app notifications, device tokens, preferences and delivery logs.
-- Additive migration: no existing table is altered destructively.
-- Push delivery is intentionally decoupled: triggers only persist notifications;
-- a trusted Edge Function (not yet deployed without FCM credentials) fans out
-- to user_push_tokens and writes notification_delivery_logs.

begin;

create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  couple_space_id uuid not null references public.couple_spaces(id) on delete cascade,
  recipient_profile_id uuid not null references public.profiles(id) on delete cascade,
  actor_profile_id uuid references public.profiles(id) on delete set null,
  type text not null check (
    type in ('comment', 'reply', 'plan_created', 'plan_updated',
             'note_created', 'note_updated', 'anniversary')
  ),
  target_type text not null check (
    target_type in ('plan', 'note', 'anniversary')
  ),
  target_id uuid,
  target_comment_id uuid,
  title text not null check (char_length(btrim(title)) between 1 and 200),
  body text not null default '' check (char_length(body) <= 500),
  dedupe_key text not null,
  created_at timestamptz not null default timezone('utc', now()),
  read_at timestamptz,
  deleted_at timestamptz,
  constraint notifications_recipient_dedupe_unique
    unique (recipient_profile_id, dedupe_key)
);

create index if not exists notifications_recipient_unread_idx
  on public.notifications (recipient_profile_id, created_at desc)
  where read_at is null and deleted_at is null;
create index if not exists notifications_recipient_created_idx
  on public.notifications (recipient_profile_id, created_at desc);

create table if not exists public.notification_preferences (
  profile_id uuid primary key references public.profiles(id) on delete cascade,
  push_enabled boolean not null default true,
  comments_enabled boolean not null default true,
  replies_enabled boolean not null default true,
  plans_enabled boolean not null default true,
  anniversaries_enabled boolean not null default true,
  updated_at timestamptz not null default timezone('utc', now())
);

create table if not exists public.user_push_tokens (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null references public.profiles(id) on delete cascade,
  couple_space_id uuid not null references public.couple_spaces(id) on delete cascade,
  token text not null unique,
  platform text not null default 'android' check (platform in ('android', 'ios')),
  device_label text,
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now()),
  last_seen_at timestamptz not null default timezone('utc', now()),
  revoked_at timestamptz
);
create index if not exists user_push_tokens_profile_idx
  on public.user_push_tokens (profile_id, couple_space_id);

create table if not exists public.notification_delivery_logs (
  id uuid primary key default gen_random_uuid(),
  notification_id uuid not null references public.notifications(id) on delete cascade,
  user_push_token_id uuid not null references public.user_push_tokens(id) on delete cascade,
  status text not null default 'pending' check (
    status in ('pending', 'sent', 'failed', 'skipped')
  ),
  attempts integer not null default 0 check (attempts between 0 and 20),
  error text,
  created_at timestamptz not null default timezone('utc', now()),
  sent_at timestamptz,
  constraint notification_delivery_logs_unique unique (notification_id, user_push_token_id)
);
create index if not exists notification_delivery_logs_pending_idx
  on public.notification_delivery_logs (status, created_at);

alter table public.notifications enable row level security;
alter table public.notification_preferences enable row level security;
alter table public.user_push_tokens enable row level security;
alter table public.notification_delivery_logs enable row level security;

-- Users read only their own notifications while they remain an active member.
drop policy if exists notifications_select_own on public.notifications;
create policy notifications_select_own
  on public.notifications for select to authenticated
  using (
    recipient_profile_id = auth.uid()
    and public.is_active_couple_member(couple_space_id, auth.uid())
    and deleted_at is null
  );

-- The only client mutation is marking read (read_at null -> non-null).
drop policy if exists notifications_update_read_own on public.notifications;
create policy notifications_update_read_own
  on public.notifications for update to authenticated
  using (
    recipient_profile_id = auth.uid()
    and public.is_active_couple_member(couple_space_id, auth.uid())
    and deleted_at is null
  )
  with check (
    recipient_profile_id = auth.uid()
    and public.is_active_couple_member(couple_space_id, auth.uid())
    and read_at is not null
  );

revoke all on table public.notifications from anon;
grant select, update on table public.notifications to authenticated;

-- Preferences: own row only.
drop policy if exists notification_preferences_select_own on public.notification_preferences;
create policy notification_preferences_select_own
  on public.notification_preferences for select to authenticated
  using (profile_id = auth.uid());
drop policy if exists notification_preferences_insert_own on public.notification_preferences;
create policy notification_preferences_insert_own
  on public.notification_preferences for insert to authenticated
  with check (profile_id = auth.uid());
drop policy if exists notification_preferences_update_own on public.notification_preferences;
create policy notification_preferences_update_own
  on public.notification_preferences for update to authenticated
  using (profile_id = auth.uid())
  with check (profile_id = auth.uid());

grant select, insert, update on table public.notification_preferences to authenticated;

-- Device tokens: users can only manage their own tokens in an active space.
drop policy if exists user_push_tokens_select_own on public.user_push_tokens;
create policy user_push_tokens_select_own
  on public.user_push_tokens for select to authenticated
  using (profile_id = auth.uid());
drop policy if exists user_push_tokens_insert_own on public.user_push_tokens;
create policy user_push_tokens_insert_own
  on public.user_push_tokens for insert to authenticated
  with check (
    profile_id = auth.uid()
    and public.is_active_couple_member(couple_space_id, auth.uid())
  );
drop policy if exists user_push_tokens_update_own on public.user_push_tokens;
create policy user_push_tokens_update_own
  on public.user_push_tokens for update to authenticated
  using (profile_id = auth.uid())
  with check (profile_id = auth.uid());
drop policy if exists user_push_tokens_delete_own on public.user_push_tokens;
create policy user_push_tokens_delete_own
  on public.user_push_tokens for delete to authenticated
  using (profile_id = auth.uid());

grant select, insert, update, delete on table public.user_push_tokens to authenticated;

-- Delivery logs are server-only. Service role bypasses RLS.
revoke all on table public.notification_delivery_logs from anon, authenticated;

-- Client cannot forge notification sender/recipient/body.
create or replace function public.guard_notification_update()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.id <> old.id
     or new.couple_space_id <> old.couple_space_id
     or new.recipient_profile_id <> old.recipient_profile_id
     or new.actor_profile_id is distinct from old.actor_profile_id
     or new.type <> old.type
     or new.target_type <> old.target_type
     or new.target_id is distinct from old.target_id
     or new.target_comment_id is distinct from old.target_comment_id
     or new.title <> old.title
     or new.body <> old.body
     or new.dedupe_key <> old.dedupe_key
     or new.created_at <> old.created_at
     or new.deleted_at is distinct from old.deleted_at then
    raise exception 'notification_immutable' using errcode = '42501';
  end if;
  if old.read_at is not null and new.read_at is null then
    raise exception 'notification_read_cannot_revert' using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists notifications_guard_update on public.notifications;
create trigger notifications_guard_update
  before update on public.notifications
  for each row execute function public.guard_notification_update();

-- Helper: the other active member in a couple space.
create or replace function public.notification_partner(
  p_space_id uuid,
  p_actor_id uuid
)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select m.profile_id
  from public.couple_memberships m
  where m.couple_space_id = p_space_id
    and m.status = 'active'
    and m.profile_id <> p_actor_id
  order by m.joined_at
  limit 1;
$$;

revoke all on function public.notification_partner(uuid, uuid) from public, anon;
grant execute on function public.notification_partner(uuid, uuid) to authenticated;

-- Internal fan-in helper. It only reaches the other active member, so an
-- operation never notifies its own actor and a broken membership stops writes.
create or replace function public.create_partner_notification(
  p_space_id uuid,
  p_actor_id uuid,
  p_type text,
  p_target_type text,
  p_target_id uuid,
  p_title text,
  p_body text,
  p_dedupe_key text,
  p_target_comment_id uuid default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_recipient uuid;
begin
  if not exists (
    select 1 from public.couple_memberships m
    where m.couple_space_id = p_space_id
      and m.profile_id = p_actor_id
      and m.status = 'active'
  ) then
    return;
  end if;
  v_recipient := public.notification_partner(p_space_id, p_actor_id);
  if v_recipient is null or v_recipient = p_actor_id then
    return;
  end if;
  insert into public.notifications (
    couple_space_id, recipient_profile_id, actor_profile_id, type,
    target_type, target_id, target_comment_id, title, body, dedupe_key
  ) values (
    p_space_id, v_recipient, p_actor_id, p_type,
    p_target_type, p_target_id, p_target_comment_id,
    left(p_title, 200), left(coalesce(p_body, ''), 500), p_dedupe_key
  )
  on conflict (recipient_profile_id, dedupe_key) do nothing;
end;
$$;

-- Internal helper: explicit recipient (used for replies where the target can
-- differ from the entry owner).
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
  p_target_comment_id uuid default null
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
    target_type, target_id, target_comment_id, title, body, dedupe_key
  ) values (
    p_space_id, p_recipient_id, p_actor_id, p_type,
    p_target_type, p_target_id, p_target_comment_id,
    left(p_title, 200), left(coalesce(p_body, ''), 500), p_dedupe_key
  )
  on conflict (recipient_profile_id, dedupe_key) do nothing;
end;
$$;

-- Plans: created / meaningful changes.
create or replace function public.notify_plan_created()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.deleted_at is null then
    perform public.create_partner_notification(
      new.couple_space_id, new.created_by, 'plan_created',
      'plan', new.id, '新的计划', new.title,
      'plan-created:' || new.id::text
    );
  end if;
  return new;
end;
$$;

create or replace function public.notify_plan_updated()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.deleted_at is null and old.deleted_at is null
     and (new.title is distinct from old.title
          or new.body is distinct from old.body
          or new.status is distinct from old.status) then
    perform public.create_partner_notification(
      new.couple_space_id, new.created_by, 'plan_updated',
      'plan', new.id, '计划有更新', new.title,
      'plan-updated:' || new.id::text || ':' ||
        coalesce(extract(epoch from new.updated_at)::text, '0')
    );
  end if;
  return new;
end;
$$;

drop trigger if exists plans_notify_created on public.plans;
create trigger plans_notify_created
  after insert on public.plans
  for each row execute function public.notify_plan_created();
drop trigger if exists plans_notify_updated on public.plans;
create trigger plans_notify_updated
  after update on public.plans
  for each row execute function public.notify_plan_updated();

-- Notes: created / meaningful changes.
create or replace function public.notify_note_created()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.deleted_at is null then
    perform public.create_partner_notification(
      new.couple_space_id, new.author_profile_id, 'note_created',
      'note', new.id, '新的随记', left(new.body, 300),
      'note-created:' || new.id::text
    );
  end if;
  return new;
end;
$$;

create or replace function public.notify_note_updated()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.deleted_at is null and old.deleted_at is null
     and new.body is distinct from old.body then
    perform public.create_partner_notification(
      new.couple_space_id, new.author_profile_id, 'note_updated',
      'note', new.id, '随记有更新', left(new.body, 300),
      'note-updated:' || new.id::text || ':' ||
        coalesce(extract(epoch from new.updated_at)::text, '0')
    );
  end if;
  return new;
end;
$$;

drop trigger if exists notes_notify_created on public.notes;
create trigger notes_notify_created
  after insert on public.notes
  for each row execute function public.notify_note_created();
drop trigger if exists notes_notify_updated on public.notes;
create trigger notes_notify_updated
  after update on public.notes
  for each row execute function public.notify_note_updated();

-- Comments: root -> entry owner; reply -> reply target (fallback entry owner).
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
begin
  if new.entry_type = 'plan' then
    select p.created_by into v_owner
    from public.plans p
    where p.id = new.entry_id and p.deleted_at is null;
  elsif new.entry_type = 'note' then
    select n.author_profile_id into v_owner
    from public.notes n
    where n.id = new.entry_id and n.deleted_at is null;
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
    -- Never copy comment text into notification storage: a later soft delete
    -- must not leave the original text readable in historical notifications.
    '',
    v_type || ':' || new.id::text, new.id
  );
  return new;
end;
$$;

drop trigger if exists entry_comments_notify on public.entry_comments;
create trigger entry_comments_notify
  after insert on public.entry_comments
  for each row execute function public.notify_entry_comment();

-- Anniversary reminders are generated idempotently by an RPC the client calls
-- when the message center opens (or by a future scheduled Edge Function).
create or replace function public.generate_anniversary_notifications()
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
  if auth.uid() is null then
    raise exception 'authentication_required' using errcode = '42501';
  end if;
  for v_row in
    select a.id, a.couple_space_id, a.title, a.date, m.profile_id
    from public.anniversaries a
    join public.couple_memberships m
      on m.couple_space_id = a.couple_space_id
     and m.status = 'active'
    where exists (
      select 1 from public.couple_memberships me
      where me.couple_space_id = a.couple_space_id
        and me.profile_id = auth.uid()
        and me.status = 'active'
    )
  loop
    v_next := make_date(
      extract(year from current_date)::int,
      extract(month from v_row.date)::int,
      least(
        extract(day from v_row.date)::int,
        extract(day from (date_trunc('month', make_date(
          extract(year from current_date)::int,
          extract(month from v_row.date)::int,
          1
        )) + interval '1 month - 1 day'))::int
      )
    );
    if v_next < current_date then
      v_next := make_date(
        extract(year from current_date)::int + 1,
        extract(month from v_row.date)::int,
        least(
          extract(day from v_row.date)::int,
          extract(day from (date_trunc('month', make_date(
            extract(year from current_date)::int + 1,
            extract(month from v_row.date)::int,
            1
          )) + interval '1 month - 1 day'))::int
        )
      );
    end if;
    if v_next <= current_date + 7 then
      insert into public.notifications (
        couple_space_id, recipient_profile_id, actor_profile_id, type,
        target_type, target_id, title, body, dedupe_key
      ) values (
        v_row.couple_space_id, v_row.profile_id, null, 'anniversary',
        'anniversary', v_row.id, '纪念日快到了',
        v_row.title || ' · ' || to_char(v_next, 'MM月DD日'),
        'anniversary:' || v_row.id::text || ':' || extract(year from v_next)::text
      )
      on conflict (recipient_profile_id, dedupe_key) do nothing;
      v_count := v_count + 1;
    end if;
  end loop;
  return v_count;
end;
$$;

revoke all on function public.generate_anniversary_notifications() from public, anon;
grant execute on function public.generate_anniversary_notifications() to authenticated;

-- Revoke device tokens as soon as a membership stops being active.
create or replace function public.revoke_tokens_on_membership_end()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.user_push_tokens
     set revoked_at = timezone('utc', now())
   where profile_id = old.profile_id
     and couple_space_id = old.couple_space_id
     and revoked_at is null;
  return new;
end;
$$;

drop trigger if exists couple_memberships_revoke_push_tokens on public.couple_memberships;
create trigger couple_memberships_revoke_push_tokens
  after update of status on public.couple_memberships
  for each row
  when (new.status <> 'active')
  execute function public.revoke_tokens_on_membership_end();

drop trigger if exists couple_memberships_revoke_push_tokens_delete on public.couple_memberships;
create trigger couple_memberships_revoke_push_tokens_delete
  after delete on public.couple_memberships
  for each row execute function public.revoke_tokens_on_membership_end();

-- Internal helpers are trigger-only. Revoke the implicit PUBLIC execute after
-- all functions exist, so clients cannot forge notifications through RPC.
revoke all on function public.create_partner_notification(
  uuid, uuid, text, text, uuid, text, text, text, uuid
) from public, anon, authenticated;
revoke all on function public.create_notification_for(
  uuid, uuid, uuid, text, text, uuid, text, text, text, uuid
) from public, anon, authenticated;
revoke all on function public.guard_notification_update() from public, anon, authenticated;
revoke all on function public.notify_plan_created() from public, anon, authenticated;
revoke all on function public.notify_plan_updated() from public, anon, authenticated;
revoke all on function public.notify_note_created() from public, anon, authenticated;
revoke all on function public.notify_note_updated() from public, anon, authenticated;
revoke all on function public.notify_entry_comment() from public, anon, authenticated;
revoke all on function public.revoke_tokens_on_membership_end() from public, anon, authenticated;

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'notifications'
  ) then
    alter publication supabase_realtime add table public.notifications;
  end if;
end;
$$;

commit;
