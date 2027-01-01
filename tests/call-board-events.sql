-- The Call Board by event. Run on a throwaway copy of the live database. Changes nothing (rolled back).
\set QUIET on
\set ON_ERROR_STOP on
begin;
set local session_replication_role = replica;      -- test rows only: no triggers
insert into public.meets (id, name, meet_date, status, season_year, team_codes, is_practice, entries_close)
  values ('cb000000-0000-4000-8000-000000000001','Board test',public.stage_today(),'open',public.current_season(),array['ZZT'],false,now()),
         ('cb000000-0000-4000-8000-000000000002','Board practice',public.stage_today(),'open',public.current_season(),array['ZZT'],true,now());
create temp table reg as select * from public.registrations limit 1;
update reg set id='cb000000-0000-4000-8000-0000000000a1', email='board@test.example', first_name='Maya', last_name='Secretname', division='Gremlin', gender='Girl', status='verified', sport='Track & Field', season_year=public.current_season(), team_code='ZZT';
insert into public.registrations select * from reg;
update reg set id='cb000000-0000-4000-8000-0000000000a2', email='other@test.example', first_name='Otherkid';
insert into public.registrations select * from reg;
insert into public.meet_events (id, meet_id, code, name, division, gender, is_relay, is_field)
  select case when d='Gremlin' and g='Girl' and c='200' then 'cb000000-0000-4000-8000-0000000000e1'::uuid else gen_random_uuid() end, 'cb000000-0000-4000-8000-000000000001', c, c, d, g, false, false
    from unnest(array['100','200']) c, unnest(array['Gremlin','Bantam']) d, unnest(array['Girl','Boy']) g;
insert into public.entries (meet_id, registration_id, meet_event_id, entered_by) values ('cb000000-0000-4000-8000-000000000001','cb000000-0000-4000-8000-0000000000a1','cb000000-0000-4000-8000-0000000000e1','staff@test.example');
insert into public.stage_calls (meet_id, kind, call_key, ev_nos, title, level, event_code, groups, at)
  values ('cb000000-0000-4000-8000-000000000001','track','98','{98}','Gremlin Girls 200m Dash',1,'200','[{"division":"Gremlin","gender":"Girl"}]', now()-interval '5 hours');
insert into public.stage_calls (meet_id, kind, call_key, ev_nos, title, level, event_code, groups, at, by_email)
  select 'cb000000-0000-4000-8000-000000000001','track','x'||n,'{1}','Filler',2,'F'||n,'[{"division":"Bantam","gender":"Boy"}]', now()-interval '1 hour','staff@test.example' from generate_series(1,390) n;
insert into public.stage_calls (meet_id, kind, call_key, ev_nos, title, level, event_code, groups, at)
  values ('cb000000-0000-4000-8000-000000000001','track','98','{98}','Gremlin Girls 200m Dash',1,'200','[{"division":"Gremlin","gender":"Girl"}]', now()-interval '4 hours');
insert into public.meet_schedule (id, meet_id, ev_no, name, meet_event_id) values
  ('cb000000-0000-4000-8000-0000000000b1','cb000000-0000-4000-8000-000000000001','98','Girls 200',  'cb000000-0000-4000-8000-0000000000e1'),
  ('cb000000-0000-4000-8000-0000000000b2','cb000000-0000-4000-8000-000000000001','7','Coaches Mile', null);
insert into public.meet_call_marks (meet_id, schedule_id, call_idx, state) values ('cb000000-0000-4000-8000-000000000001','cb000000-0000-4000-8000-0000000000b1',1,'made');
set local session_replication_role = origin;

set local role authenticated;
select set_config('request.jwt.claims','{"email":"Board@test.example","role":"authenticated"}',true) is not null as ok \gset
do $$
declare b jsonb := public.call_board('cb000000-0000-4000-8000-000000000001'); e jsonb := public.call_board_events('cb000000-0000-4000-8000-000000000001'); c jsonb;
begin
  select x into c from jsonb_array_elements(b->'calls') x where x->>'event_code'='200' and x->>'source'='staging';
  if c is null then raise exception 'FAIL: an early call is lost when over 200 went out'; end if;
  if (select count(*) from jsonb_array_elements(b->'calls') x where x->>'event_code'='200' and x->>'source'='staging') <> 1 or (c->>'at')::timestamptz < now()-interval '4 hours 1 minute' then raise exception 'FAIL: a call sent again must show once, latest time'; end if;
  if c->'groups' <> '[{"gender":"Girl","division":"Gremlin"}]' then raise exception 'FAIL: the call does not say its event'; end if;
  if not exists (select 1 from jsonb_array_elements(b->'calls') x where x->>'source'='schedule' and x->>'event_code'='200' and x->'groups'->0->>'division'='Gremlin') then raise exception 'FAIL: linked Call Room call has no event'; end if;
  if jsonb_array_length(e->'events') <> 8 then raise exception 'FAIL: events %', jsonb_array_length(e->'events'); end if;
  if (select string_agg((x->>'code')||(x->>'division')||(x->>'gender'),',') from jsonb_array_elements(e->'events') x where x->'yours' = '["Maya"]') <> '200GremlinGirl' then raise exception 'FAIL: own athlete on the wrong event'; end if;
  if (select count(*) from jsonb_array_elements(e->'events') x where x->'age_group' = '["Maya"]') <> 2 then raise exception 'FAIL: age group'; end if;
  if (select string_agg(x->>'name',',') from jsonb_array_elements(e->'schedule') x) <> 'Coaches Mile' then raise exception 'FAIL: unlinked schedule rows'; end if;
  if (b::text||e::text) ~ '(Otherkid|Secretname|@)' then raise exception 'FAIL: somebody else is on the board'; end if;
  begin perform public.call_board_events('cb000000-0000-4000-8000-000000000002'); raise exception 'FAIL: family reads a practice meet'; exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claims','{"email":"stranger@test.example","role":"authenticated"}',true) is not null as ok \gset
do $$ begin perform public.call_board_events('cb000000-0000-4000-8000-000000000001'); raise exception 'FAIL: a stranger reads the events'; exception when insufficient_privilege then null; end $$;
set local role anon;
do $$ begin perform public.call_board_events('cb000000-0000-4000-8000-000000000001'); raise exception 'FAIL: a signed-out visitor reads the events'; exception when insufficient_privilege then null; end $$;
rollback;
\echo ALL PASSED
