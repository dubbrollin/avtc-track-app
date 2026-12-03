-- 2026-12-08: Parent Call Board (Riley, Dec 3: "all the alerts should just go to the call board; parents can check from there").
-- Every parent can see the calls for a meet their athlete is scheduled to be at. Calls no longer go to phones.
-- Two new read-only functions; the two "who to alert" functions now return nobody. Needs 2026-12-04-staging-volunteers.sql first.
begin;

-- The meets whose board this sign-in may open, from today on. Parents: meets their certified athlete is on (a team at the meet,
-- not answered "not coming"); never a practice meet. Staff (can_stage): every meet, so they can try the board on a practice meet.
create or replace function public.call_board_meets()
returns table(id uuid, name text, meet_date date, is_practice boolean, athletes text[])
language sql stable security definer set search_path to 'public' as $$
  with me as (select lower(coalesce(auth.jwt()->>'email','')) as email, coalesce(public.can_stage(), false) as staff),
  mine as (
    select m.id as meet_id, array_agg(distinct r.first_name order by r.first_name) as athletes
      from me
      join public.registrations r on lower(r.email) = me.email and me.email <> ''
       and r.status = 'verified' and coalesce(r.sport,'Track & Field') = 'Track & Field'
      join public.meets m on m.meet_date >= public.stage_today() and not coalesce(m.is_practice,false) and m.status <> 'archived'
       and r.season_year = coalesce(m.season_year, public.current_season())
       and (coalesce(cardinality(m.team_codes),0) = 0 or r.team_code = any(m.team_codes))
      left join public.meet_attendance a on a.meet_id = m.id and a.registration_id = r.id
     where a.attending is distinct from false
     group by m.id
  )
  select m.id, m.name, m.meet_date, coalesce(m.is_practice,false), coalesce(mine.athletes, '{}')
    from public.meets m cross join me
    left join mine on mine.meet_id = m.id
   where mine.meet_id is not null
      or (me.staff and (coalesce(m.is_practice,false) or (m.status <> 'archived' and m.meet_date >= public.stage_today())))
   order by coalesce(m.is_practice,false), m.meet_date, m.name
$$;
revoke all on function public.call_board_meets() from public, anon;
grant execute on function public.call_board_meets() to authenticated;

-- The board itself: calls from Meet Day Staging and calls marked Made in the Call Room, newest first. Only event wording,
-- call level and time; the only athlete names are the viewer's own (those entered in the called event, or in a called division).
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
    select c.id::text as id, c.at, 'staging' as source,
           case c.level when 1 then '1st call' when 2 then '2nd call' else 'Final call' end as label,
           c.level, array_to_string(c.ev_nos,' + ') as ev, c.title,
           coalesce((select jsonb_agg(distinct k.first_name) from kids k
                      where exists (select 1 from public.entries e join public.meet_events ev on ev.id = e.meet_event_id
                                     where e.registration_id = k.id and ev.meet_id = c.meet_id and ev.code = c.event_code and ev.is_relay = c.is_relay)),
                    '[]'::jsonb) as yours,
           coalesce((select jsonb_agg(distinct k.first_name) from kids k
                      where exists (select 1 from jsonb_array_elements(c.groups) g where g->>'division' = k.division and g->>'gender' = k.gender)),
                    '[]'::jsonb) as age_group
      from public.stage_calls c where c.meet_id = p_meet
    union all
    select mk.id::text, mk.at, 'schedule',
           coalesce(sc.calls -> mk.call_idx ->> 'label', 'Call'), null::int, coalesce(s.ev_no,''), s.name,
           coalesce((select jsonb_agg(distinct k.first_name) from kids k
                      where exists (select 1 from public.entries e where e.registration_id = k.id and e.meet_event_id = s.meet_event_id)), '[]'::jsonb),
           coalesce((select jsonb_agg(distinct k.first_name) from kids k
                      join public.meet_events ev on ev.id = s.meet_event_id and ev.division = k.division and ev.gender = k.gender), '[]'::jsonb)
      from public.meet_call_marks mk
      join public.meet_schedule s on s.id = mk.schedule_id
      left join public.call_schemes sc on sc.id = s.scheme_id
     where mk.meet_id = p_meet and mk.state = 'made'
  )
  select coalesce(jsonb_agg(to_jsonb(x) order by x.at desc), '[]'::jsonb) into v_calls
    from (select * from calls order by at desc limit 200) x;
  return jsonb_build_object(
    'meet', jsonb_build_object('name', v_meet.name, 'date', v_meet.meet_date, 'is_practice', v_meet.is_practice, 'athletes', to_jsonb(v_meet.athletes)),
    'paused_at', (select paused_at from public.meet_clock where meet_id = p_meet),
    'calls', v_calls);
end $$;
revoke all on function public.call_board(uuid) from public, anon;
grant execute on function public.call_board(uuid) to authenticated;

-- Calls no longer go to phones: nobody is returned, so call-notify sends nothing even from a page saved before this change.
-- (To bring phone alerts back, run these two functions again from 2026-12-02-call-alerts.sql and 2026-12-03-stage-calls.sql.)
create or replace function public.call_notify_targets(p_schedule uuid)
returns table(email text, athletes text[], division_athletes text[], push jsonb)
language sql stable security definer set search_path to 'public' as $$
  select null::text, null::text[], null::text[], null::jsonb where false
$$;
revoke all on function public.call_notify_targets(uuid) from public, anon, authenticated;
grant execute on function public.call_notify_targets(uuid) to service_role;

create or replace function public.stage_call_targets(p_call uuid)
returns table(email text, athletes text[], division_athletes text[], push jsonb)
language sql stable security definer set search_path to 'public' as $$
  select null::text, null::text[], null::text[], null::jsonb where false
$$;
revoke all on function public.stage_call_targets(uuid) from public, anon, authenticated;
grant execute on function public.stage_call_targets(uuid) to service_role;

notify pgrst, 'reload schema';
commit;
