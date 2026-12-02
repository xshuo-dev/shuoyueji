-- Note images: allow up to 9 private photos attached to each note.

alter table public.notes
  add column if not exists image_paths text[] not null default '{}';

alter table public.notes drop constraint if exists notes_body_check;
alter table public.notes
  add constraint notes_body_check
  check (char_length(btrim(body)) <= 4000);

alter table public.notes drop constraint if exists notes_content_check;
alter table public.notes
  add constraint notes_content_check
  check (char_length(btrim(body)) > 0 or cardinality(image_paths) > 0);

insert into storage.buckets (
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
)
values (
  'note-images',
  'note-images',
  false,
  10485760,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
set public = false,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "note_images_read_active_members" on storage.objects;
create policy "note_images_read_active_members"
  on storage.objects
  for select
  to authenticated
  using (
    bucket_id = 'note-images'
    and public.is_active_couple_member(
      ((storage.foldername(name))[1])::uuid
    )
  );

drop policy if exists "note_images_insert_own_folder" on storage.objects;
create policy "note_images_insert_own_folder"
  on storage.objects
  for insert
  to authenticated
  with check (
    bucket_id = 'note-images'
    and (storage.foldername(name))[2] = auth.uid()::text
    and public.is_active_couple_member(
      ((storage.foldername(name))[1])::uuid
    )
  );

drop policy if exists "note_images_update_own_folder" on storage.objects;
create policy "note_images_update_own_folder"
  on storage.objects
  for update
  to authenticated
  using (
    bucket_id = 'note-images'
    and (storage.foldername(name))[2] = auth.uid()::text
  )
  with check (
    bucket_id = 'note-images'
    and (storage.foldername(name))[2] = auth.uid()::text
    and public.is_active_couple_member(
      ((storage.foldername(name))[1])::uuid
    )
  );

drop policy if exists "note_images_delete_own_folder" on storage.objects;
create policy "note_images_delete_own_folder"
  on storage.objects
  for delete
  to authenticated
  using (
    bucket_id = 'note-images'
    and (storage.foldername(name))[2] = auth.uid()::text
  );
