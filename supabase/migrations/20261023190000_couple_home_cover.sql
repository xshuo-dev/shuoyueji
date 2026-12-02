-- One shared home cover per couple space.
--
-- The private bucket stores the photo; this table stores only the pointer.
-- Clients never write the table directly: `set_couple_cover` validates the
-- caller, the path shape, the membership and the uploaded object in one
-- transaction, then swaps the pointer with last-write-wins semantics. Every
-- replacement gets a fresh object path, so `version` alone is enough for a
-- client to know that its cache is stale.

begin;

create table if not exists public.couple_covers (
  couple_space_id uuid primary key references public.couple_spaces (id) on delete cascade,
  object_path text not null,
  updated_by uuid not null references public.profiles (id),
  updated_at timestamptz not null default timezone('utc', now()),
  version bigint not null default 1,
  constraint couple_covers_version_check check (version > 0),
  constraint couple_covers_path_check check (
    object_path like couple_space_id::text || '/%'
    and object_path ~ '\.(jpg|png|webp)$'
  )
);

alter table public.couple_covers enable row level security;

revoke all on public.couple_covers from anon;
revoke insert, update, delete on public.couple_covers from authenticated;
grant select on public.couple_covers to authenticated;

drop policy if exists "couple_covers_read_active_members" on public.couple_covers;
create policy "couple_covers_read_active_members"
  on public.couple_covers
  for select
  to authenticated
  using (public.is_active_couple_member(couple_space_id));

insert into storage.buckets (
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
)
values (
  'couple-covers',
  'couple-covers',
  false,
  8388608,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
set public = false,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

-- Read: the object the space currently points at, plus the caller's own
-- uploads. The second half is what lets Storage serve the uploader's delete of
-- an orphaned object; the partner can never read an old cover after a swap.
drop policy if exists "couple_covers_read_current" on storage.objects;
create policy "couple_covers_read_current"
  on storage.objects
  for select
  to authenticated
  using (
    bucket_id = 'couple-covers'
    and (
      exists (
        select 1
        from public.couple_covers covers
        where covers.object_path = storage.objects.name
          and public.is_active_couple_member(covers.couple_space_id)
      )
      or (storage.foldername(name))[2] = auth.uid()::text
    )
  );

drop policy if exists "couple_covers_insert_own_folder" on storage.objects;
create policy "couple_covers_insert_own_folder"
  on storage.objects
  for insert
  to authenticated
  with check (
    bucket_id = 'couple-covers'
    and (storage.foldername(name))[2] = auth.uid()::text
    and public.is_active_couple_member(((storage.foldername(name))[1])::uuid)
  );

-- No UPDATE policy: a replacement always uploads a fresh object path.

-- Delete: only the uploader's own folder, and only objects the space no longer
-- references. Used to clean up after a failed pointer swap, never the live cover.
drop policy if exists "couple_covers_delete_orphans" on storage.objects;
create policy "couple_covers_delete_orphans"
  on storage.objects
  for delete
  to authenticated
  using (
    bucket_id = 'couple-covers'
    and (storage.foldername(name))[2] = auth.uid()::text
    and not exists (
      select 1
      from public.couple_covers covers
      where covers.object_path = storage.objects.name
    )
  );

create or replace function public.set_couple_cover(p_object_path text)
returns public.couple_covers
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_space_id uuid;
  v_uploader_id uuid;
  v_cover public.couple_covers;
begin
  if auth.uid() is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;

  if p_object_path is null
    or array_length(string_to_array(p_object_path, '/'), 1) is distinct from 3
    or p_object_path !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f-]{36}\.(jpg|png|webp)$'
  then
    raise exception 'invalid cover object path' using errcode = '22023';
  end if;

  v_space_id := split_part(p_object_path, '/', 1)::uuid;
  v_uploader_id := split_part(p_object_path, '/', 2)::uuid;

  if v_uploader_id is distinct from auth.uid() then
    raise exception 'cover path must belong to the caller' using errcode = '42501';
  end if;

  if not public.is_active_couple_member(v_space_id) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;

  if not exists (
    select 1
    from storage.objects objects
    where objects.bucket_id = 'couple-covers'
      and objects.name = p_object_path
  ) then
    raise exception 'cover object not found' using errcode = 'PT404';
  end if;

  insert into public.couple_covers (
    couple_space_id,
    object_path,
    updated_by,
    updated_at,
    version
  )
  values (
    v_space_id,
    p_object_path,
    auth.uid(),
    timezone('utc', now()),
    1
  )
  on conflict (couple_space_id) do update
  set object_path = excluded.object_path,
      updated_by = excluded.updated_by,
      updated_at = excluded.updated_at,
      version = public.couple_covers.version + 1
  returning * into v_cover;

  return v_cover;
end;
$$;

create or replace function public.clear_couple_cover(p_couple_space_id uuid)
returns public.couple_covers
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_cover public.couple_covers;
begin
  if auth.uid() is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;

  if not public.is_active_couple_member(p_couple_space_id) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;

  delete from public.couple_covers covers
  where covers.couple_space_id = p_couple_space_id
  returning * into v_cover;

  return v_cover;
end;
$$;

revoke all on function public.set_couple_cover(text) from public, anon;
revoke all on function public.clear_couple_cover(uuid) from public, anon;
grant execute on function public.set_couple_cover(text) to authenticated;
grant execute on function public.clear_couple_cover(uuid) to authenticated;

do $$
begin
  if to_regclass('public.couple_covers') is not null
    and not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'couple_covers'
    )
  then
    alter publication supabase_realtime add table public.couple_covers;
  end if;
end $$;

commit;
