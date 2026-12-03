-- 2026-12-03: Calls from Meet Day Staging to the Call Room.
-- Staging's 1st call / 2nd call / Final call buttons, and the automatic Final call for the next event, are logged here.
-- Additive only: one new table and two functions. Needs 2026-11-26-meet-day-staging.sql first.
-- (Parent alerts for these calls come from the call-notify function.)
begin;

create table if not exists public.stage_calls (
  id          uuid primary key default gen_random_uuid(),
  meet_id     uuid not null references public.meets(id) on delete cascade,
  kind        text not null check (kind in ('track','field')),
  call_key    text not null,                  -- the race / flight called: its event numbers, e.g. 96 or 82+83
  from_key    text,                           -- automatic calls: the race / flight whose seeding or check-in sent it
  ev_nos      int[] not null,
  title       text not null,                  -- e.g. "Sub Gremlin Boys 200m Dash"
  level       int  not null check (level between 1 and 3),   -- 1st call, 2nd call, Final call
  auto        boolean not null default false,
  event_code  text not null,
  is_relay    boolean not null default false,
  groups      jsonb not null,                 -- [{"division":"Gremlin","gender":"Girl"}, ...]
  by_email    text,
  at          timestamptz not null default now(),
  alerted_at  timestamptz,                    -- set once when parents are alerted
  parents     int not null default 0,
  devices     int not null default 0,
  failed      int not null default 0,
  announced_at timestamptz,                   -- the announcer has read it out
  announced_by text
);
create index if not exists stage_calls_meet on public.stage_calls(meet_id, at desc);
-- parents are alerted once per event, divisions and call level, even if the button is tapped again
create unique index if not exists stage_calls_alert_once on public.stage_calls(meet_id, event_code, is_relay, groups, level) where alerted_at is not null;

alter table public.stage_calls enable row level security;
drop policy if exists "stagers read" on public.stage_calls;
create policy "stagers read" on public.stage_calls for select to authenticated using (public.can_stage());

-- The wording of a call is built here from the event and divisions, never taken from the page: it goes out to parents.
create or replace function public.stage_call_title(p_code text, p_relay boolean, p_groups jsonb) returns text
language sql immutable set search_path to 'public' as $$
  with ev as (select case when p_relay and p_code = '400' then '4x100m Relay' when p_relay and p_code = '1600' then '4x400m Relay'
      else case p_code when '100' then '100m Dash' when '200' then '200m Dash' when '400' then '400m Dash' when '800' then '800m Run'
        when '1500' then '1500m Run' when '3000' then '3000m Run' when '80H' then '80m Hurdles' when '100H' then '100m Hurdles' when '110H' then '110m Hurdles'
        when 'HJ' then 'High Jump' when 'LJ' then 'Long Jump' when 'SP' then 'Shot Put' when 'JT' then 'Javelin Throw' end end as name),
  g as (select string_agg(case when x.v->>'division' = 'Intermediates' then '15-18 ' || case x.v->>'gender' when 'Girl' then 'Women' when 'Boy' then 'Men' end
        else case x.v->>'division' when 'Sub-Gremlin' then 'Sub Gremlin' when 'Gremlin' then 'Gremlin' when 'Bantam' then 'Bantam' when 'Juniors' then 'Junior' when 'Youth' then 'Youth' end
             || ' ' || case x.v->>'gender' when 'Girl' then 'Girls' when 'Boy' then 'Boys' end end, ' + ' order by x.n) as who,
      count(*) as n,
      count(*) filter (where x.v->>'division' in ('Sub-Gremlin','Gremlin','Bantam','Juniors','Youth','Intermediates') and x.v->>'gender' in ('Girl','Boy')) as good
    from jsonb_array_elements(p_groups) with ordinality as x(v, n))
  select case when g.n between 1 and 12 and g.good = g.n and ev.name is not null then g.who || ' ' || ev.name end from g, ev
$$;

-- All writes go through here. An automatic call is refused ({sent:false}) when this race / flight already sent an automatic call of
-- that level or higher, or the target already had one, so late arrivals, re-seeding or a second phone never repeat or skip ahead.
create or replace function public.staging_call(p jsonb) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare v_meet uuid := (p->>'meet_id')::uuid; v_auto boolean := coalesce((p->>'auto')::boolean,false);
        v_id uuid; v_at timestamptz; v_nos int[]; v_title text;
begin
  perform public.stage_guard();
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
  return jsonb_build_object('sent', true, 'id', v_id, 'at', v_at);
end $$;
revoke all on function public.staging_call(jsonb) from public, anon;
grant execute on function public.staging_call(jsonb) to authenticated;

-- The announcer ticks a call off the list (or puts it back).
create or replace function public.staging_call_announced(p_ids uuid[], p_done boolean default true) returns void
language plpgsql security definer set search_path to 'public' as $$
begin
  perform public.stage_guard();
  update public.stage_calls set announced_at = case when p_done then now() end,
         announced_by = case when p_done then lower(coalesce(auth.jwt()->>'email','')) end
   where id = any(p_ids) and (announced_at is null) = p_done;
end $$;
revoke all on function public.staging_call_announced(uuid[],boolean) from public, anon;
grant execute on function public.staging_call_announced(uuid[],boolean) to authenticated;

-- Who to alert for one call (called only by call-notify, with the service key): every family supposed to be at that meet
-- (meet_families, 2026-12-02), naming their athletes entered in the called event, and separately those in a called division.
-- Nobody for a practice meet, or any meet that isn't today (Pacific): testing or looking at an old meet must never reach parents.
drop function if exists public.stage_call_targets(uuid);
create function public.stage_call_targets(p_call uuid)
returns table(email text, athletes text[], division_athletes text[], push jsonb)
language sql stable security definer set search_path to 'public' as $$
  select x.email,
         coalesce(array_agg(distinct x.first_name order by x.first_name) filter (where x.entered), '{}'),
         coalesce(array_agg(distinct x.first_name order by x.first_name) filter (where x.in_division and not x.entered), '{}'),
         coalesce((select jsonb_agg(jsonb_build_object('endpoint', p.endpoint, 'p256dh', p.p256dh, 'auth', p.auth))
                   from public.msg_push_subs p where lower(p.email) = x.email), '[]'::jsonb)
  from (
    select f.email, f.first_name,
           exists (select 1 from jsonb_array_elements(c.groups) g where g->>'division' = f.division and g->>'gender' = f.gender) as in_division,
           exists (select 1 from public.entries e join public.meet_events ev on ev.id = e.meet_event_id
                    where e.registration_id = f.registration_id and ev.meet_id = c.meet_id and ev.code = c.event_code and ev.is_relay = c.is_relay) as entered
    from public.stage_calls c
    join public.meets m on m.id = c.meet_id and not coalesce(m.is_practice,false) and m.meet_date = (now() at time zone 'America/Los_Angeles')::date
    cross join lateral public.meet_families(m.id) f
    where c.id = p_call
  ) x
  group by x.email
$$;
revoke all on function public.stage_call_targets(uuid) from public, anon, authenticated;
grant execute on function public.stage_call_targets(uuid) to service_role;

notify pgrst, 'reload schema';
commit;
