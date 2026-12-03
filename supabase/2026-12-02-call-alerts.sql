-- 2026-12-02: Call Room parent alerts.
-- When a clerk marks a call "Made", the parents of every athlete entered in that event get an app notification.
-- Additive only: two new columns/tables and two functions. Needs 2026-12-01-call-room.sql first.
begin;

-- Which registered meet event a schedule row is (so we know who is entered in it).
alter table public.meet_schedule add column if not exists meet_event_id uuid references public.meet_events(id) on delete set null;
create index if not exists meet_schedule_event on public.meet_schedule(meet_event_id);

-- One row per call that already alerted parents, so a call is never sent twice (even after Undo and Made again).
create table if not exists public.meet_call_alerts (
  id uuid primary key default gen_random_uuid(),
  meet_id uuid not null references public.meets(id) on delete cascade,
  schedule_id uuid not null references public.meet_schedule(id) on delete cascade,
  call_idx int not null,
  sent_at timestamptz not null default now(),
  sent_by text,
  parents int not null default 0,             -- parents with athletes in the event
  devices int not null default 0,             -- app notifications delivered
  failed int not null default 0,
  unique (schedule_id, call_idx)
);
alter table public.meet_call_alerts enable row level security;
drop policy if exists "uploaders read alerts" on public.meet_call_alerts;
create policy "uploaders read alerts" on public.meet_call_alerts for select to authenticated using (public.can_upload_results());

-- Every family supposed to be at a meet (Riley 2026-12-02: all of them get every call): one row per certified track athlete on the
-- meet's teams for that season, except athletes whose parent answered "not coming".
create or replace function public.meet_families(p_meet uuid)
returns table(email text, registration_id uuid, first_name text, division text, gender text)
language sql stable security definer set search_path to 'public' as $$
  select lower(r.email), r.id, r.first_name, r.division, r.gender
    from public.meets m
    join public.registrations r on r.status = 'verified' and r.season_year = coalesce(m.season_year, public.current_season())
     and coalesce(r.sport,'Track & Field') = 'Track & Field'
     and (coalesce(cardinality(m.team_codes),0) = 0 or r.team_code = any(m.team_codes))
    left join public.meet_attendance a on a.meet_id = m.id and a.registration_id = r.id
   where m.id = p_meet and r.email is not null and a.attending is distinct from false
$$;
revoke all on function public.meet_families(uuid) from public, anon, authenticated;

-- How many athletes are entered in each row, and how many families a call reaches (for the Call Room screen).
create or replace function public.call_reach(p_meet uuid)
returns table(schedule_id uuid, athletes int, parents int, parents_with_alerts int)
language sql stable security definer set search_path to 'public' as $$
  with fam as (select distinct f.email from public.meet_families(p_meet) f),
       tot as (select count(*)::int as n, count(*) filter (where exists (select 1 from public.msg_push_subs p where lower(p.email) = fam.email))::int as w from fam)
  select s.id, count(distinct e.registration_id)::int, tot.n, tot.w
  from public.meet_schedule s cross join tot
  left join public.entries e on e.meet_event_id = s.meet_event_id
  where s.meet_id = p_meet and public.can_upload_results()
  group by s.id, tot.n, tot.w
$$;
revoke all on function public.call_reach(uuid) from public, anon;
grant execute on function public.call_reach(uuid) to authenticated;

-- Who to alert for one Call Room call (called only by the call-notify function, with the service key): every family at the meet,
-- naming their athletes who are entered in the event. Nobody for a practice meet or any meet that isn't today (Pacific).
drop function if exists public.call_notify_targets(uuid);
create function public.call_notify_targets(p_schedule uuid)
returns table(email text, athletes text[], division_athletes text[], push jsonb)
language sql stable security definer set search_path to 'public' as $$
  select f.email,
         coalesce(array_agg(distinct f.first_name order by f.first_name) filter (where en.registration_id is not null), '{}'),
         coalesce(array_agg(distinct f.first_name order by f.first_name) filter (where en.registration_id is null and f.division = ev.division and f.gender = ev.gender), '{}'),
         coalesce((select jsonb_agg(jsonb_build_object('endpoint', p.endpoint, 'p256dh', p.p256dh, 'auth', p.auth))
                   from public.msg_push_subs p where lower(p.email) = f.email), '[]'::jsonb)
  from public.meet_schedule s
  join public.meets m on m.id = s.meet_id and not coalesce(m.is_practice,false) and m.meet_date = (now() at time zone 'America/Los_Angeles')::date
  cross join lateral public.meet_families(m.id) f
  left join public.meet_events ev on ev.id = s.meet_event_id
  left join public.entries en on en.meet_event_id = s.meet_event_id and en.registration_id = f.registration_id
  where s.id = p_schedule
  group by f.email
$$;
revoke all on function public.call_notify_targets(uuid) from public, anon, authenticated;
grant execute on function public.call_notify_targets(uuid) to service_role;

commit;
