-- Comments on plans and notes: either partner can leave short comments on a
-- shared entry. Additive table only; no changes to plans/notes tables.
begin;

create table if not exists public.entry_comments (
  id uuid primary key default gen_random_uuid(),
  couple_space_id uuid not null references public.couple_spaces(id) on delete cascade,
  entry_type text not null check (entry_type in ('plan', 'note')),
  entry_id uuid not null,
  author_profile_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 1000),
  created_at timestamptz not null default now(),
  deleted_at timestamptz
);

create index if not exists entry_comments_target_idx
  on public.entry_comments (couple_space_id, entry_type, entry_id, created_at);

create index if not exists entry_comments_author_idx
  on public.entry_comments (author_profile_id, created_at desc);

alter table public.entry_comments enable row level security;

drop policy if exists entry_comments_read_active_members on public.entry_comments;
create policy entry_comments_read_active_members
  on public.entry_comments
  for select
  to authenticated
  using (
    public.is_active_couple_member(couple_space_id, auth.uid())
    and deleted_at is null
  );

drop policy if exists entry_comments_insert_own on public.entry_comments;
create policy entry_comments_insert_own
  on public.entry_comments
  for insert
  to authenticated
  with check (
    author_profile_id = auth.uid()
    and public.is_active_couple_member(couple_space_id, auth.uid())
  );

drop policy if exists entry_comments_update_own on public.entry_comments;
create policy entry_comments_update_own
  on public.entry_comments
  for update
  to authenticated
  using (author_profile_id = auth.uid())
  with check (author_profile_id = auth.uid());

revoke all on table public.entry_comments from anon;
grant select, insert, update on table public.entry_comments to authenticated;

-- The entry id is polymorphic: it must point at a live plan/note in the same
-- couple space. Validate in the database so a client cannot comment on an
-- entry from another couple.
create or replace function public.validate_entry_comment_target()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_exists boolean := false;
begin
  if new.entry_type = 'plan' then
    select exists (
      select 1 from public.plans p
      where p.id = new.entry_id
        and p.couple_space_id = new.couple_space_id
        and p.deleted_at is null
    ) into v_exists;
  elsif new.entry_type = 'note' then
    select exists (
      select 1 from public.notes n
      where n.id = new.entry_id
        and n.couple_space_id = new.couple_space_id
        and n.deleted_at is null
    ) into v_exists;
  else
    raise exception 'invalid_entry_type' using errcode = '22023';
  end if;

  if not v_exists then
    raise exception 'entry_comment_target_not_found' using errcode = '23503';
  end if;
  return new;
end;
$$;

drop trigger if exists entry_comments_validate_target on public.entry_comments;
create trigger entry_comments_validate_target
  before insert on public.entry_comments
  for each row execute function public.validate_entry_comment_target();

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'entry_comments'
  ) then
    alter publication supabase_realtime add table public.entry_comments;
  end if;
end;
$$;

commit;
