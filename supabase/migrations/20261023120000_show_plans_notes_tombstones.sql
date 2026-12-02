-- Plans and notes are removed by stamping `deleted_at`, but both tables' SELECT
-- policies hid tombstone rows. An `authenticated` UPDATE that set `deleted_at`
-- therefore died with 42501 for the creator, and even where it landed the
-- Realtime event was dropped for the partner because the new row failed their
-- SELECT check. Making tombstones visible to active couple members fixes both;
-- every read path already filters `deleted_at` out.
--
-- Paired with 20261023120100, which blanks the content of a row as it is
-- stamped, so this wider visibility never exposes a deleted body to the partner.
--
-- Wrapped in a transaction so a failure can never leave a table between the
-- DROP and the CREATE: no SELECT policy at all means RLS returns zero rows to
-- every authenticated user, i.e. the plans and notes pages read empty.

begin;

drop policy if exists "plans_select_active_couple" on public.plans;
create policy "plans_select_active_couple"
  on public.plans
  for select
  to authenticated
  using (public.is_active_couple_member(couple_space_id));

drop policy if exists "notes_select_active_couple" on public.notes;
create policy "notes_select_active_couple"
  on public.notes
  for select
  to authenticated
  using (public.is_active_couple_member(couple_space_id));

commit;
