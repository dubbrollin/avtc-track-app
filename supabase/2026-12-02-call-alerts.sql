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

-- How many athletes / parents each event reaches (for the Call Room screen).
create or replace function public.call_reach(p_meet uuid)
returns table(schedule_id uuid, athletes int, parents int, parents_with_alerts int)
language sql stable security definer set search_path to 'public' as $$
  select s.id,
         count(distinct r.id)::int,
         count(distinct lower(r.email))::int,
         count(distinct lower(r.email)) filter (where exists (select 1 from public.msg_push_subs p where lower(p.email) = lower(r.email)))::int
  from public.meet_schedule s
  left join public.entries e on e.meet_event_id = s.meet_event_id
  left join public.registrations r on r.id = e.registration_id
  where s.meet_id = p_meet and public.can_upload_results()
  group by s.id
$$;
revoke all on function public.call_reach(uuid) from public, anon;
grant execute on function public.call_reach(uuid) to authenticated;

-- Who to alert for one event (called only by the call-notify function, with the service key).
create or replace function public.call_notify_targets(p_schedule uuid)
returns table(email text, athletes text[], push jsonb)
language sql stable security definer set search_path to 'public' as $$
  select x.em,
         array_agg(distinct x.fn order by x.fn),
         coalesce((select jsonb_agg(jsonb_build_object('endpoint', p.endpoint, 'p256dh', p.p256dh, 'auth', p.auth))
                   from public.msg_push_subs p where lower(p.email) = x.em), '[]'::jsonb)
  from (
    select lower(r.email) as em, r.first_name as fn
    from public.meet_schedule s
    join public.entries e on e.meet_event_id = s.meet_event_id
    join public.registrations r on r.id = e.registration_id
    join public.meets m on m.id = s.meet_id and not coalesce(m.is_practice,false) and m.meet_date = (now() at time zone 'America/Los_Angeles')::date
    where s.id = p_schedule
  ) x
  group by x.em
$$;
revoke all on function public.call_notify_targets(uuid) from public, anon, authenticated;
grant execute on function public.call_notify_targets(uuid) to service_role;

commit;
