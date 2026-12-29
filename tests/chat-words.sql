-- Team chat word filter: the worst words are refused in messages, file names and polls; ordinary words and names are not.
-- Run ONLY on a throwaway copy of the schema (it adds rows and rolls them back).
\set QUIET on
begin;

insert into auth.users(id, email, instance_id, aud, role) values
 ('00000000-0000-0000-0000-00000000000a','admin@t.test','00000000-0000-0000-0000-000000000000','authenticated','authenticated');
set local session_replication_role = replica;
insert into public.team_messaging(team_code, enabled) values ('TST', true);
insert into public.app_settings(key, value) values ('season_year','2027') on conflict (key) do update set value = '2027';
insert into public.league_teams(code, name) values ('TST','Test Team');
insert into public.coaches(email, name, team_code, role_type, approved, team_admin) values ('admin@t.test','Ada Admin','TST','head_coach',true,true);
insert into public.msg_channels(id, team_code, season_year, name, audience, mode) values ('10000000-0000-0000-0000-000000000001', 'TST',2027,'Whole team','team','chat');
insert into public.msg_rules_accepted(user_id) values ('00000000-0000-0000-0000-00000000000a');
set local session_replication_role = origin;

create function pg_temp.be(n text) returns void language plpgsql security definer as $$
declare u record;
begin
  select id, email into u from auth.users where email = n || '@t.test';
  perform set_config('request.jwt.claims', json_build_object('sub', u.id, 'email', u.email, 'role','authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', u.id::text, true);
  perform set_config('request.jwt.claim.email', u.email, true);
end $$;
create function pg_temp.ok(v boolean, what text) returns void language plpgsql as $$
begin if v is not true then raise exception 'FAIL: %', what; end if; raise info 'ok - %', what; end $$;
create function pg_temp.fails(q text, what text) returns void language plpgsql as $$
begin
  begin execute q; exception when others then raise info 'ok - % (%)', what, sqlerrm; return; end;
  raise exception 'FAIL: %', what;
end $$;
grant execute on all functions in schema pg_temp to authenticated;

select pg_temp.ok(bool_and(public.msg_not_allowed(w)), 'refused: ' || string_agg(w, ' | ')) from unnest(array['shit','Sh1t happens','this is BULLSHIT!','what the fuck','f*ck','fuuuck','motherfucker','b!tch bitch','you asshole','a$$hole','kill yourself','KYS']) w;
select pg_temp.ok(not bool_or(public.msg_not_allowed(w)), 'allowed: ' || string_agg(w, ' | ')) from unnest(array['Great job today!','Practice at 5:30, bring shot put shoes','Coach Dickson and Mr. Cockburn','Scunthorpe','We pass the baton','Heat 1: 14.55, heat 2: 15.77','class assignments','She hit her mark','4x100 at 3:45 @ the track','Titus ran 13.05','Essex, Sussex','duck duck goose']) w;

set local role authenticated;
select pg_temp.be('admin');
select msg_post('10000000-0000-0000-0000-000000000001', 'See you at the meet', '[]');
select pg_temp.fails($q$select msg_post('10000000-0000-0000-0000-000000000001', 'this is bullshit', '[]')$q$, 'a message is refused');
select pg_temp.fails($q$select msg_poll_create('10000000-0000-0000-0000-000000000001', 'Snack?', '["Oranges","Shit"]')$q$, 'a poll answer is refused');
select msg_poll_create('10000000-0000-0000-0000-000000000001', 'Snack?', '["Oranges","Apples"]');
select pg_temp.ok((select count(*) from msg_messages) = 2, 'only the clean message and the clean poll were posted');
reset role;
select pg_temp.fails($q$insert into public.team_photos(team_code, path, caption, uploaded_by) values ('TST','x.jpg','holy shit','00000000-0000-0000-0000-00000000000a')$q$, 'a photo caption is refused');
rollback;
\echo ALL PASSED
