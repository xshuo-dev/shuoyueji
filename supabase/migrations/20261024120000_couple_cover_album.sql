-- Shared cover photo album (1-12 photos) per couple space.
--
-- Extends the single-cover model: `couple_cover_photos` holds the ordered
-- album; the legacy `couple_covers` pointer is kept in sync with the first
-- active photo so older builds keep showing a cover. All writes go through
-- RPCs that validate membership, path ownership and object existence.

begin;

create table if not exists public.couple_cover_photos (
  id uuid primary key default gen_random_uuid(),
  couple_space_id uuid not null references public.couple_spaces (id) on delete cascade,
  storage_path text not null,
  sort_index integer not null,
  uploaded_by uuid not null references public.profiles (id),
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now()),
  deleted_at timestamptz,
  revision bigint not null default 1,
  client_request_id uuid,
  constraint couple_cover_photos_revision_check check (revision > 0),
  constraint couple_cover_photos_path_check check (
    storage_path like couple_space_id::text || '/%'
    and storage_path ~ '\.(jpg|png|webp)$'
  )
);

-- One live row per storage object; makes the legacy-pointer backfill and
-- client retries idempotent.
create unique index if not exists couple_cover_photos_active_path_key
  on public.couple_cover_photos (couple_space_id, storage_path)
  where deleted_at is null;

create unique index if not exists couple_cover_photos_request_key
  on public.couple_cover_photos (client_request_id)
  where client_request_id is not null;

create index if not exists couple_cover_photos_space_active_idx
  on public.couple_cover_photos (couple_space_id, sort_index)
  where deleted_at is null;

alter table public.couple_cover_photos enable row level security;

revoke all on public.couple_cover_photos from anon;
revoke insert, update, delete on public.couple_cover_photos from authenticated;
grant select on public.couple_cover_photos to authenticated;

-- Members read the full history (tombstones included) so sync can converge.
drop policy if exists "couple_cover_photos_read_active_members" on public.couple_cover_photos;
create policy "couple_cover_photos_read_active_members"
  on public.couple_cover_photos
  for select
  to authenticated
  using (public.is_active_couple_member(couple_space_id));

-- Keep the legacy single-cover pointer aligned with the album's first photo.
create or replace function public.sync_couple_cover_pointer()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_space_id uuid;
  v_first record;
begin
  v_space_id := coalesce(new.couple_space_id, old.couple_space_id);

  select p.storage_path, p.uploaded_by
    into v_first
  from public.couple_cover_photos p
  where p.couple_space_id = v_space_id
    and p.deleted_at is null
  order by p.sort_index asc
  limit 1;

  if v_first is null then
    delete from public.couple_covers c
    where c.couple_space_id = v_space_id;
  else
    insert into public.couple_covers (
      couple_space_id, object_path, updated_by, updated_at, version
    )
    values (
      v_space_id, v_first.storage_path, v_first.uploaded_by,
      timezone('utc', now()), 1
    )
    on conflict (couple_space_id) do update
    set object_path = excluded.object_path,
        updated_by = excluded.updated_by,
        updated_at = excluded.updated_at,
        version = public.couple_covers.version + 1;
  end if;

  return coalesce(new, old);
end;
$$;

drop trigger if exists couple_cover_photos_sync_pointer on public.couple_cover_photos;
create trigger couple_cover_photos_sync_pointer
  after insert or update or delete on public.couple_cover_photos
  for each row execute function public.sync_couple_cover_pointer();

-- Backfill: an existing single cover becomes the album's first photo.
insert into public.couple_cover_photos (
  couple_space_id, storage_path, sort_index, uploaded_by, created_at, updated_at
)
select c.couple_space_id, c.object_path, 0, c.updated_by, c.updated_at, c.updated_at
from public.couple_covers c
on conflict do nothing;

-- Storage: read objects referenced by the live album (in addition to the
-- legacy pointer and the caller's own folder).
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
      or exists (
        select 1
        from public.couple_cover_photos photos
        where photos.storage_path = storage.objects.name
          and photos.deleted_at is null
          and public.is_active_couple_member(photos.couple_space_id)
      )
      or (storage.foldername(name))[2] = auth.uid()::text
    )
  );

-- Delete: own folder, and only objects no longer referenced by the pointer
-- or the live album.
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
    and not exists (
      select 1
      from public.couple_cover_photos photos
      where photos.storage_path = storage.objects.name
        and photos.deleted_at is null
    )
  );

create or replace function public.add_cover_photo(
  p_storage_path text,
  p_client_request_id uuid
)
returns public.couple_cover_photos
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_space_id uuid;
  v_uploader_id uuid;
  v_photo public.couple_cover_photos;
  v_count integer;
  v_next_index integer;
begin
  if auth.uid() is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;

  if p_storage_path is null
    or array_length(string_to_array(p_storage_path, '/'), 1) is distinct from 3
    or p_storage_path !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f-]{36}\.(jpg|png|webp)$'
  then
    raise exception 'invalid cover object path' using errcode = '22023';
  end if;

  v_space_id := split_part(p_storage_path, '/', 1)::uuid;
  v_uploader_id := split_part(p_storage_path, '/', 2)::uuid;

  if v_uploader_id is distinct from auth.uid() then
    raise exception 'cover path must belong to the caller' using errcode = '42501';
  end if;

  if not public.is_active_couple_member(v_space_id) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;

  -- Idempotent retry: the same client request returns the original row.
  if p_client_request_id is not null then
    select * into v_photo
    from public.couple_cover_photos p
    where p.client_request_id = p_client_request_id;
    if found then
      return v_photo;
    end if;
  end if;

  if not exists (
    select 1
    from storage.objects objects
    where objects.bucket_id = 'couple-covers'
      and objects.name = p_storage_path
  ) then
    raise exception 'cover object not found' using errcode = 'PT404';
  end if;

  select count(*), coalesce(max(p.sort_index) + 1, 0)
    into v_count, v_next_index
  from public.couple_cover_photos p
  where p.couple_space_id = v_space_id
    and p.deleted_at is null;

  if v_count >= 12 then
    raise exception 'cover album is full (12 photos)' using errcode = '22023';
  end if;

  insert into public.couple_cover_photos (
    couple_space_id, storage_path, sort_index, uploaded_by, client_request_id
  )
  values (
    v_space_id, p_storage_path, v_next_index, auth.uid(), p_client_request_id
  )
  returning * into v_photo;

  return v_photo;
end;
$$;

create or replace function public.delete_cover_photo(
  p_photo_id uuid,
  p_revision bigint
)
returns public.couple_cover_photos
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_photo public.couple_cover_photos;
  v_rest record;
  v_index integer;
begin
  if auth.uid() is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;

  select * into v_photo
  from public.couple_cover_photos p
  where p.id = p_photo_id
  for update;

  if not found then
    raise exception 'cover photo not found' using errcode = 'PT404';
  end if;

  if not public.is_active_couple_member(v_photo.couple_space_id) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;

  if v_photo.deleted_at is not null then
    return v_photo;
  end if;

  if v_photo.revision is distinct from p_revision then
    raise exception 'cover photo changed; refresh and retry' using errcode = '40001';
  end if;

  update public.couple_cover_photos p
  set deleted_at = timezone('utc', now()),
      updated_at = timezone('utc', now()),
      revision = p.revision + 1
  where p.id = p_photo_id
  returning * into v_photo;

  -- Compact the remaining order so clients always see 0..n-1.
  v_index := 0;
  for v_rest in
    select p.id
    from public.couple_cover_photos p
    where p.couple_space_id = v_photo.couple_space_id
      and p.deleted_at is null
    order by p.sort_index asc
  loop
    update public.couple_cover_photos p
    set sort_index = v_index,
        updated_at = timezone('utc', now())
    where p.id = v_rest.id
      and p.sort_index is distinct from v_index;
    v_index := v_index + 1;
  end loop;

  return v_photo;
end;
$$;

create or replace function public.reorder_cover_photos(
  p_couple_space_id uuid,
  p_photo_ids uuid[]
)
returns setof public.couple_cover_photos
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_active uuid[];
  v_index integer;
begin
  if auth.uid() is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;

  if not public.is_active_couple_member(p_couple_space_id) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;

  select array_agg(p.id order by p.sort_index asc)
    into v_active
  from public.couple_cover_photos p
  where p.couple_space_id = p_couple_space_id
    and p.deleted_at is null;

  if v_active is null then
    v_active := array[]::uuid[];
  end if;

  if p_photo_ids is null
    or array_length(p_photo_ids, 1) is distinct from coalesce(array_length(v_active, 1), 0)
    or (select coalesce(bool_and(id = any(v_active)), true) from unnest(p_photo_ids) as u(id)) is false
    or (select count(distinct id) from unnest(p_photo_ids) as u(id)) is distinct from array_length(p_photo_ids, 1)
  then
    raise exception 'cover album changed; refresh and retry' using errcode = '40001';
  end if;

  -- Two passes keep intermediate states free of duplicate indexes.
  for v_index in 1 .. coalesce(array_length(p_photo_ids, 1), 0) loop
    update public.couple_cover_photos p
    set sort_index = -(v_index),
        updated_at = timezone('utc', now())
    where p.id = p_photo_ids[v_index];
  end loop;

  update public.couple_cover_photos p
  set sort_index = -p.sort_index - 1,
      updated_at = timezone('utc', now())
  where p.couple_space_id = p_couple_space_id
    and p.deleted_at is null
    and p.sort_index < 0;

  return query
  select *
  from public.couple_cover_photos p
  where p.couple_space_id = p_couple_space_id
    and p.deleted_at is null
  order by p.sort_index asc;
end;
$$;

-- Legacy single-cover writes keep working: they replace the whole album.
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

  update public.couple_cover_photos p
  set deleted_at = timezone('utc', now()),
      updated_at = timezone('utc', now()),
      revision = p.revision + 1
  where p.couple_space_id = v_space_id
    and p.deleted_at is null
    and p.storage_path is distinct from p_object_path;

  insert into public.couple_cover_photos (
    couple_space_id, storage_path, sort_index, uploaded_by
  )
  values (v_space_id, p_object_path, 0, auth.uid())
  on conflict do nothing;

  -- The pointer trigger keeps couple_covers aligned; read it back.
  select * into v_cover
  from public.couple_covers c
  where c.couple_space_id = v_space_id;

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

  update public.couple_cover_photos p
  set deleted_at = timezone('utc', now()),
      updated_at = timezone('utc', now()),
      revision = p.revision + 1
  where p.couple_space_id = p_couple_space_id
    and p.deleted_at is null;

  select * into v_cover
  from public.couple_covers c
  where c.couple_space_id = p_couple_space_id;

  return v_cover;
end;
$$;

revoke all on function public.add_cover_photo(text, uuid) from public, anon;
revoke all on function public.delete_cover_photo(uuid, bigint) from public, anon;
revoke all on function public.reorder_cover_photos(uuid, uuid[]) from public, anon;
grant execute on function public.add_cover_photo(text, uuid) to authenticated;
grant execute on function public.delete_cover_photo(uuid, bigint) to authenticated;
grant execute on function public.reorder_cover_photos(uuid, uuid[]) to authenticated;

do $$
begin
  if to_regclass('public.couple_cover_photos') is not null
    and not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'couple_cover_photos'
    )
  then
    alter publication supabase_realtime add table public.couple_cover_photos;
  end if;
end $$;

commit;
