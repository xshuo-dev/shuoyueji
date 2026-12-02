-- Fix annual-report day count to be inclusive, matching the home card
-- ("我们已经一起走过 5 天" from 2026-10-20 on 2026-10-24).
-- Local only until the production migration is approved.

begin;

create or replace function public.get_annual_report(
  p_couple_space_id uuid,
  p_year integer default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_year integer := coalesce(p_year, extract(year from current_date)::integer);
  v_start date := make_date(coalesce(p_year, extract(year from current_date)::integer), 1, 1);
  v_end date := v_start + interval '1 year';
  v_result jsonb;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_couple_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;
  if v_year < 2000 or v_year > extract(year from current_date)::integer + 1 then
    raise exception 'invalid_report_year' using errcode = '22023';
  end if;

  select jsonb_build_object(
    'year', v_year,
    'notes_count', (
      select count(*) from public.notes n
      where n.couple_space_id = p_couple_space_id
        and n.deleted_at is null
        and n.author_local_date >= v_start and n.author_local_date < v_end
    ),
    'notes_characters', (
      select coalesce(sum(char_length(n.body)), 0) from public.notes n
      where n.couple_space_id = p_couple_space_id
        and n.deleted_at is null
        and n.author_local_date >= v_start and n.author_local_date < v_end
    ),
    'photos_count', (
      select count(*) from public.couple_cover_photos p
      where p.couple_space_id = p_couple_space_id
        and p.deleted_at is null
        and (p.created_at at time zone 'utc')::date >= v_start
        and (p.created_at at time zone 'utc')::date < v_end
    ),
    'events_count', (
      select count(*) from public.calendar_events e
      where e.couple_space_id = p_couple_space_id
        and e.deleted_at is null
        and (e.starts_at at time zone 'utc')::date >= v_start
        and (e.starts_at at time zone 'utc')::date < v_end
    ),
    'date_plans_count', (
      select count(*) from public.calendar_events e
      where e.couple_space_id = p_couple_space_id
        and e.deleted_at is null
        and e.event_type = 'date_plan'
        and (e.starts_at at time zone 'utc')::date >= v_start
        and (e.starts_at at time zone 'utc')::date < v_end
    ),
    'completed_wishes_count', (
      select count(*) from public.couple_bucket_items b
      where b.couple_space_id = p_couple_space_id
        and b.deleted_at is null
        and b.completed_at is not null
        and (b.completed_at at time zone 'utc')::date >= v_start
        and (b.completed_at at time zone 'utc')::date < v_end
    ),
    'open_wishes_count', (
      select count(*) from public.couple_bucket_items b
      where b.couple_space_id = p_couple_space_id
        and b.deleted_at is null
        and b.completed_at is null
    ),
    'letters_written_count', (
      select count(*) from public.couple_time_letters l
      where l.couple_space_id = p_couple_space_id
        and l.deleted_at is null
        and (l.created_at at time zone 'utc')::date >= v_start
        and (l.created_at at time zone 'utc')::date < v_end
    ),
    'opened_letters_count', (
      select count(*) from public.couple_time_letters l
      where l.couple_space_id = p_couple_space_id
        and l.deleted_at is null
        and l.opened_at is not null
        and (l.opened_at at time zone 'utc')::date >= v_start
        and (l.opened_at at time zone 'utc')::date < v_end
    ),
    'anniversaries', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'type', a.type, 'title', a.title, 'date', a.date
      ) order by a.date), '[]'::jsonb)
      from public.anniversaries a
      where a.couple_space_id = p_couple_space_id
        and extract(year from a.date) = v_year
    ),
    'months', (
      select coalesce(jsonb_object_agg(bucket.month, bucket.total order by bucket.month), '{}'::jsonb)
      from (
        select activity.month, count(*) as total
        from (
          select extract(month from n.author_local_date)::integer as month
          from public.notes n
          where n.couple_space_id = p_couple_space_id
            and n.deleted_at is null
            and n.author_local_date >= v_start and n.author_local_date < v_end
          union all
          select extract(month from (p.created_at at time zone 'utc')::date)::integer
          from public.couple_cover_photos p
          where p.couple_space_id = p_couple_space_id
            and p.deleted_at is null
            and (p.created_at at time zone 'utc')::date >= v_start
            and (p.created_at at time zone 'utc')::date < v_end
          union all
          select extract(month from (e.starts_at at time zone 'utc')::date)::integer
          from public.calendar_events e
          where e.couple_space_id = p_couple_space_id
            and e.deleted_at is null
            and (e.starts_at at time zone 'utc')::date >= v_start
            and (e.starts_at at time zone 'utc')::date < v_end
          union all
          select extract(month from (b.completed_at at time zone 'utc')::date)::integer
          from public.couple_bucket_items b
          where b.couple_space_id = p_couple_space_id
            and b.deleted_at is null
            and b.completed_at is not null
            and (b.completed_at at time zone 'utc')::date >= v_start
            and (b.completed_at at time zone 'utc')::date < v_end
        ) activity
        group by activity.month
      ) bucket
    ),
    'latest_note', (
      select left(n.body, 80) from public.notes n
      where n.couple_space_id = p_couple_space_id
        and n.deleted_at is null
        and n.author_local_date >= v_start and n.author_local_date < v_end
      order by n.authored_at desc
      limit 1
    ),
    'recent_completed_wishes', (
      select coalesce(jsonb_agg(wish.title order by wish.completed_at desc), '[]'::jsonb)
      from (
        select b.title, b.completed_at from public.couple_bucket_items b
        where b.couple_space_id = p_couple_space_id
          and b.deleted_at is null
          and b.completed_at is not null
          and (b.completed_at at time zone 'utc')::date >= v_start
          and (b.completed_at at time zone 'utc')::date < v_end
        order by b.completed_at desc
        limit 5
      ) wish
    ),
    'first_record_date', (
      select min(d) from (
        select n.author_local_date as d from public.notes n
        where n.couple_space_id = p_couple_space_id and n.deleted_at is null
        union all
        select (p.created_at at time zone 'utc')::date from public.couple_cover_photos p
        where p.couple_space_id = p_couple_space_id and p.deleted_at is null
        union all
        select (e.starts_at at time zone 'utc')::date from public.calendar_events e
        where e.couple_space_id = p_couple_space_id and e.deleted_at is null
      ) all_records
    ),
    'days_together', (
      select (current_date - min(a.date) + 1) from public.anniversaries a
      where a.couple_space_id = p_couple_space_id
        and a.type = 'relationship_start'
    )
  ) into v_result;
  return v_result;
end;
$$;

revoke all on function public.get_annual_report(uuid, integer) from public;
revoke all on function public.get_annual_report(uuid, integer) from anon;
grant execute on function public.get_annual_report(uuid, integer) to authenticated;

commit;
