-- v0.2.0 shared memories (V020-A):
--   * 时光信箱   couple_time_letters  + server-time unlock RPCs
--   * 一起完成的 100 件事 couple_bucket_items + optimistic-lock RPCs
--   * 我们的时光轴 get_memory_timeline aggregation RPC
--
-- Server-time rule: a sealed letter is never readable by the recipient through
-- PostgREST; RLS compares against `now()` on the database clock, and the open
-- RPC repeats the check. Changing the phone clock cannot open it.
--
-- Conflict rule: bucket items carry a monotonically increasing `revision`;
-- update RPCs accept the revision the client saw and reject stale writes.

begin;

-- ─── 时光信箱 ──────────────────────────────────────────────────────────
create table if not exists public.couple_time_letters (
  id uuid primary key default gen_random_uuid(),
  couple_space_id uuid not null references public.couple_spaces (id) on delete cascade,
  author_profile_id uuid not null references public.profiles (id),
  recipient_profile_id uuid not null references public.profiles (id),
  title text,
  body text not null,
  deliver_at timestamptz not null,
  opened_at timestamptz,
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now()),
  deleted_at timestamptz,
  revision bigint not null default 1,
  constraint couple_time_letters_body_check check (
    char_length(btrim(body)) between 1 and 4000
  ),
  constraint couple_time_letters_title_check check (
    title is null or char_length(btrim(title)) <= 80
  ),
  constraint couple_time_letters_future_check check (deliver_at > created_at)
);

create index if not exists idx_couple_time_letters_space_deliver
  on public.couple_time_letters (couple_space_id, deliver_at);

alter table public.couple_time_letters enable row level security;
revoke all on public.couple_time_letters from anon;
revoke insert, update, delete on public.couple_time_letters from authenticated;
grant select on public.couple_time_letters to authenticated;

-- The author keeps access to their own letter; the partner only sees it once
-- the database clock reaches deliver_at.
drop policy if exists couple_time_letters_read on public.couple_time_letters;
create policy couple_time_letters_read
  on public.couple_time_letters
  for select
  to authenticated
  using (
    public.is_active_couple_member(couple_space_id)
    and deleted_at is null
    and (
      author_profile_id = auth.uid()
      or timezone('utc', now()) >= deliver_at
    )
  );

create or replace function public.create_time_letter(
  p_couple_space_id uuid,
  p_body text,
  p_deliver_at timestamptz,
  p_title text default null
)
returns public.couple_time_letters
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_partner uuid;
  v_body text := btrim(coalesce(p_body, ''));
  v_title text := nullif(btrim(coalesce(p_title, '')), '');
  v_letter public.couple_time_letters;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_couple_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;
  if char_length(v_body) < 1 or char_length(v_body) > 4000 then
    raise exception 'invalid_letter_length' using errcode = '22001';
  end if;
  if v_title is not null and char_length(v_title) > 80 then
    raise exception 'letter_title_too_long' using errcode = '22001';
  end if;
  if p_deliver_at is null
     or p_deliver_at <= timezone('utc', now()) + interval '10 minutes'
     or p_deliver_at > timezone('utc', now()) + interval '5 years' then
    raise exception 'letter_deliver_out_of_window' using errcode = '22023';
  end if;
  v_partner := (public.active_partner_profile_ids(p_couple_space_id))[1];
  if v_partner is null then
    raise exception 'partner_not_joined' using errcode = 'P0001';
  end if;

  insert into public.couple_time_letters (
    couple_space_id, author_profile_id, recipient_profile_id,
    title, body, deliver_at
  )
  values (
    p_couple_space_id, v_uid, v_partner, v_title, v_body, p_deliver_at
  )
  returning * into v_letter;
  return v_letter;
end;
$$;

revoke all on function public.create_time_letter(uuid, text, timestamptz, text)
  from public;
revoke all on function public.create_time_letter(uuid, text, timestamptz, text)
  from anon;
grant execute on function public.create_time_letter(uuid, text, timestamptz, text)
  to authenticated;

create or replace function public.update_time_letter(
  p_letter_id uuid,
  p_expected_revision bigint,
  p_body text default null,
  p_title text default null,
  p_deliver_at timestamptz default null
)
returns public.couple_time_letters
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_letter public.couple_time_letters;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  select * into v_letter
  from public.couple_time_letters l
  where l.id = p_letter_id
    and l.deleted_at is null;
  if not found then
    raise exception 'letter_not_found' using errcode = 'P0001';
  end if;
  if v_letter.author_profile_id <> v_uid then
    raise exception 'only the author can edit a letter' using errcode = '42501';
  end if;
  if v_letter.revision <> p_expected_revision then
    raise exception 'letter_conflict' using errcode = 'P0001';
  end if;
  if timezone('utc', now()) >= v_letter.deliver_at or v_letter.opened_at is not null then
    raise exception 'letter_already_delivered' using errcode = 'P0001';
  end if;

  update public.couple_time_letters l
  set body = coalesce(nullif(btrim(coalesce(p_body, '')), ''), l.body),
      title = case when p_title is null then l.title
                   else nullif(btrim(p_title), '') end,
      deliver_at = coalesce(p_deliver_at, l.deliver_at),
      revision = l.revision + 1,
      updated_at = timezone('utc', now())
  where l.id = p_letter_id
  returning * into v_letter;
  return v_letter;
end;
$$;

revoke all on function public.update_time_letter(uuid, bigint, text, text, timestamptz)
  from public;
revoke all on function public.update_time_letter(uuid, bigint, text, text, timestamptz)
  from anon;
grant execute on function public.update_time_letter(uuid, bigint, text, text, timestamptz)
  to authenticated;

create or replace function public.delete_time_letter(p_letter_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_letter public.couple_time_letters;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  select * into v_letter
  from public.couple_time_letters l
  where l.id = p_letter_id and l.deleted_at is null;
  if not found then
    return false;
  end if;
  if v_letter.author_profile_id <> v_uid then
    raise exception 'only the author can delete a letter' using errcode = '42501';
  end if;
  if v_letter.opened_at is not null then
    raise exception 'opened_letter_cannot_be_deleted' using errcode = 'P0001';
  end if;
  update public.couple_time_letters l
  set deleted_at = timezone('utc', now()),
      revision = l.revision + 1
  where l.id = p_letter_id;
  return true;
end;
$$;

revoke all on function public.delete_time_letter(uuid) from public;
revoke all on function public.delete_time_letter(uuid) from anon;
grant execute on function public.delete_time_letter(uuid) to authenticated;

-- Opening is a server decision: the RPC compares the database clock and only
-- then reveals the body, so a modified client cannot read early.
create or replace function public.open_time_letter(p_letter_id uuid)
returns public.couple_time_letters
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_letter public.couple_time_letters;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  select * into v_letter
  from public.couple_time_letters l
  where l.id = p_letter_id
    and l.deleted_at is null;
  if not found then
    raise exception 'letter_not_found' using errcode = 'P0001';
  end if;
  if not public.is_active_couple_member(v_letter.couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;
  if timezone('utc', now()) < v_letter.deliver_at then
    raise exception 'letter_still_sealed' using errcode = 'P0001';
  end if;
  if v_letter.opened_at is null then
    update public.couple_time_letters l
    set opened_at = timezone('utc', now())
    where l.id = p_letter_id
    returning * into v_letter;
  end if;
  return v_letter;
end;
$$;

revoke all on function public.open_time_letter(uuid) from public;
revoke all on function public.open_time_letter(uuid) from anon;
grant execute on function public.open_time_letter(uuid) to authenticated;

-- The list RPC is what the UI renders: sealed letters from the partner expose
-- metadata only (no title/body), opened letters expose the full content.
create or replace function public.list_time_letters(
  p_couple_space_id uuid,
  p_include_opened boolean default true
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_result jsonb;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_couple_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(item order by item_deliver asc), '[]'::jsonb)
  into v_result
  from (
    select
      jsonb_build_object(
        'id', l.id,
        'author_profile_id', l.author_profile_id,
        'recipient_profile_id', l.recipient_profile_id,
        'title', case
          when l.author_profile_id = v_uid or timezone('utc', now()) >= l.deliver_at
            then l.title else null end,
        'body', case
          when l.author_profile_id = v_uid or timezone('utc', now()) >= l.deliver_at
            then l.body else null end,
        'deliver_at', l.deliver_at,
        'opened_at', l.opened_at,
        'is_mine', l.author_profile_id = v_uid,
        'sealed', timezone('utc', now()) < l.deliver_at,
        'revision', l.revision
      ) as item,
      l.deliver_at as item_deliver
    from public.couple_time_letters l
    where l.couple_space_id = p_couple_space_id
      and l.deleted_at is null
      and (
        l.author_profile_id = v_uid
        or timezone('utc', now()) >= l.deliver_at
      )
      and (p_include_opened or l.opened_at is null)
      and timezone('utc', now()) >= l.created_at
  ) rows;
  return v_result;
end;
$$;

revoke all on function public.list_time_letters(uuid, boolean) from public;
revoke all on function public.list_time_letters(uuid, boolean) from anon;
grant execute on function public.list_time_letters(uuid, boolean) to authenticated;

create or replace function public.time_letter_summary(p_couple_space_id uuid)
returns jsonb
language sql
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'sealed_incoming', count(*) filter (
      where l.recipient_profile_id = auth.uid()
        and l.opened_at is null
        and timezone('utc', now()) < l.deliver_at
    ),
    'ready_incoming', count(*) filter (
      where l.recipient_profile_id = auth.uid()
        and l.opened_at is null
        and timezone('utc', now()) >= l.deliver_at
    ),
    'opened', count(*) filter (where l.opened_at is not null),
    'sealed_mine', count(*) filter (
      where l.author_profile_id = auth.uid()
        and l.opened_at is null
    )
  )
  from public.couple_time_letters l
  where l.couple_space_id = p_couple_space_id
    and l.deleted_at is null
    and public.is_active_couple_member(p_couple_space_id);
$$;

revoke all on function public.time_letter_summary(uuid) from public;
revoke all on function public.time_letter_summary(uuid) from anon;
grant execute on function public.time_letter_summary(uuid) to authenticated;

-- ─── 一起完成的 100 件事 ───────────────────────────────────────────────
create table if not exists public.couple_bucket_items (
  id uuid primary key default gen_random_uuid(),
  couple_space_id uuid not null references public.couple_spaces (id) on delete cascade,
  title text not null,
  note text,
  completed_at timestamptz,
  completed_by uuid references public.profiles (id),
  photo_path text,
  created_by uuid not null references public.profiles (id),
  sort_index integer not null default 0,
  revision bigint not null default 1,
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now()),
  deleted_at timestamptz,
  constraint couple_bucket_items_title_check check (
    char_length(btrim(title)) between 1 and 120
  ),
  constraint couple_bucket_items_note_check check (
    note is null or char_length(btrim(note)) <= 500
  ),
  constraint couple_bucket_items_completion_check check (
    (completed_at is null and completed_by is null)
    or (completed_at is not null and completed_by is not null)
  )
);

create index if not exists idx_couple_bucket_items_space
  on public.couple_bucket_items (couple_space_id, sort_index)
  where deleted_at is null;

alter table public.couple_bucket_items enable row level security;
revoke all on public.couple_bucket_items from anon;
revoke insert, update, delete on public.couple_bucket_items from authenticated;
grant select on public.couple_bucket_items to authenticated;

drop policy if exists couple_bucket_items_read on public.couple_bucket_items;
create policy couple_bucket_items_read
  on public.couple_bucket_items
  for select
  to authenticated
  using (
    public.is_active_couple_member(couple_space_id)
    and deleted_at is null
  );

create or replace function public.create_bucket_item(
  p_couple_space_id uuid,
  p_title text,
  p_note text default null
)
returns public.couple_bucket_items
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_title text := btrim(coalesce(p_title, ''));
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_item public.couple_bucket_items;
  v_next integer;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_couple_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;
  if char_length(v_title) < 1 or char_length(v_title) > 120 then
    raise exception 'invalid_bucket_title' using errcode = '22001';
  end if;
  if v_note is not null and char_length(v_note) > 500 then
    raise exception 'bucket_note_too_long' using errcode = '22001';
  end if;
  select coalesce(max(b.sort_index), 0) + 1 into v_next
  from public.couple_bucket_items b
  where b.couple_space_id = p_couple_space_id;

  insert into public.couple_bucket_items (
    couple_space_id, title, note, created_by, sort_index
  )
  values (p_couple_space_id, v_title, v_note, v_uid, v_next)
  returning * into v_item;
  return v_item;
end;
$$;

revoke all on function public.create_bucket_item(uuid, text, text) from public;
revoke all on function public.create_bucket_item(uuid, text, text) from anon;
grant execute on function public.create_bucket_item(uuid, text, text) to authenticated;

create or replace function public.update_bucket_item(
  p_item_id uuid,
  p_expected_revision bigint,
  p_title text default null,
  p_note text default null,
  p_completed boolean default null,
  p_photo_path text default null,
  p_clear_photo boolean default false
)
returns public.couple_bucket_items
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_item public.couple_bucket_items;
  v_title text := nullif(btrim(coalesce(p_title, '')), '');
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  select * into v_item
  from public.couple_bucket_items b
  where b.id = p_item_id
    and b.deleted_at is null
    and public.is_active_couple_member(b.couple_space_id);
  if not found then
    raise exception 'bucket_item_not_found' using errcode = 'P0001';
  end if;
  if v_item.revision <> p_expected_revision then
    raise exception 'bucket_conflict' using errcode = 'P0001';
  end if;

  update public.couple_bucket_items b
  set title = coalesce(v_title, b.title),
      note = case when p_note is null then b.note
                  else nullif(btrim(p_note), '') end,
      completed_at = case
        when p_completed is null then b.completed_at
        when p_completed then coalesce(b.completed_at, timezone('utc', now()))
        else null end,
      completed_by = case
        when p_completed is null then b.completed_by
        when p_completed then coalesce(b.completed_by, v_uid)
        else null end,
      photo_path = case
        when p_clear_photo then null
        when p_photo_path is null then b.photo_path
        else p_photo_path end,
      revision = b.revision + 1,
      updated_at = timezone('utc', now())
  where b.id = p_item_id
  returning * into v_item;
  return v_item;
end;
$$;

revoke all on function public.update_bucket_item(uuid, bigint, text, text, boolean, text, boolean)
  from public;
revoke all on function public.update_bucket_item(uuid, bigint, text, text, boolean, text, boolean)
  from anon;
grant execute on function public.update_bucket_item(uuid, bigint, text, text, boolean, text, boolean)
  to authenticated;

create or replace function public.delete_bucket_item(p_item_id uuid)
returns boolean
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
  update public.couple_bucket_items b
  set deleted_at = timezone('utc', now()),
      revision = b.revision + 1
  where b.id = p_item_id
    and b.deleted_at is null
    and public.is_active_couple_member(b.couple_space_id);
  get diagnostics v_count = row_count;
  return v_count > 0;
end;
$$;

revoke all on function public.delete_bucket_item(uuid) from public;
revoke all on function public.delete_bucket_item(uuid) from anon;
grant execute on function public.delete_bucket_item(uuid) to authenticated;

create or replace function public.bucket_progress(p_couple_space_id uuid)
returns jsonb
language sql
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'total', count(*),
    'completed', count(*) filter (where b.completed_at is not null)
  )
  from public.couple_bucket_items b
  where b.couple_space_id = p_couple_space_id
    and b.deleted_at is null
    and public.is_active_couple_member(p_couple_space_id);
$$;

revoke all on function public.bucket_progress(uuid) from public;
revoke all on function public.bucket_progress(uuid) from anon;
grant execute on function public.bucket_progress(uuid) to authenticated;

-- ─── 我们的时光轴 ──────────────────────────────────────────────────────
create or replace function public.get_memory_timeline(
  p_couple_space_id uuid,
  p_year integer default null,
  p_month integer default null,
  p_limit integer default 200
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_limit integer := least(greatest(coalesce(p_limit, 200), 1), 500);
  v_result jsonb;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_couple_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;
  if p_month is not null and (p_month < 1 or p_month > 12) then
    raise exception 'invalid_month' using errcode = '22023';
  end if;

  select coalesce(jsonb_agg(entry order by entry_date desc, entry_sort desc), '[]'::jsonb)
  into v_result
  from (
    -- notes (text + photos)
    select
      jsonb_build_object(
        'id', n.id,
        'kind', 'note',
        'occurred_on', n.author_local_date,
        'title', left(n.body, 80),
        'subtitle', null,
        'image_count', cardinality(n.image_paths),
        'ref_table', 'notes'
      ) as entry,
      n.author_local_date as entry_date,
      n.authored_at as entry_sort
    from public.notes n
    where n.couple_space_id = p_couple_space_id
      and n.deleted_at is null
      and (p_year is null or extract(year from n.author_local_date) = p_year)
      and (p_month is null or extract(month from n.author_local_date) = p_month)

    union all

    -- dated events (date plans / reminders / anniversaries added to calendar)
    select
      jsonb_build_object(
        'id', e.id,
        'kind', 'event',
        'occurred_on', (e.starts_at at time zone 'utc')::date,
        'title', e.title,
        'subtitle', e.event_type::text,
        'image_count', 0,
        'ref_table', 'calendar_events'
      ),
      (e.starts_at at time zone 'utc')::date,
      e.starts_at
    from public.calendar_events e
    where e.couple_space_id = p_couple_space_id
      and e.deleted_at is null
      and (p_year is null or extract(year from (e.starts_at at time zone 'utc')::date) = p_year)
      and (p_month is null or extract(month from (e.starts_at at time zone 'utc')::date) = p_month)

    union all

    -- anniversaries (the recorded date, not every yearly repeat)
    select
      jsonb_build_object(
        'id', a.id,
        'kind', 'anniversary',
        'occurred_on', a.date,
        'title', a.title,
        'subtitle', a.type,
        'image_count', 0,
        'ref_table', 'anniversaries'
      ),
      a.date,
      a.date::timestamptz
    from public.anniversaries a
    where a.couple_space_id = p_couple_space_id
      and (p_year is null or extract(year from a.date) = p_year)
      and (p_month is null or extract(month from a.date) = p_month)

    union all

    -- saved cover-album photos
    select
      jsonb_build_object(
        'id', p.id,
        'kind', 'photo',
        'occurred_on', (p.created_at at time zone 'utc')::date,
        'title', null,
        'subtitle', null,
        'image_count', 1,
        'ref_table', 'couple_cover_photos'
      ),
      (p.created_at at time zone 'utc')::date,
      p.created_at
    from public.couple_cover_photos p
    where p.couple_space_id = p_couple_space_id
      and p.deleted_at is null
      and (p_year is null or extract(year from (p.created_at at time zone 'utc')::date) = p_year)
      and (p_month is null or extract(month from (p.created_at at time zone 'utc')::date) = p_month)

    union all

    -- completed bucket items
    select
      jsonb_build_object(
        'id', b.id,
        'kind', 'wish_completed',
        'occurred_on', (b.completed_at at time zone 'utc')::date,
        'title', b.title,
        'subtitle', b.photo_path,
        'image_count', case when b.photo_path is null then 0 else 1 end,
        'ref_table', 'couple_bucket_items'
      ),
      (b.completed_at at time zone 'utc')::date,
      b.completed_at
    from public.couple_bucket_items b
    where b.couple_space_id = p_couple_space_id
      and b.deleted_at is null
      and b.completed_at is not null
      and (p_year is null or extract(year from (b.completed_at at time zone 'utc')::date) = p_year)
      and (p_month is null or extract(month from (b.completed_at at time zone 'utc')::date) = p_month)
  ) ranked
  limit v_limit;

  return v_result;
end;
$$;

revoke all on function public.get_memory_timeline(uuid, integer, integer, integer)
  from public;
revoke all on function public.get_memory_timeline(uuid, integer, integer, integer)
  from anon;
grant execute on function public.get_memory_timeline(uuid, integer, integer, integer)
  to authenticated;

-- ─── Realtime ──────────────────────────────────────────────────────────
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public' and tablename = 'couple_time_letters'
  ) then
    alter publication supabase_realtime add table public.couple_time_letters;
  end if;
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public' and tablename = 'couple_bucket_items'
  ) then
    alter publication supabase_realtime add table public.couple_bucket_items;
  end if;
end
$$;

commit;
