-- Companion to 20261023120000. Widening SELECT to cover tombstones would leave a
-- deleted plan title or note body readable by the partner forever, so the content
-- is replaced with a fixed marker at the moment the row is stamped. The id, author
-- and timestamps survive -- enough for Realtime to deliver the change and for the
-- client to drop the entry, not enough to read back what was deleted.
--
-- A marker rather than an empty string because `plans_title_check` needs one
-- non-blank character and `notes_content_check` needs a body or an image; no read
-- path renders a tombstone, so the text is never shown.
--
-- Storage objects referenced by a deleted note are out of reach here:
-- `storage.protect_delete()` blocks SQL deletes, so clearing `image_paths` only
-- orphans them. Reclaiming them needs a caller-side Storage API delete.
--
-- The two backfill UPDATEs below are the only irreversible statements in this
-- set, so they run in one transaction with the trigger creation: either the
-- marker function is installed and applied, or nothing at all changes.

begin;

create or replace function public.destroy_deleted_entry_content()
returns trigger
language plpgsql
as $$
begin
  if new.deleted_at is not null and old.deleted_at is null then
    if tg_table_name = 'plans' then
      new.title := '[redacted]';
      new.body := null;
    elsif tg_table_name = 'notes' then
      new.body := '[redacted]';
      new.image_paths := '{}'::text[];
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists destroy_deleted_entry_content on public.plans;
create trigger destroy_deleted_entry_content
  before update on public.plans
  for each row execute function public.destroy_deleted_entry_content();

drop trigger if exists destroy_deleted_entry_content on public.notes;
create trigger destroy_deleted_entry_content
  before update on public.notes
  for each row execute function public.destroy_deleted_entry_content();

-- Rows already stamped before this trigger existed keep their content, and the
-- trigger will never revisit them because `old.deleted_at` is no longer null.
-- Runs as the migration owner, so RLS does not apply.
update public.plans
   set title = '[redacted]', body = null
 where deleted_at is not null
   and (title <> '[redacted]' or body is not null);

update public.notes
   set body = '[redacted]', image_paths = '{}'
 where deleted_at is not null
   and (body <> '[redacted]' or coalesce(array_length(image_paths, 1), 0) > 0);

commit;
