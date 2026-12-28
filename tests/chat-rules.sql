-- Chat rules: nobody posts in team chat until they have agreed to them.
-- Run ONLY on a throwaway copy of the schema (it adds rows and rolls them back).
\set QUIET on
begin;

insert into auth.users(id, email, instance_id, aud, role) values
 ('00000000-0000-0000-0000-00000000000a','admin@t.test','00000000-0000-0000-0000-000000000000','authenticated','authenticated'),
 ('00000000-0000-0000-0000-00000000000b','pat@t.test','00000000-0000-0000-0000-000000000000','authenticated','authenticated'),
 ('00000000-0000-0000-0000-00000000000c','coach@t.test','00000000-0000-0000-0000-000000000000','authenticated','authenticated'),
 ('00000000-0000-0000-0000-00000000000d','out@t.test','00000000-0000-0000-0000-000000000000','authenticated','authenticated');

-- fixtures without the app's own sign-up triggers
set local session_replication_role = replica;
insert into public.app_settings(key, value) values ('season_year','2027') on conflict (key) do update set value = '2027';
insert into public.team_messaging(team_code, enabled) values ('TST', true);
insert into public.coaches(email, name, team_code, role_type, approved, team_admin) values
 ('admin@t.test','Ada Admin','TST','head_coach',true,true),
 ('coach@t.test','Cal Coach','TST','head_coach',true,false);
insert into public.registrations(season_year, sport, gender, dob, age_on_dec31, division, first_name, last_name, address, city, zip, phone, email,
  emergency_name, emergency_phone, medical_option, parent1_name, athlete_signature, athlete_signature_method, parent_signature, parent_signature_method, team_code, status)
values (2027,'Track & Field','Girl','2016-01-01',11,'10U','Kid','One','1 St','Town','90000','555','pat@t.test','E','555','clear','Pat Parent','x','typed','x','typed','TST','verified');
insert into public.msg_channels(id, team_code, season_year, name, audience, mode) values
 ('10000000-0000-0000-0000-000000000001','TST',2027,'Whole team','team','chat');
insert into public.msg_messages(id, channel_id, sender_id, sender_name, sender_role, body, created_at) values
 ('20000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-00000000000a','Ada Admin','coach','from admin', now() - interval '2 min'),
 ('20000000-0000-0000-0000-000000000002','10000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-00000000000c','Cal Coach','coach','rude words', now() - interval '1 min');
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

set local role authenticated;

select pg_temp.be('pat');
select pg_temp.ok(not msg_rules_ok(), 'a new person has not agreed yet');
select pg_temp.fails($q$select msg_post('10000000-0000-0000-0000-000000000001', 'hello', '[]')$q$, 'cannot post before agreeing');
select msg_accept_rules();
select msg_accept_rules();   -- agreeing twice is fine
select pg_temp.ok(msg_rules_ok(), 'agreeing is remembered');
select msg_post('10000000-0000-0000-0000-000000000001', 'hello', '[]');
select pg_temp.ok((select count(*) from msg_messages where body = 'hello') = 1, 'can post after agreeing');
select pg_temp.fails($q$select * from msg_rules_accepted$q$, 'nobody reads the agreement list directly');
select pg_temp.be('admin');
select pg_temp.ok(not msg_rules_ok(), 'one person agreeing does not cover another');
select pg_temp.fails($q$select msg_post('10000000-0000-0000-0000-000000000001', 'coach note', '[]')$q$, 'a team admin must agree too');

reset role;
select pg_temp.ok(not has_function_privilege('anon', 'public.msg_accept_rules()', 'execute'), 'signed-out visitors cannot call it');

rollback;
\echo ALL PASSED
