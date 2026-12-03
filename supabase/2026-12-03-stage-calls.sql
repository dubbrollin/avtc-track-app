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
  failed      int not null default 0
);
create index if not exists stage_calls_meet on public.stage_calls(meet_id, at desc);
-- parents are alerted once per race / flight and call level, even if the button is tapped again
create unique index if not exists stage_calls_alert_once on public.stage_calls(meet_id, call_key, level) where alerted_at is not null;

alter table public.stage_calls enable row level security;
drop policy if exists "stagers read" on public.stage_calls;
create policy "stagers read" on public.stage_calls for select to authenticated using (public.can_stage());

-- All writes go through here. An automatic call is refused ({sent:false}) when this race / flight already sent its automatic call,
-- or the target already had a Final call, so late arrivals, re-seeding or a second phone never repeat or skip ahead.
create or replace function public.staging_call(p jsonb) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare v_meet uuid := (p->>'meet_id')::uuid; v_auto boolean := coalesce((p->>'auto')::boolean,false);
        v_id uuid; v_at timestamptz;
begin
  perform public.stage_guard();
  perform pg_advisory_xact_lock(hashtext('stage_calls:' || v_meet::text));
  if v_auto and exists (select 1 from public.stage_calls c where c.meet_id = v_meet
       and ((c.auto and c.from_key = p->>'from_key') or (c.call_key = p->>'call_key' and c.level = 3))) then
    return jsonb_build_object('sent', false);
  end if;
  insert into public.stage_calls (meet_id, kind, call_key, from_key, ev_nos, title, level, auto, event_code, is_relay, groups, by_email)
  values (v_meet, p->>'kind', p->>'call_key', p->>'from_key',
          array(select jsonb_array_elements_text(p->'ev_nos')::int), p->>'title', (p->>'level')::int, v_auto,
          p->>'event_code', coalesce((p->>'is_relay')::boolean,false), p->'groups', lower(coalesce(auth.jwt()->>'email','')))
  returning id, at into v_id, v_at;
  return jsonb_build_object('sent', true, 'id', v_id, 'at', v_at);
end $$;
revoke all on function public.staging_call(jsonb) from public, anon;
grant execute on function public.staging_call(jsonb) to authenticated;

-- Who to alert for one call: parents of athletes entered in the called events (called only by call-notify, with the service key).
create or replace function public.stage_call_targets(p_call uuid)
returns table(email text, athletes text[], push jsonb)
language sql stable security definer set search_path to 'public' as $$
  select x.em,
         array_agg(distinct x.fn order by x.fn),
         coalesce((select jsonb_agg(jsonb_build_object('endpoint', p.endpoint, 'p256dh', p.p256dh, 'auth', p.auth))
                   from public.msg_push_subs p where lower(p.email) = x.em), '[]'::jsonb)
  from (
    select lower(r.email) as em, r.first_name as fn
    from public.stage_calls c
    join public.meet_events ev on ev.meet_id = c.meet_id and ev.code = c.event_code and ev.is_relay = c.is_relay
      and exists (select 1 from jsonb_array_elements(c.groups) g where g->>'division' = ev.division and g->>'gender' = ev.gender)
    join public.entries e on e.meet_event_id = ev.id
    join public.registrations r on r.id = e.registration_id
    where c.id = p_call and r.email is not null
  ) x
  group by x.em
$$;
revoke all on function public.stage_call_targets(uuid) from public, anon, authenticated;
grant execute on function public.stage_call_targets(uuid) to service_role;

notify pgrst, 'reload schema';
commit;
