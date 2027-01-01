-- 2026-12-31: Call Board by event.
-- One box per event on the Call Board (owner, Dec 31, 2026): every event at the meet with its 1st, 2nd and 3rd call.
--   * call_board: each call also says which event it is for, and only the latest call per event and level is sent, with no
--     200-call limit (a full meet has 130 events x 3 calls; the early ones would have lost their times).
--   * call_board_events (new, read only): the meet's event list, asked for about once a minute. Same people may read it as
--     call_board. The only athlete names in it are the viewer's own.
-- Pages from before this change keep working. Needs 2026-12-08-call-board.sql.
begin;

create or replace function public.call_board(p_meet uuid) returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
declare v_email text := lower(coalesce(auth.jwt()->>'email','')); v_meet record; v_calls jsonb;
begin
  select * into v_meet from public.call_board_meets() b where b.id = p_meet;
  if v_meet.id is null then
    raise exception 'This call board is for families with an athlete at the meet.' using errcode = '42501';
  end if;
  with kids as (
    select r.id, r.first_name, r.division, r.gender
      from public.meets m
      join public.registrations r on lower(r.email) = v_email and v_email <> '' and r.status = 'verified'
       and coalesce(r.sport,'Track & Field') = 'Track & Field'
       and r.season_year = coalesce(m.season_year, public.current_season())
       and (coalesce(cardinality(m.team_codes),0) = 0 or r.team_code = any(m.team_codes))
      left join public.meet_attendance a on a.meet_id = m.id and a.registration_id = r.id
     where m.id = p_meet and a.attending is distinct from false
  ),
  calls as (
    (select distinct on (c.event_code, c.is_relay, c.groups, c.level) c.id::text as id, c.at, 'staging' as source,
           case c.level when 1 then '1st call' when 2 then '2nd call' else 'Final call' end as label,
           c.level, array_to_string(c.ev_nos,' + ') as ev, c.title,
           coalesce((select jsonb_agg(distinct k.first_name) from kids k
                      where exists (select 1 from public.entries e join public.meet_events ev on ev.id = e.meet_event_id
                                     where e.registration_id = k.id and ev.meet_id = c.meet_id and ev.code = c.event_code and ev.is_relay = c.is_relay)),
                    '[]'::jsonb) as yours,
           coalesce((select jsonb_agg(distinct k.first_name) from kids k
                      where exists (select 1 from jsonb_array_elements(c.groups) g where g->>'division' = k.division and g->>'gender' = k.gender)),
                    '[]'::jsonb) as age_group,
           c.event_code, c.is_relay, c.groups, null::uuid as schedule_id
      from public.stage_calls c where c.meet_id = p_meet
     order by c.event_code, c.is_relay, c.groups, c.level, c.at desc)
    union all
    select mk.id::text, mk.at, 'schedule',
           coalesce(sc.calls -> mk.call_idx ->> 'label', 'Call'), null::int, coalesce(s.ev_no,''), s.name,
           coalesce((select jsonb_agg(distinct k.first_name) from kids k
                      where exists (select 1 from public.entries e where e.registration_id = k.id and e.meet_event_id = s.meet_event_id)), '[]'::jsonb),
           coalesce((select jsonb_agg(distinct k.first_name) from kids k
                      join public.meet_events ev on ev.id = s.meet_event_id and ev.division = k.division and ev.gender = k.gender), '[]'::jsonb),
           le.code, le.is_relay, case when le.id is not null then jsonb_build_array(jsonb_build_object('division', le.division, 'gender', le.gender)) end, s.id
      from public.meet_call_marks mk
      join public.meet_schedule s on s.id = mk.schedule_id
      left join public.call_schemes sc on sc.id = s.scheme_id
      left join public.meet_events le on le.id = s.meet_event_id
     where mk.meet_id = p_meet and mk.state = 'made'
  )
  select coalesce(jsonb_agg(to_jsonb(x) order by x.at desc), '[]'::jsonb) into v_calls
    from (select * from calls order by at desc limit 3000) x;
  return jsonb_build_object(
    'meet', jsonb_build_object('name', v_meet.name, 'date', v_meet.meet_date, 'is_practice', v_meet.is_practice, 'athletes', to_jsonb(v_meet.athletes)),
    'paused_at', (select paused_at from public.meet_clock where meet_id = p_meet),
    'calls', v_calls);
end $$;
revoke all on function public.call_board(uuid) from public, anon;
grant execute on function public.call_board(uuid) to authenticated;

-- The meet's event list for the board.
create or replace function public.call_board_events(p_meet uuid) returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
declare v_email text := lower(coalesce(auth.jwt()->>'email','')); v_meet record;
begin
  select * into v_meet from public.call_board_meets() b where b.id = p_meet;
  if v_meet.id is null then
    raise exception 'This call board is for families with an athlete at the meet.' using errcode = '42501';
  end if;
  return (
    with kids as (
    select r.id, r.first_name, r.division, r.gender
      from public.meets m
      join public.registrations r on lower(r.email) = v_email and v_email <> '' and r.status = 'verified'
       and coalesce(r.sport,'Track & Field') = 'Track & Field'
       and r.season_year = coalesce(m.season_year, public.current_season())
       and (coalesce(cardinality(m.team_codes),0) = 0 or r.team_code = any(m.team_codes))
      left join public.meet_attendance a on a.meet_id = m.id and a.registration_id = r.id
     where m.id = p_meet and a.attending is distinct from false
    )
    select jsonb_build_object(
      'events', coalesce((select jsonb_agg(jsonb_build_object(
          'code', ev.code, 'name', ev.name, 'division', ev.division, 'gender', ev.gender, 'is_relay', ev.is_relay, 'is_field', ev.is_field,
          'event_number', ev.event_number,
          'yours', coalesce((select jsonb_agg(distinct k.first_name) from kids k join public.entries e on e.registration_id = k.id where e.meet_event_id = ev.id), '[]'::jsonb),
          'age_group', coalesce((select jsonb_agg(distinct k.first_name) from kids k where k.division = ev.division and k.gender = ev.gender), '[]'::jsonb)))
        from public.meet_events ev where ev.meet_id = p_meet), '[]'::jsonb),
      'schedule', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'ev_no', s.ev_no, 'name', s.name) order by s.start_at nulls last, s.sort)
        from public.meet_schedule s where s.meet_id = p_meet and s.meet_event_id is null), '[]'::jsonb)));
end $$;
revoke all on function public.call_board_events(uuid) from public, anon;
grant execute on function public.call_board_events(uuid) to authenticated;

notify pgrst, 'reload schema';
commit;
