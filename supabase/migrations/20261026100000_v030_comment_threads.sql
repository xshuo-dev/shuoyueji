-- Plan/note comment threads (v0.3.4):
--   * add flat reply fields to the existing entry_comments table
--   * enforce a one-level thread: replies point at a root comment
--   * allow the entry creator to soft-delete any comment on their own entry
--   * keep comment rows immutable except for deleted_at
--   * cascade a root comment's soft delete to its replies
-- Additive and backward compatible; existing comments keep parent = null.

begin;

alter table public.entry_comments
  add column if not exists parent_comment_id uuid
    references public.entry_comments(id) on delete set null,
  add column if not exists reply_to_profile_id uuid
    references public.profiles(id) on delete set null;

create index if not exists entry_comments_parent_idx
  on public.entry_comments (parent_comment_id)
  where parent_comment_id is not null;

-- Tombstones remain readable so UPDATE ... RETURNING and Realtime delete
-- delivery can see the row the client just soft-deleted. The app filters
-- deleted rows and the trigger below redacts their body.
drop policy if exists entry_comments_read_active_members on public.entry_comments;
create policy entry_comments_read_active_members
  on public.entry_comments
  for select
  to authenticated
  using (public.is_active_couple_member(couple_space_id, auth.uid()));

-- Entry ownership is checked in the database so the client cannot grant a
-- delete permission by hiding buttons.
create or replace function public.is_entry_owner(
  p_entry_type text,
  p_entry_id uuid,
  p_profile_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select case p_entry_type
    when 'plan' then exists (
      select 1 from public.plans p
      where p.id = p_entry_id and p.created_by = p_profile_id
    )
    when 'note' then exists (
      select 1 from public.notes n
      where n.id = p_entry_id and n.author_profile_id = p_profile_id
    )
    else false
  end;
$$;

revoke all on function public.is_entry_owner(text, uuid, uuid) from public, anon;
grant execute on function public.is_entry_owner(text, uuid, uuid) to authenticated;

-- Replaces the insert validator from 20261025120000 with one that also checks
-- reply threading and normalises the body.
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
     or v_parent.parent_comment_id is not null then
    raise exception 'invalid_parent_comment' using errcode = '23503';
  end if;

  if new.reply_to_profile_id is null then
    new.reply_to_profile_id := v_parent.author_profile_id;
  end if;
  return new;
end;
$$;

drop trigger if exists entry_comments_validate_target on public.entry_comments;
create trigger entry_comments_validate_target
  before insert on public.entry_comments
  for each row execute function public.validate_entry_comment_target();

-- Comment content, author and thread are immutable. The only permitted change
-- is stamping deleted_at (and a deleted comment cannot be restored).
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
     or new.author_profile_id <> old.author_profile_id
     or new.created_at <> old.created_at
     or new.parent_comment_id is distinct from old.parent_comment_id
     or new.reply_to_profile_id is distinct from old.reply_to_profile_id then
    raise exception 'entry_comment_immutable' using errcode = '42501';
  end if;

  if old.deleted_at is null and new.deleted_at is not null then
    -- Soft delete also redacts the content; the row itself is kept for
    -- referential integrity and realtime delivery.
    new.body := '[deleted]';
  elsif new.body <> old.body then
    raise exception 'entry_comment_immutable' using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists entry_comments_guard_update on public.entry_comments;
create trigger entry_comments_guard_update
  before update on public.entry_comments
  for each row execute function public.guard_entry_comment_update();

-- Root comments are soft-deleted independently. Replies are deliberately NOT
-- cascaded: another user's replies must survive the root tombstone and remain
-- visible under the "comment deleted" placeholder.
drop trigger if exists entry_comments_cascade_delete on public.entry_comments;
drop function if exists public.cascade_entry_comment_delete();

drop policy if exists entry_comments_update_own on public.entry_comments;
drop policy if exists entry_comments_soft_delete_author_or_owner on public.entry_comments;
create policy entry_comments_soft_delete_author_or_owner
  on public.entry_comments
  for update
  to authenticated
  using (
    deleted_at is null
    and public.is_active_couple_member(couple_space_id, auth.uid())
    and (
      author_profile_id = auth.uid()
      or public.is_entry_owner(entry_type, entry_id, auth.uid())
    )
  )
  with check (
    deleted_at is not null
    and (
      author_profile_id = auth.uid()
      or public.is_entry_owner(entry_type, entry_id, auth.uid())
    )
  );

grant select, insert, update on table public.entry_comments to authenticated;

commit;
