-- Report message / Block user: database rules.
-- Run ONLY on a throwaway copy of the schema (it adds rows and rolls them back):
--   psql -v ON_ERROR_STOP=1 -d <copy> -f tests/messenger-safety.sql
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

-- ---------- report ----------
select pg_temp.be('pat');
select pg_temp.ok((select count(*) from msg_messages) = 2, 'parent sees both messages to start');
select msg_report('20000000-0000-0000-0000-000000000002', 'This is abusive');
select msg_report('20000000-0000-0000-0000-000000000002', 'This is abusive (again)');
select pg_temp.fails($q$select * from msg_reports$q$, 'nobody reads the reports table directly');
select pg_temp.fails($q$select * from msg_reports_open('TST')$q$, 'a parent cannot see reports');
select pg_temp.be('out');
select pg_temp.fails($q$select msg_report('20000000-0000-0000-0000-000000000002','x')$q$, 'a stranger cannot report');
select pg_temp.be('coach');
select pg_temp.fails($q$select msg_report('20000000-0000-0000-0000-000000000002','x')$q$, 'cannot report your own message');
select pg_temp.fails($q$select * from msg_reports_open('TST')$q$, 'a coach who is not team admin cannot see reports');

select pg_temp.be('admin');
select pg_temp.ok((select count(*) from msg_reports_open('TST')) = 1, 'team admin sees one report, not two from the same person');
select pg_temp.ok((select reason = 'This is abusive (again)' and sender_name = 'Cal Coach' and body = 'rude words' and reporter_name <> '' and channel_name = 'Whole team' from msg_reports_open('TST')), 'the report shows who, what, why and where');

-- ---------- block ----------
select pg_temp.be('pat');
select msg_block('20000000-0000-0000-0000-000000000002');
select pg_temp.ok((select count(*) from msg_messages) = 1 and not exists(select 1 from msg_messages where body = 'rude words'), 'blocked sender''s messages are hidden from the blocker');
select pg_temp.ok((select last_body = 'from admin' and unread = 1 from msg_my_channels('TST')), 'chat list preview and unread count skip the blocked sender');
select pg_temp.ok((select count(*) = 1 and bool_and(name = 'Cal Coach') from msg_my_blocks()), 'blocker sees who they blocked');
select pg_temp.be('admin');
select pg_temp.ok((select count(*) from msg_messages) = 2, 'other people still see the messages');
select pg_temp.ok((select count(*) from msg_my_blocks()) = 0, 'blocks are private to the blocker');
select pg_temp.fails($q$select msg_block('20000000-0000-0000-0000-000000000001')$q$, 'cannot block yourself');
select pg_temp.be('out');
select pg_temp.fails($q$select msg_block('20000000-0000-0000-0000-000000000001')$q$, 'a stranger cannot block from a chat they are not in');

-- no alerts from a blocked sender
reset role;
select pg_temp.ok(not exists(select 1 from msg_notify_targets('20000000-0000-0000-0000-000000000002') where to_email = 'pat@t.test'), 'no alert for a message from someone you blocked');
set local role authenticated;

select pg_temp.be('pat');
select msg_unblock('00000000-0000-0000-0000-00000000000c');
select pg_temp.ok((select count(*) from msg_messages) = 2, 'unblock brings the messages back');

-- ---------- act on a report ----------
select pg_temp.be('admin');
select set_config('test.report', (select id::text from msg_reports_open('TST')), true);
select pg_temp.be('pat');
select pg_temp.fails($q$select msg_report_resolve(current_setting('test.report')::uuid, true)$q$, 'a parent cannot resolve reports');
select pg_temp.be('admin');
select msg_report_resolve((select id from msg_reports_open('TST')), true);
select pg_temp.ok((select deleted_at is not null and body = '' from msg_messages where id = '20000000-0000-0000-0000-000000000002'), 'resolve with remove takes the message down');
select pg_temp.ok((select count(*) from msg_reports_open('TST')) = 0, 'a resolved report leaves the list');
select pg_temp.be('pat');
select msg_report('20000000-0000-0000-0000-000000000001', '');
select pg_temp.be('admin');
select msg_report_resolve((select id from msg_reports_open('TST')), false);
select pg_temp.ok((select body = 'from admin' from msg_messages where id = '20000000-0000-0000-0000-000000000001') and (select count(*) from msg_reports_open('TST')) = 0, 'dismiss keeps the message');

rollback;
\echo ALL PASSED
