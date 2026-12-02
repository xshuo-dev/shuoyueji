-- v0.2.0 follow-up: the timeline needs the original content to open a detail
-- sheet instead of a truncated preview. Replaces get_memory_timeline with a
-- version that also returns `detail` (full note/event/anniversary/wish text)
-- and `image_paths` for notes.

begin;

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
    select
      jsonb_build_object(
        'id', n.id,
        'kind', 'note',
        'occurred_on', n.author_local_date,
        'title', left(n.body, 80),
        'subtitle', null,
        'detail', n.body,
        'image_count', cardinality(n.image_paths),
        'image_paths', to_jsonb(n.image_paths),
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

    select
      jsonb_build_object(
        'id', e.id,
        'kind', 'event',
        'occurred_on', (e.starts_at at time zone 'utc')::date,
        'title', e.title,
        'subtitle', e.event_type::text,
        'detail', e.description,
        'image_count', 0,
        'image_paths', '[]'::jsonb,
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

    select
      jsonb_build_object(
        'id', a.id,
        'kind', 'anniversary',
        'occurred_on', a.date,
        'title', a.title,
        'subtitle', a.type,
        'detail', null,
        'image_count', 0,
        'image_paths', '[]'::jsonb,
        'ref_table', 'anniversaries'
      ),
      a.date,
      a.date::timestamptz
    from public.anniversaries a
    where a.couple_space_id = p_couple_space_id
      and (p_year is null or extract(year from a.date) = p_year)
      and (p_month is null or extract(month from a.date) = p_month)

    union all

    select
      jsonb_build_object(
        'id', p.id,
        'kind', 'photo',
        'occurred_on', (p.created_at at time zone 'utc')::date,
        'title', null,
        'subtitle', null,
        'detail', null,
        'image_count', 1,
        'image_paths', jsonb_build_array(p.storage_path),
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

    select
      jsonb_build_object(
        'id', b.id,
        'kind', 'wish_completed',
        'occurred_on', (b.completed_at at time zone 'utc')::date,
        'title', b.title,
        'subtitle', b.photo_path,
        'detail', b.note,
        'image_count', case when b.photo_path is null then 0 else 1 end,
        'image_paths', case when b.photo_path is null then '[]'::jsonb
                            else jsonb_build_array(b.photo_path) end,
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

commit;
