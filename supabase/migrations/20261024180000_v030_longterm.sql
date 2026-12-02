-- v0.3.0 long-term experience (V030-A):
--   * get_annual_report        real counts only, no synthesised numbers
--   * get_upcoming_festivals   anniversaries, birthdays and fixed couple days
--   * export_memory_bundle     user-initiated JSON bundle with a server checksum;
--                              sealed time letters never export their body

begin;

-- ─── 年度报告 ──────────────────────────────────────────────────────────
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
      select (current_date - min(a.date)) from public.anniversaries a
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

-- ─── 节日惊喜提醒 ──────────────────────────────────────────────────────
create or replace function public.get_upcoming_festivals(
  p_couple_space_id uuid,
  p_days integer default 60
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_days integer := least(greatest(coalesce(p_days, 60), 1), 366);
  v_today date := current_date;
  v_result jsonb;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_couple_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(item order by item_date asc, item_title asc), '[]'::jsonb)
  into v_result
  from (
    -- anniversaries (yearly occurrence of the recorded month/day)
    select
      jsonb_build_object(
        'title', a.title,
        'date', candidate.occurrence,
        'source', 'anniversary',
        'days_until', candidate.occurrence - v_today,
        'ref_id', a.id
      ) as item,
      candidate.occurrence as item_date,
      a.title as item_title
    from public.anniversaries a
    cross join lateral (
      select make_date(
        case when make_date(extract(year from v_today)::integer,
                            extract(month from a.date)::integer,
                            extract(day from a.date)::integer) >= v_today
             then extract(year from v_today)::integer
             else extract(year from v_today)::integer + 1 end,
        extract(month from a.date)::integer,
        extract(day from a.date)::integer
      ) as occurrence
    ) candidate
    where a.couple_space_id = p_couple_space_id
      and candidate.occurrence - v_today between 0 and v_days

    union all

    -- partner + self birthdays (profiles.birthday is a date, year may be any)
    select
      jsonb_build_object(
        'title', coalesce(p.display_name, '生日') || '的生日',
        'date', candidate.occurrence,
        'source', 'birthday',
        'days_until', candidate.occurrence - v_today,
        'ref_id', p.id
      ),
      candidate.occurrence,
      coalesce(p.display_name, '生日')
    from public.profiles p
    join public.couple_memberships cm
      on cm.profile_id = p.id
     and cm.couple_space_id = p_couple_space_id
     and cm.status = 'active'
    cross join lateral (
      select make_date(
        case when make_date(extract(year from v_today)::integer,
                            extract(month from p.birthday)::integer,
                            extract(day from p.birthday)::integer) >= v_today
             then extract(year from v_today)::integer
             else extract(year from v_today)::integer + 1 end,
        extract(month from p.birthday)::integer,
        extract(day from p.birthday)::integer
      ) as occurrence
    ) candidate
    where p.birthday is not null
      and candidate.occurrence - v_today between 0 and v_days

    union all

    -- fixed couple days we can state honestly (no lunar conversion here)
    select
      jsonb_build_object(
        'title', fixed.title,
        'date', candidate.occurrence,
        'source', 'festival',
        'days_until', candidate.occurrence - v_today,
        'ref_id', null
      ),
      candidate.occurrence,
      fixed.title
    from (values
      (2, 14, '情人节'),
      (5, 20, '520 告白日'),
      (5, 21, '521 也爱你'),
      (12, 24, '平安夜'),
      (12, 25, '圣诞节')
    ) as fixed(month, day, title)
    cross join lateral (
      select make_date(
        case when make_date(extract(year from v_today)::integer, fixed.month, fixed.day) >= v_today
             then extract(year from v_today)::integer
             else extract(year from v_today)::integer + 1 end,
        fixed.month, fixed.day
      ) as occurrence
    ) candidate
    where candidate.occurrence - v_today between 0 and v_days
  ) ranked;
  return v_result;
end;
$$;

revoke all on function public.get_upcoming_festivals(uuid, integer) from public;
revoke all on function public.get_upcoming_festivals(uuid, integer) from anon;
grant execute on function public.get_upcoming_festivals(uuid, integer)
  to authenticated;

-- ─── 回忆导出 ──────────────────────────────────────────────────────────
create or replace function public.export_memory_bundle(p_couple_space_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_payload jsonb;
  v_checksum text;
  v_generated_at timestamptz := timezone('utc', now());
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_couple_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;

  select jsonb_build_object(
    'schema_version', 'v0.3.0',
    'couple_space_id', p_couple_space_id,
    'generated_at', v_generated_at,
    'notes', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'id', n.id,
        'author_profile_id', n.author_profile_id,
        'authored_at', n.authored_at,
        'author_local_date', n.author_local_date,
        'body', n.body,
        'image_paths', to_jsonb(n.image_paths)
      ) order by n.authored_at), '[]'::jsonb)
      from public.notes n
      where n.couple_space_id = p_couple_space_id and n.deleted_at is null
    ),
    'cover_photos', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'id', p.id,
        'storage_path', p.storage_path,
        'created_at', p.created_at,
        'uploaded_by', p.uploaded_by
      ) order by p.created_at), '[]'::jsonb)
      from public.couple_cover_photos p
      where p.couple_space_id = p_couple_space_id and p.deleted_at is null
    ),
    'calendar_events', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'id', e.id,
        'title', e.title,
        'description', e.description,
        'event_type', e.event_type,
        'starts_at', e.starts_at,
        'all_day', e.all_day
      ) order by e.starts_at), '[]'::jsonb)
      from public.calendar_events e
      where e.couple_space_id = p_couple_space_id and e.deleted_at is null
    ),
    'anniversaries', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'id', a.id, 'type', a.type, 'title', a.title, 'date', a.date
      ) order by a.date), '[]'::jsonb)
      from public.anniversaries a
      where a.couple_space_id = p_couple_space_id
    ),
    'bucket_items', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'id', b.id,
        'title', b.title,
        'note', b.note,
        'completed_at', b.completed_at,
        'completed_by', b.completed_by,
        'photo_path', b.photo_path
      ) order by b.sort_index), '[]'::jsonb)
      from public.couple_bucket_items b
      where b.couple_space_id = p_couple_space_id and b.deleted_at is null
    ),
    -- sealed letters keep metadata only; the body is exported only once the
    -- database clock delivered it (same rule as the UI)
    'time_letters', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'id', l.id,
        'author_profile_id', l.author_profile_id,
        'recipient_profile_id', l.recipient_profile_id,
        'title', case when timezone('utc', now()) >= l.deliver_at then l.title else null end,
        'body', case when timezone('utc', now()) >= l.deliver_at then l.body else null end,
        'deliver_at', l.deliver_at,
        'opened_at', l.opened_at,
        'sealed', timezone('utc', now()) < l.deliver_at
      ) order by l.deliver_at), '[]'::jsonb)
      from public.couple_time_letters l
      where l.couple_space_id = p_couple_space_id and l.deleted_at is null
    ),
    'timeline', public.get_memory_timeline(p_couple_space_id)
  ) into v_payload;

  v_checksum := encode(extensions.digest(v_payload::text, 'sha256'), 'hex');

  return jsonb_build_object(
    'schema_version', 'v0.3.0',
    'generated_at', v_generated_at,
    'checksum_sha256', v_checksum,
    'payload', v_payload
  );
end;
$$;

revoke all on function public.export_memory_bundle(uuid) from public;
revoke all on function public.export_memory_bundle(uuid) from anon;
grant execute on function public.export_memory_bundle(uuid) to authenticated;

commit;
