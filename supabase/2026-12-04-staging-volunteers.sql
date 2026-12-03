-- 2026-12-04: Volunteer sign-in for Meet Day Staging, one code per team, and a change log of who entered what.
--   * A volunteer signs in with their own account, types their team's code for TODAY's meet and picks the event they are helping
--     with. That opens staging for that one meet, that day only. Birth dates are never sent to a volunteer.
--   * One volunteer at a time on each field event, and two on the running events. A volunteer can only write to the event
--     they hold. A spot is freed by signing out, switching, or 10 quiet minutes.
--   * Every heat, lane, field mark, call and result change is written to stage_log: who, which team code, which event,
--     before and after, and the time. Nobody can edit or delete the log from the app.
-- Needs 2026-12-03-stage-calls.sql first. (The staging functions below are the live versions with their guard changed to
-- "this meet" and log lines added.)
begin;

create table if not exists public.stage_codes (
  meet_id    uuid not null references public.meets(id) on delete cascade,
  team_code  text not null,                    -- 'LEAGUE' = league officials who aren't with a team
  code       text not null,
  day        date not null,                    -- the one day (Pacific) the code works
  made_by    text,
  made_at    timestamptz not null default now(),
  primary key (meet_id, team_code),
  unique (meet_id, code)
);
create table if not exists public.stage_volunteers (
  meet_id    uuid not null references public.meets(id) on delete cascade,
  email      text not null,
  day        date not null,
  team_code  text not null,
  code       text not null,                    -- a new team code signs everyone on the old one out
  name       text not null,
  area       text,                             -- T:<race> or F:<field event>
  blocked    boolean not null default false,
  freed_seat text,                             -- spot staff took back from them ...
  freed_until timestamptz,                     -- ... which they can't retake before this
  last_seen  timestamptz not null default now(),   -- holds their spot; stale after 10 minutes
  joined_at  timestamptz not null default now(),
  primary key (meet_id, email)
);
create table if not exists public.stage_code_tries (
  email text not null, meet_id uuid not null, at timestamptz not null default now()
);
create index if not exists stage_code_tries_i on public.stage_code_tries(meet_id, at);
-- no references: the log outlives anything it mentions
create table if not exists public.stage_log (
  id          bigint generated always as identity primary key,
  at          timestamptz not null default now(),
  meet_id     uuid,
  email       text,
  name        text,
  team_code   text,                            -- the team code a volunteer signed in with
  role        text not null,                   -- volunteer | staff | server
  area        text,
  action      text not null,
  event_code  text,
  subject     text,
  was         text,
  became      text,
  own_athlete boolean not null default false   -- the person changing it is the parent on that athlete's registration
);
create index if not exists stage_log_meet on public.stage_log(meet_id, at desc);

alter table public.stage_codes enable row level security;
alter table public.stage_volunteers enable row level security;
alter table public.stage_code_tries enable row level security;
alter table public.stage_log enable row level security;
revoke all on public.stage_codes, public.stage_volunteers, public.stage_code_tries from anon, authenticated;
revoke all on public.stage_log from anon, authenticated;
grant select on public.stage_log to authenticated;
drop policy if exists "admins read log" on public.stage_log;
create policy "admins read log" on public.stage_log for select to authenticated using (public.is_site_admin() or public.is_team_admin());

create or replace function public.stage_today() returns date language sql stable as $$ select (now() at time zone 'America/Los_Angeles')::date $$;
create or replace function public.stage_me() returns text language sql stable as $$ select lower(coalesce(auth.jwt()->>'email','')) $$;
-- A real meet takes volunteers on its own date; a practice meet on whatever day its code was made (it never alerts parents).
create or replace function public.stage_meet_open(p_meet uuid) returns boolean
language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.meets m where m.id = p_meet   -- (practice meets are stored as archived)
                  and (coalesce(m.is_practice,false) or (m.status <> 'archived' and m.meet_date = public.stage_today())))
$$;
create or replace function public.is_stage_volunteer(p_meet uuid) returns boolean
language sql stable security definer set search_path to 'public' as $$
  select public.stage_meet_open(p_meet) and exists (
    select 1 from public.stage_volunteers v
      join public.stage_codes c on c.meet_id = v.meet_id and c.team_code = v.team_code and c.code = v.code and c.day = public.stage_today()
     where v.meet_id = p_meet and v.email = public.stage_me() and v.day = public.stage_today() and not v.blocked)
$$;
create or replace function public.can_stage_meet(p_meet uuid) returns boolean
language sql stable security definer set search_path to 'public' as $$ select public.can_stage() or coalesce(public.is_stage_volunteer(p_meet), false) $$;
create or replace function public.stage_guard_meet(p_meet uuid) returns void
language plpgsql stable security definer set search_path to 'public' as $$
begin
  if not public.can_stage_meet(p_meet) then raise exception 'Not signed in for this meet. Volunteers: sign in with your team''s code for today.'; end if;
end $$;
revoke all on function public.stage_today(), public.stage_me(), public.stage_meet_open(uuid), public.is_stage_volunteer(uuid), public.can_stage_meet(uuid), public.stage_guard_meet(uuid) from public, anon;
grant execute on function public.stage_today(), public.stage_me(), public.is_stage_volunteer(uuid), public.can_stage_meet(uuid) to authenticated, service_role;

-- ---------- spots: one per field event, two on the running events ----------
create or replace function public.stage_seat(p_area text) returns text language sql immutable as $$ select case when p_area like 'T:%' then 'T' else p_area end $$;
-- Names of the OTHER volunteers holding that spot right now.
create or replace function public.stage_seat_holders(p_meet uuid, p_area text) returns text[]
language sql stable security definer set search_path to 'public' as $$
  select coalesce(array_agg(v.name || ' (' || v.team_code || ')' order by v.joined_at), '{}')
    from public.stage_volunteers v
    join public.stage_codes c on c.meet_id = v.meet_id and c.team_code = v.team_code and c.code = v.code and c.day = public.stage_today()
   where v.meet_id = p_meet and v.day = public.stage_today() and not v.blocked and v.email <> public.stage_me()
     and v.last_seen > now() - interval '10 minutes' and public.stage_seat(v.area) = public.stage_seat(p_area)
$$;
-- Why the spot can't be taken, or null when it is free. Callers hold the meet's spot lock.
create or replace function public.stage_seat_refusal(p_meet uuid, p_area text) returns text
language sql stable security definer set search_path to 'public' as $$
  select case when exists (select 1 from public.stage_volunteers f where f.meet_id = p_meet and f.email = public.stage_me()
                  and f.freed_seat = public.stage_seat(p_area) and f.freed_until > now()) then 'The meet staff freed this spot for someone else. Pick another event, or ask at the clerking table.'
    when cardinality(h) < case when public.stage_seat(p_area) = 'T' then 2 else 1 end then null
    when public.stage_seat(p_area) = 'T' then 'The running events already have two people entering data: ' || array_to_string(h, ' and ') || '. One of them has to sign out first.'
    else 'This field event already has someone entering data: ' || array_to_string(h, ', ') || '. They have to sign out first.' end
  from (select public.stage_seat_holders(p_meet, p_area) h) q
$$;
create or replace function public.stage_area_ok(p_area text) returns boolean language sql immutable as $$
  select coalesce(p_area ~ '^T:[A-Za-z0-9 _/+-]{1,24}$' or p_area in ('F:LJ','F:HJ','F:SP','F:JT'), false) $$;
revoke all on function public.stage_seat(text), public.stage_seat_holders(uuid,text), public.stage_seat_refusal(uuid,text), public.stage_area_ok(text) from public, anon, authenticated;

-- Writing: staff always may; a volunteer only into the spot they hold.
create or replace function public.stage_guard_write(p_meet uuid, p_seat text) returns void
language plpgsql security definer set search_path to 'public' as $$
declare v public.stage_volunteers; why text;
begin
  if public.can_stage() then return; end if;
  perform public.stage_guard_meet(p_meet);
  perform pg_advisory_xact_lock(hashtext('stage_seat:' || p_meet::text));
  select * into v from public.stage_volunteers where meet_id = p_meet and email = public.stage_me();
  if public.stage_seat(v.area) is distinct from p_seat then raise exception 'You are signed in for a different event. Switch events at the top of the page first.'; end if;
  if v.last_seen <= now() - interval '10 minutes' then
    why := public.stage_seat_refusal(p_meet, v.area); if why is not null then raise exception '%', why; end if;
  end if;
  update public.stage_volunteers set last_seen = now() where meet_id = p_meet and email = v.email;
end $$;
revoke all on function public.stage_guard_write(uuid,text) from public, anon, authenticated;

-- ---------- the change log ----------
create or replace function public.stage_log_add(p_meet uuid, p_action text, p_event text, p_subject text, p_was text, p_became text, p_regs uuid[] default null)
returns void language plpgsql security definer set search_path to 'public' as $$
declare me text := public.stage_me(); v public.stage_volunteers; staff boolean := public.can_stage() or public.is_coach();
begin
  select * into v from public.stage_volunteers where meet_id = p_meet and email = me and day = public.stage_today();
  insert into public.stage_log (meet_id, email, name, team_code, role, area, action, event_code, subject, was, became, own_athlete)
  values (p_meet, nullif(me,''), v.name, v.team_code, case when me = '' then 'server' when staff then 'staff' else 'volunteer' end, v.area,
          p_action, p_event, left(p_subject,300), left(p_was,2000), left(p_became,2000),
          me <> '' and exists (select 1 from public.registrations r where r.id = any(p_regs) and lower(r.email) = me));
end $$;
revoke all on function public.stage_log_add(uuid,text,text,text,text,text,uuid[]) from public, anon, authenticated;

create or replace function public.stage_who(p_reg uuid) returns text
language sql stable security definer set search_path to 'public' as $$
  select r.first_name || ' ' || r.last_name || ' (' || r.team_code || ')' from public.registrations r where r.id = p_reg
$$;
revoke all on function public.stage_who(uuid) from public, anon, authenticated;

-- One heat as a line of text: its status, then who is in each lane.
create or replace function public.stage_heat_text(p_heat uuid) returns text
language sql stable security definer set search_path to 'public' as $$
  select h.status || ', ' || h.event_name || ', ' || h.lanes_total || ' lanes: ' || coalesce((select string_agg('L' || l.lane || ' ' ||
           case when l.registration_id is not null then coalesce(public.stage_who(l.registration_id), 'athlete')
                else l.team_code || ' relay ' || l.relay_letter || ' [' || coalesce((select string_agg(public.stage_who(u.reg), ', ' order by u.ord) from unnest(l.runners) with ordinality u(reg, ord)), '') || ']' end
           || coalesce(' seed ' || l.seed_mark, ''), '; ' order by l.lane)
         from public.stage_lanes l where l.heat_id = h.id), 'empty')
    from public.stage_heats h where h.id = p_heat
$$;
revoke all on function public.stage_heat_text(uuid) from public, anon, authenticated;
create or replace function public.stage_heat_regs(p_heat uuid) returns uuid[]
language sql stable security definer set search_path to 'public' as $$
  select coalesce(array_agg(x), '{}') from (
    select l.registration_id x from public.stage_lanes l where l.heat_id = p_heat and l.registration_id is not null
    union select unnest(l.runners) from public.stage_lanes l where l.heat_id = p_heat) q
$$;
revoke all on function public.stage_heat_regs(uuid) from public, anon, authenticated;

create or replace function public.log_field_mark() returns trigger
language plpgsql security definer set search_path to 'public' as $$
declare n public.field_marks; was text; became text;
begin
  if tg_op = 'UPDATE' and old.attempts is not distinct from new.attempts and old.best_mark is not distinct from new.best_mark and old.checked_in is not distinct from new.checked_in then return null; end if;
  if tg_op <> 'INSERT' then was := case when old.checked_in then 'checked in' else 'not checked in' end || ', marks ' || old.attempts::text || ', best ' || coalesce(old.best_mark,'none'); n := old; end if;
  if tg_op <> 'DELETE' then became := case when new.checked_in then 'checked in' else 'not checked in' end || ', marks ' || new.attempts::text || ', best ' || coalesce(new.best_mark,'none'); n := new; end if;
  perform public.stage_log_add(n.meet_id, case tg_op when 'INSERT' then 'Field entry added' when 'UPDATE' then 'Field entry changed' else 'Field entry removed' end,
    n.event_code, public.stage_who(n.registration_id), was, became, array[n.registration_id]);
  return null;
end $$;
drop trigger if exists stage_log_field on public.field_marks;
create trigger stage_log_field after insert or update or delete on public.field_marks for each row execute function public.log_field_mark();

-- Official results, however they are changed (upload, hand edit). Places recalculated by other triggers are not logged.
create or replace function public.log_result() returns trigger
language plpgsql security definer set search_path to 'public' as $$
declare n public.results; v_old text; v_new text;
begin
  if pg_trigger_depth() > 1 and tg_op = 'UPDATE' then return null; end if;
  if tg_op <> 'INSERT' then v_old := old.athlete_name || ' ' || coalesce(old.team_code,'') || ', ' || coalesce(old.division,'') || ' ' || coalesce(old.gender,'') || ', mark ' || old.mark || ', place ' || coalesce(old.place::text,'none') || coalesce(', runners ' || old.relay_runners,''); n := old; end if;
  if tg_op <> 'DELETE' then v_new := new.athlete_name || ' ' || coalesce(new.team_code,'') || ', ' || coalesce(new.division,'') || ' ' || coalesce(new.gender,'') || ', mark ' || new.mark || ', place ' || coalesce(new.place::text,'none') || coalesce(', runners ' || new.relay_runners,''); n := new; end if;
  if tg_op = 'UPDATE' and v_old = v_new and old.registration_id is not distinct from new.registration_id and old.event_code = new.event_code then return null; end if;
  if tg_op = 'INSERT' then
    delete from public.stage_log where id = (select l.id from public.stage_log l where l.meet_id = n.meet_id and l.at = now() and l.action = 'Result deleted'
        and l.event_code = n.event_code and l.subject = left(n.athlete_name,300) and l.was = left(v_new,2000) order by l.id limit 1);
    if found then return null; end if;
  end if;
  perform public.stage_log_add(n.meet_id, case tg_op when 'INSERT' then 'Result added' when 'UPDATE' then 'Result changed' else 'Result deleted' end,
    n.event_code, n.athlete_name, v_old, v_new, array[n.registration_id]);
  return null;
end $$;
drop trigger if exists stage_log_results on public.results;
create trigger stage_log_results after insert or update or delete on public.results for each row execute function public.log_result();

-- ---------- codes and sign-in ----------
-- The codes for a meet (for whoever runs staging to hand each team its own) and who has signed in today.
create or replace function public.staging_codes(p_meet uuid, p_new text default null) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare m public.meets; t text; c text; today date := public.stage_today(); teams text[];
begin
  perform public.stage_guard();
  select * into m from public.meets where id = p_meet; if m.id is null then raise exception 'Meet not found'; end if;
  if p_new is not null then delete from public.stage_code_tries where meet_id = p_meet; end if;   -- a new code also clears the wrong-try count
  teams := m.team_codes;
  if coalesce(cardinality(teams),0) = 0 then
    teams := array(select distinct r.team_code from public.registrations r where r.status = 'verified' and r.team_code is not null
                    and r.season_year = coalesce(m.season_year, public.current_season()) - case when coalesce(m.is_practice,false) then 1 else 0 end);
  end if;
  perform pg_advisory_xact_lock(hashtext('stage_codes:' || p_meet::text));
  foreach t in array teams || 'LEAGUE'::text loop
    if p_new is distinct from t and p_new is distinct from '*' and exists (select 1 from public.stage_codes where meet_id = p_meet and team_code = t and day = today) then continue; end if;
    loop
      c := lpad((('x' || substr(md5(gen_random_uuid()::text),1,7))::bit(28)::int % 1000000)::text, 6, '0');
      exit when not exists (select 1 from public.stage_codes where meet_id = p_meet and code = c);
    end loop;
    insert into public.stage_codes (meet_id, team_code, code, day, made_by) values (p_meet, t, c, today, public.stage_me())
    on conflict (meet_id, team_code) do update set code = excluded.code, day = excluded.day, made_by = excluded.made_by, made_at = now();
  end loop;
  return jsonb_build_object('open', public.stage_meet_open(p_meet),
    'codes', (select jsonb_agg(jsonb_build_object('team_code', team_code, 'code', code) order by team_code = 'LEAGUE', team_code) from public.stage_codes where meet_id = p_meet and day = today and team_code = any(teams || 'LEAGUE'::text)),
    'volunteers', coalesce((select jsonb_agg(jsonb_build_object('email', v.email, 'name', v.name, 'team_code', v.team_code, 'area', v.area, 'blocked', v.blocked, 'joined_at', v.joined_at, 'holding', v.last_seen > now() - interval '10 minutes',
                      'signed_in', exists (select 1 from public.stage_codes k where k.meet_id = v.meet_id and k.team_code = v.team_code and k.code = v.code)) order by v.team_code, v.name)
                    from public.stage_volunteers v where v.meet_id = p_meet and v.day = today), '[]'::jsonb));
end $$;

-- Staff: p_block true = remove and keep out, false = let back in, null = sign them out and hold them off that spot for 30 minutes.
create or replace function public.staging_volunteer_block(p_meet uuid, p_email text, p_block boolean default true) returns void
language plpgsql security definer set search_path to 'public' as $$
begin
  perform public.stage_guard();
  if p_block is null then update public.stage_volunteers set code = '-', last_seen = 'epoch', freed_seat = public.stage_seat(area), freed_until = now() + interval '30 minutes' where meet_id = p_meet and email = lower(p_email) and not blocked;
  else update public.stage_volunteers set blocked = p_block, last_seen = case when p_block then last_seen else 'epoch' end where meet_id = p_meet and email = lower(p_email); end if;
  if found then perform public.stage_log_add(p_meet, case when p_block is null then 'Volunteer signed out by staff' when p_block then 'Volunteer removed' else 'Volunteer let back in' end, null, lower(p_email), null, null); end if;
end $$;

-- Today's meets, for the volunteer sign-in screen.
create or replace function public.volunteer_meets() returns jsonb
language sql stable security definer set search_path to 'public' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'name', m.name, 'meet_date', m.meet_date, 'venue', m.venue, 'is_practice', coalesce(m.is_practice,false),
           'mine', public.is_stage_volunteer(m.id), 'area', v.area, 'name_given', v.name, 'team_code', v.team_code) order by m.is_practice nulls first, m.name), '[]'::jsonb)
    from public.meets m
    left join public.stage_volunteers v on v.meet_id = m.id and v.email = public.stage_me()
   where public.stage_me() <> '' and public.stage_meet_open(m.id)
     and (not coalesce(m.is_practice,false) or exists (select 1 from public.stage_codes c where c.meet_id = m.id and c.day = public.stage_today()))
$$;

-- Wrong codes are counted (and the answer is returned, not raised, so the count is kept).
create or replace function public.staging_join(p_meet uuid, p_code text, p_name text, p_area text) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare me text := public.stage_me(); mine int; why text; k public.stage_codes; today date := public.stage_today(); nm text := left(trim(coalesce(p_name,'')),60);
begin
  if me = '' then return jsonb_build_object('ok', false, 'why', 'Please sign in first.'); end if;
  if length(nm) < 3 then return jsonb_build_object('ok', false, 'why', 'Type your first and last name.'); end if;
  if not public.stage_area_ok(p_area) then return jsonb_build_object('ok', false, 'why', 'Pick what you are helping with.'); end if;
  if not public.stage_meet_open(p_meet) then return jsonb_build_object('ok', false, 'why', 'Volunteer sign-in opens on the day of the meet.'); end if;
  select count(*) into mine from public.stage_code_tries where meet_id = p_meet and email = me and at > now() - interval '1 hour';
  -- once a meet has a flood of wrong codes, anyone who has already missed once waits; a first try with the right code still gets in
  if mine >= 8 or (mine >= 1 and (select count(*) from public.stage_code_tries where meet_id = p_meet and at > now() - interval '1 hour') >= 150) then
    return jsonb_build_object('ok', false, 'why', 'Too many wrong codes. Wait an hour, or ask the meet staff.');
  end if;
  if exists (select 1 from public.stage_volunteers where meet_id = p_meet and email = me and day = today and blocked) then
    return jsonb_build_object('ok', false, 'why', 'The meet staff removed this sign-in. Ask at the clerking table.');
  end if;
  select * into k from public.stage_codes where meet_id = p_meet and day = today and code = regexp_replace(coalesce(p_code,''), '\D', '', 'g');
  if k.code is null then
    insert into public.stage_code_tries (email, meet_id) values (me, p_meet);
    return jsonb_build_object('ok', false, 'why', 'That code doesn''t match this meet today. Ask for your team''s code.');
  end if;
  perform pg_advisory_xact_lock(hashtext('stage_seat:' || p_meet::text));
  why := public.stage_seat_refusal(p_meet, p_area); if why is not null then return jsonb_build_object('ok', false, 'why', why); end if;
  insert into public.stage_volunteers (meet_id, email, day, team_code, code, name, area) values (p_meet, me, today, k.team_code, k.code, nm, p_area)
  on conflict (meet_id, email) do update set day = excluded.day, team_code = excluded.team_code, code = excluded.code, name = excluded.name, area = excluded.area, blocked = false, last_seen = now(), joined_at = now();
  perform public.stage_log_add(p_meet, 'Signed in as volunteer', null, nm, null, 'team code ' || k.team_code || ', helping with ' || p_area);
  return jsonb_build_object('ok', true, 'team_code', k.team_code);
end $$;

-- Switching events takes the new spot (and gives up the old one), if it is free.
create or replace function public.staging_volunteer_area(p_meet uuid, p_area text) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare old text; why text;
begin
  perform public.stage_guard_meet(p_meet);
  if not public.stage_area_ok(p_area) then return jsonb_build_object('ok', false, 'why', 'Pick what you are helping with.'); end if;
  perform pg_advisory_xact_lock(hashtext('stage_seat:' || p_meet::text));
  why := public.stage_seat_refusal(p_meet, p_area); if why is not null then return jsonb_build_object('ok', false, 'why', why); end if;
  select area into old from public.stage_volunteers where meet_id = p_meet and email = public.stage_me();
  update public.stage_volunteers set area = p_area, last_seen = now() where meet_id = p_meet and email = public.stage_me();
  if old is distinct from p_area then perform public.stage_log_add(p_meet, 'Changed volunteer event', null, null, old, p_area); end if;
  return jsonb_build_object('ok', true);
end $$;
-- The open page checks in every minute to keep its spot. Says so when the spot went to someone else while it was quiet.
create or replace function public.staging_volunteer_ping(p_meet uuid) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare v public.stage_volunteers; why text;
begin
  if not coalesce(public.is_stage_volunteer(p_meet), false) then return jsonb_build_object('ok', false, 'ended', true); end if;
  perform pg_advisory_xact_lock(hashtext('stage_seat:' || p_meet::text));
  select * into v from public.stage_volunteers where meet_id = p_meet and email = public.stage_me();
  if v.last_seen <= now() - interval '10 minutes' then
    why := public.stage_seat_refusal(p_meet, v.area); if why is not null then return jsonb_build_object('ok', false, 'why', why); end if;
  end if;
  update public.stage_volunteers set last_seen = now() where meet_id = p_meet and email = v.email;
  return jsonb_build_object('ok', true, 'area', v.area);
end $$;
create or replace function public.staging_volunteer_leave(p_meet uuid) returns void
language plpgsql security definer set search_path to 'public' as $$
begin
  if public.is_stage_volunteer(p_meet) then
    perform public.stage_log_add(p_meet, 'Signed out as volunteer', null, null, null, null);
    update public.stage_volunteers set code = '-', last_seen = 'epoch' where meet_id = p_meet and email = public.stage_me() and not blocked;
  end if;
end $$;
revoke all on function public.staging_volunteer_area(uuid,text), public.staging_volunteer_ping(uuid), public.staging_volunteer_leave(uuid) from public, anon;
grant execute on function public.staging_volunteer_area(uuid,text), public.staging_volunteer_ping(uuid), public.staging_volunteer_leave(uuid) to authenticated;
revoke all on function public.staging_codes(uuid,text), public.staging_volunteer_block(uuid,text,boolean), public.volunteer_meets(), public.staging_join(uuid,text,text,text) from public, anon;
grant execute on function public.staging_codes(uuid,text), public.staging_volunteer_block(uuid,text,boolean), public.volunteer_meets(), public.staging_join(uuid,text,text,text) to authenticated;

-- The calls already sent, for the buttons on the page (volunteers don't read the table: it holds email addresses).
create or replace function public.staging_calls_sent(p_meet uuid) returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
begin
  perform public.stage_guard_meet(p_meet);
  return coalesce((select jsonb_agg(jsonb_build_object('id', id, 'call_key', call_key, 'level', level, 'auto', auto, 'at', at) order by at)
                     from public.stage_calls where meet_id = p_meet), '[]'::jsonb);
end $$;
revoke all on function public.staging_calls_sent(uuid) from public, anon;
grant execute on function public.staging_calls_sent(uuid) to authenticated;

-- ---------- the staging functions, now open to today's volunteers of that meet ----------
create or replace function public.check_entry() returns trigger
language plpgsql security definer set search_path to 'public' as $$
declare
  reg record; ev record; m record;
  cnt int; relay_cnt int; maxev int; relay_rule boolean;
begin
  select * into reg from public.registrations where id = new.registration_id;
  select * into ev  from public.meet_events   where id = new.meet_event_id;
  select * into m   from public.meets         where id = new.meet_id;
  if reg is null or ev is null or m is null then raise exception 'Bad entry'; end if;
  if ev.meet_id <> new.meet_id then raise exception 'Event does not belong to this meet'; end if;
  if reg.status <> 'verified' then raise exception 'Athlete is not certified yet'; end if;
  if not coalesce(m.is_practice,false) and not public.team_fees_cleared(reg.team_code, coalesce(m.season_year, reg.season_year)) then
    raise exception '%''s certification fees have not been confirmed paid by the Treasurer, so its athletes can''t be entered in meets yet (rule I.E). Only the Commissioner or the Conference President can overrule this.', reg.team_code;
  end if;
  if m.status <> 'open' or now() > m.entries_close then
    if not (public.is_coach() or public.can_stage() or (public.is_stage_volunteer(new.meet_id) and new.entered_by like 'staging:%')) then raise exception 'Entries for this meet are closed'; end if;
  end if;
  if (ev.division <> 'ALL' and ev.division <> reg.division) or (ev.gender <> 'Mixed' and ev.gender <> reg.gender) then
    raise exception 'Event is not for this athlete''s division/gender';
  end if;
  select count(*), count(*) filter (where e2.is_relay) into cnt, relay_cnt
    from public.entries e join public.meet_events e2 on e2.id = e.meet_event_id
    where e.registration_id = new.registration_id and e.meet_id = new.meet_id
      and e.id is distinct from new.id;
  cnt := cnt + 1; if ev.is_relay then relay_cnt := relay_cnt + 1; end if;
  select l.max_events, l.relay_required_for_max into maxev, relay_rule from public.entry_limits l where l.division = reg.division;
  if maxev is null then
    maxev := case when reg.division in ('Sub-Gremlin','Gremlin') then 3 else 4 end;
    relay_rule := reg.division in ('Bantam','Juniors','Youth');
  end if;
  if cnt > maxev then raise exception 'Max % events for %', maxev, reg.division; end if;
  if relay_rule and cnt = maxev and relay_cnt = 0 then
    raise exception '% may only have % events if one is a relay', reg.division, maxev;
  end if;
  return new;
end $$;

create or replace function public.staging_board(p_meet uuid) returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
declare m record; yr int; ay int; out jsonb;
begin
  perform public.stage_guard_meet(p_meet);
  select * into m from public.meets where id = p_meet;
  if m is null then raise exception 'Meet not found'; end if;
  yr := coalesce(m.season_year, public.current_season());
  ay := case when coalesce(m.is_practice,false) then yr - 1 else yr end;   -- practice meet: last season's athletes and marks
  with ath as (
    select r.id, r.first_name, r.last_name, r.gender, r.division, r.team_code, r.comp_number, case when public.can_stage() then r.dob end as dob, r.age_on_dec31
      from public.registrations r
     where r.status = 'verified' and r.season_year = ay
       and coalesce(r.sport,'Track & Field') = 'Track & Field'
       and (coalesce(cardinality(m.team_codes),0) = 0 or r.team_code = any(m.team_codes))
  ),
  res as (
    select x.registration_id reg, x.event_code, x.mark, x.mark_value, x.is_time, mm.meet_date
      from public.results x join public.meets mm on mm.id = x.meet_id
     where mm.season_year = ay and not coalesce(x.is_relay,false)
       and x.registration_id in (select id from ath)
       and x.mark_value is not null and x.mark_value > 0
       and (public.sees_locked_results() or not public.result_locked(x.meet_id, x.team_code, x.registration_id, x.athlete_name, x.is_relay))
  ),
  best as (
    select distinct on (reg, event_code) reg, event_code, mark, mark_value, is_time
      from res order by reg, event_code, case when is_time then mark_value else -mark_value end, meet_date desc
  ),
  rel as (
    select x.team_code, x.division, x.gender, x.event_code, x.mark, x.mark_value, mm.meet_date, mm.name meet_name
      from public.results x join public.meets mm on mm.id = x.meet_id
     where mm.season_year = ay and coalesce(x.is_relay,false) and x.is_time
       and x.mark_value is not null and x.mark_value > 0
       and (coalesce(cardinality(m.team_codes),0) = 0 or x.team_code = any(m.team_codes))
  ),
  ent as (
    select e.registration_id reg, ev.code event_code, ev.is_relay, e.relay_team, e.leg, case when public.can_stage() then coalesce(e.entered_by,'') when e.entered_by like 'staging:%' then 'staging:' else '' end entered_by
      from public.entries e join public.meet_events ev on ev.id = e.meet_event_id
     where e.meet_id = p_meet
  )
  select jsonb_build_object(
    'meet', jsonb_build_object('id', m.id, 'name', m.name, 'meet_date', m.meet_date, 'season_year', yr, 'team_codes', m.team_codes,
                               'venue', m.venue, 'is_practice', coalesce(m.is_practice,false), 'athlete_season', ay, 'host_team_code', m.host_team_code,
                               'lanes', coalesce((select s.lanes from public.stage_meet s where s.meet_id = m.id), 0)),
    'athletes', coalesce((select jsonb_agg(to_jsonb(a)) from ath a), '[]'::jsonb),
    'bests',    coalesce((select jsonb_agg(to_jsonb(b)) from best b), '[]'::jsonb),
    'relays',   coalesce((select jsonb_agg(to_jsonb(r) order by r.mark_value) from rel r), '[]'::jsonb),
    'entries',  coalesce((select jsonb_agg(to_jsonb(e)) from ent e), '[]'::jsonb)
  ) into out;
  return out;
end $$;

create or replace function public.staging_heats(p_meet uuid) returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
begin
  perform public.stage_guard_meet(p_meet);
  return coalesce((
    select jsonb_agg((to_jsonb(h) - case when public.can_stage() then '' else 'updated_by' end) || jsonb_build_object('lanes',
             coalesce((select jsonb_agg(to_jsonb(l) order by l.lane) from public.stage_lanes l where l.heat_id = h.id), '[]'::jsonb))
           order by h.event_code, h.race_key, h.heat_no)
      from public.stage_heats h where h.meet_id = p_meet), '[]'::jsonb);
end $$;

create or replace function public.staging_field(p_meet uuid) returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
begin
  perform public.stage_guard_meet(p_meet);
  return coalesce((select jsonb_agg(to_jsonb(f) - case when public.can_stage() then '' else 'updated_by' end) from public.field_marks f where f.meet_id = p_meet), '[]'::jsonb);
end $$;

create or replace function public.staging_set_lanes(p_meet uuid, p_lanes int) returns void
language plpgsql security definer set search_path to 'public' as $$
begin
  perform public.stage_guard_write(p_meet, 'T');
  if (select lanes from public.stage_meet where meet_id = p_meet) is distinct from p_lanes then
    perform public.stage_log_add(p_meet, 'Track lanes changed', null, null, (select lanes::text from public.stage_meet where meet_id = p_meet), p_lanes::text);
  end if;
  insert into public.stage_meet (meet_id, lanes, updated_by) values (p_meet, p_lanes, auth.jwt()->>'email')
  on conflict (meet_id) do update set lanes = excluded.lanes, updated_by = excluded.updated_by, updated_at = now();
end $$;

create or replace function public.staging_save_heat(p jsonb) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare hid uuid; v int; m uuid := (p->>'meet_id')::uuid; code text := p->>'event_code'; x jsonb; old record; who text := auth.jwt()->>'email'; was text;
begin
  perform public.stage_guard_write(m, 'T');
  if public.meet_is_locked(m) then raise exception 'This meet''s season is locked.'; end if;
  select public.stage_heat_text(h.id) into was from public.stage_heats h where h.meet_id = m and h.race_key = p->>'race_key' and h.heat_no = (p->>'heat_no')::int;
  insert into public.stage_heats (meet_id, race_key, event_code, event_name, is_relay, groups, heat_no, lanes_total, status, updated_by)
  values (m, p->>'race_key', code, p->>'event_name', coalesce((p->>'is_relay')::boolean,false), p->'groups', (p->>'heat_no')::int,
          (p->>'lanes_total')::int, coalesce(p->>'status','draft'), who)
  on conflict (meet_id, race_key, heat_no) do update
     set event_name = excluded.event_name, groups = excluded.groups, lanes_total = excluded.lanes_total,
         status = excluded.status, version = public.stage_heats.version + 1, updated_by = who, updated_at = now()
  returning id, version into hid, v;

  -- keep "already in Meet Manager" for athletes/relays who stay in this heat; tell the laptop to scratch any that leave
  create temp table if not exists _old (lane int, registration_id uuid, relay_letter text, team_code text, runners uuid[], exported_at timestamptz) on commit drop;
  delete from _old where true;
  insert into _old select l.lane, l.registration_id, l.relay_letter, l.team_code, l.runners, l.exported_at from public.stage_lanes l where l.heat_id = hid;
  delete from public.stage_lanes where heat_id = hid;
  for x in select * from jsonb_array_elements(coalesce(p->'lanes','[]'::jsonb)) loop
    insert into public.stage_lanes (heat_id, lane, registration_id, team_code, relay_letter, runners, seed_mark, seed_value, exported_at)
    values (hid, (x->>'lane')::int, nullif(x->>'registration_id','')::uuid, x->>'team_code', nullif(x->>'relay_letter',''),
            case when x ? 'runners' and jsonb_typeof(x->'runners') = 'array' then array(select jsonb_array_elements_text(x->'runners')::uuid) end,
            nullif(x->>'seed_mark',''), nullif(x->>'seed_value','')::numeric,
            (select o.exported_at from _old o
              where (o.registration_id is not null and o.registration_id = nullif(x->>'registration_id','')::uuid)
                 or (o.relay_letter is not null and o.relay_letter = x->>'relay_letter' and o.team_code = x->>'team_code'
                     and o.runners = array(select jsonb_array_elements_text(coalesce(x->'runners','[]'::jsonb))::uuid))
              limit 1));
  end loop;
  -- a relay is 4 different runners from that team; nobody (and no relay team) is in the same race twice
  if exists (select 1 from public.stage_lanes l where l.heat_id = hid and l.runners is not null
              and ((select count(distinct u) from unnest(l.runners) u) <> 4
                   or exists (select 1 from unnest(l.runners) u left join public.registrations g on g.id = u where g.id is null or g.team_code <> l.team_code))) then
    raise exception 'A relay needs 4 different runners from its own team.';
  end if;
  if exists (select 1 from public.stage_lanes l join public.stage_heats h on h.id = l.heat_id
              where h.meet_id = m and h.race_key = p->>'race_key' and l.registration_id is not null
              group by l.registration_id having count(*) > 1)
     or exists (select 1 from public.stage_lanes l join public.stage_heats h on h.id = l.heat_id
              where h.meet_id = m and h.race_key = p->>'race_key' and l.relay_letter is not null
              group by l.team_code, l.relay_letter having count(*) > 1)
     or exists (select 1 from public.stage_lanes l join public.stage_heats h on h.id = l.heat_id cross join unnest(l.runners) u
              where h.meet_id = m and h.race_key = p->>'race_key' group by u having count(*) > 1) then
    raise exception 'Someone is in this race twice (another heat already has them).';
  end if;
  -- moved to another heat of the same race = still in Meet Manager: carry exported_at across
  update public.stage_lanes l set exported_at = o.exported_at
    from _old o
   where l.heat_id = hid and l.exported_at is null and o.exported_at is not null and o.registration_id = l.registration_id;
  insert into public.stage_scratches (meet_id, event_code, event_name, who, team_code, scratched_by)
  select m, code, p->>'event_name',
         case when o.registration_id is not null then (select g.first_name || ' ' || g.last_name from public.registrations g where g.id = o.registration_id)
              else o.team_code || ' relay ' || o.relay_letter end,
         o.team_code, who
    from _old o
   where o.exported_at is not null
     and not exists (select 1 from public.stage_lanes l join public.stage_heats h on h.id = l.heat_id
                      where h.meet_id = m and h.race_key = p->>'race_key'
                        and ((o.registration_id is not null and l.registration_id = o.registration_id)
                          or (o.relay_letter is not null and l.relay_letter = o.relay_letter and l.team_code = o.team_code)));
  perform public.stage_sync_entries(m, code, coalesce((p->>'is_relay')::boolean,false));
  if was is distinct from public.stage_heat_text(hid) then
    perform public.stage_log_add(m, case when was is null then 'Heat made' else 'Heat changed' end, code,
      (p->>'event_name') || ' heat ' || (p->>'heat_no') || ' (' || (p->>'race_key') || ')', was, public.stage_heat_text(hid), public.stage_heat_regs(hid));
  end if;
  return jsonb_build_object('id', hid, 'version', v);
end $$;

create or replace function public.staging_set_status(p_heat uuid, p_status text) returns void
language plpgsql security definer set search_path to 'public' as $$
declare h public.stage_heats;
begin
  select * into h from public.stage_heats where id = p_heat;
  perform public.stage_guard_write(h.meet_id, 'T');
  update public.stage_heats set status = p_status, updated_by = auth.jwt()->>'email', updated_at = now() where id = p_heat;
  if h.id is not null and h.status is distinct from p_status then
    perform public.stage_log_add(h.meet_id, 'Heat status', h.event_code, h.event_name || ' heat ' || h.heat_no || ' (' || h.race_key || ')', h.status, p_status, public.stage_heat_regs(p_heat));
  end if;
end $$;

create or replace function public.staging_delete_heat(p_heat uuid) returns void
language plpgsql security definer set search_path to 'public' as $$
declare h record;
begin
  select * into h from public.stage_heats where id = p_heat;
  perform public.stage_guard_write(h.meet_id, 'T');
  if h is null then return; end if;
  insert into public.stage_scratches (meet_id, event_code, event_name, who, team_code, scratched_by)
  select h.meet_id, h.event_code, h.event_name,
         case when l.registration_id is not null then (select g.first_name || ' ' || g.last_name from public.registrations g where g.id = l.registration_id)
              else l.team_code || ' relay ' || l.relay_letter end, l.team_code, auth.jwt()->>'email'
    from public.stage_lanes l where l.heat_id = p_heat and l.exported_at is not null;
  perform public.stage_log_add(h.meet_id, 'Heat deleted', h.event_code, h.event_name || ' heat ' || h.heat_no || ' (' || h.race_key || ')', public.stage_heat_text(p_heat), null, public.stage_heat_regs(p_heat));
  delete from public.stage_heats where id = p_heat;
  perform public.stage_sync_entries(h.meet_id, h.event_code, h.is_relay);
end $$;

create or replace function public.staging_save_field(p jsonb) returns void
language plpgsql security definer set search_path to 'public' as $$
declare m uuid := (p->>'meet_id')::uuid; code text := p->>'event_code'; reg record; evid uuid; who text := auth.jwt()->>'email';
begin
  perform public.stage_guard_write(m, 'F:' || code);
  if public.meet_is_locked(m) then raise exception 'This meet''s season is locked.'; end if;
  select * into reg from public.registrations where id = (p->>'registration_id')::uuid;
  if reg is null then raise exception 'Athlete not found'; end if;
  insert into public.field_marks (meet_id, event_code, registration_id, division, gender, checked_in, attempts, best_mark, best_value, updated_by)
  values (m, code, reg.id, reg.division, reg.gender, coalesce((p->>'checked_in')::boolean,true), coalesce(p->'attempts','[]'::jsonb),
          nullif(p->>'best_mark',''), nullif(p->>'best_value','')::numeric, who)
  on conflict (meet_id, event_code, registration_id) do update
     set checked_in = excluded.checked_in, attempts = excluded.attempts, best_mark = excluded.best_mark,
         best_value = excluded.best_value, updated_by = who, updated_at = now();
  evid := public.stage_meet_event(m, code, p->>'event_name', reg.division, reg.gender, false);
  if coalesce((p->>'checked_in')::boolean,true) then
    begin
      if not exists (select 1 from public.entries where registration_id = reg.id and meet_event_id = evid) then
        insert into public.entries (meet_id, registration_id, meet_event_id, entered_by)
        values (m, reg.id, evid, 'staging:' || coalesce(who,''));
      end if;
    exception when others then
      raise exception '% % can''t be entered in the %: %', reg.first_name, reg.last_name, p->>'event_name', sqlerrm;
    end;
  else
    delete from public.entries where meet_id = m and registration_id = reg.id and meet_event_id = evid and entered_by like 'staging:%';
  end if;
end $$;

create or replace function public.staging_call(p jsonb) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare v_meet uuid := (p->>'meet_id')::uuid; v_auto boolean := coalesce((p->>'auto')::boolean,false);
        v_id uuid; v_at timestamptz; v_nos int[]; v_title text;
begin
  if (p->>'kind' = 'field') is distinct from (p->>'event_code' in ('LJ','HJ','SP','JT')) then raise exception 'That is not an event that can be called.'; end if;
  perform public.stage_guard_write(v_meet, case when p->>'event_code' in ('LJ','HJ','SP','JT') then 'F:' || (p->>'event_code') else 'T' end);
  p := jsonb_set(p, '{groups}', coalesce((select jsonb_agg(x.g order by x.g->>'division', x.g->>'gender')
          from (select distinct jsonb_build_object('division', e->>'division', 'gender', e->>'gender') g from jsonb_array_elements(p->'groups') e) x), '[]'::jsonb));
  if not public.can_stage() and (select count(*) from public.stage_log where meet_id = v_meet and email = public.stage_me()
        and action like 'Call sent%' and at > now() - interval '5 minutes') >= 15 then
    raise exception 'That is a lot of calls in a few minutes. Wait a moment, or ask the meet staff.';
  end if;
  v_nos := array(select jsonb_array_elements_text(p->'ev_nos')::int);
  v_title := public.stage_call_title(p->>'event_code', coalesce((p->>'is_relay')::boolean,false), p->'groups');
  if v_title is null or coalesce(cardinality(v_nos),0) not between 1 and 12 or exists (select 1 from unnest(v_nos) n where n not between 1 and 200) then
    raise exception 'That is not an event that can be called.';
  end if;
  perform pg_advisory_xact_lock(hashtext('stage_calls:' || v_meet::text));
  if v_auto and exists (select 1 from public.stage_calls c where c.meet_id = v_meet
       and c.level >= (p->>'level')::int and ((c.auto and c.from_key = p->>'from_key') or c.ev_nos && v_nos)) then
    return jsonb_build_object('sent', false);
  end if;
  insert into public.stage_calls (meet_id, kind, call_key, from_key, ev_nos, title, level, auto, event_code, is_relay, groups, by_email)
  values (v_meet, p->>'kind', array_to_string(v_nos,'+'), left(p->>'from_key',80), v_nos, v_title, (p->>'level')::int, v_auto,
          p->>'event_code', coalesce((p->>'is_relay')::boolean,false), p->'groups', lower(coalesce(auth.jwt()->>'email','')))
  returning id, at into v_id, v_at;
  perform public.stage_log_add(v_meet, case when v_auto then 'Call sent automatically' else 'Call sent' end, p->>'event_code', 'Ev ' || array_to_string(v_nos,'+') || ' ' || v_title, null, (array['1st call','2nd call','Final call'])[(p->>'level')::int]);
  return jsonb_build_object('sent', true, 'id', v_id, 'at', v_at);
end $$;

notify pgrst, 'reload schema';
commit;
