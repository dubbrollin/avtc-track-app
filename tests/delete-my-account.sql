-- "Delete my account": what is asked, what is switched off at once, the preview, and what is left at the end.
-- Run ONLY on a throwaway copy of the schema (it adds rows and rolls them back). Run it as postgres or supabase_admin.
\set QUIET on
begin;

insert into auth.users(id, email, instance_id, aud, role) values
 ('00000000-0000-0000-0000-00000000000a','admin@t.test','00000000-0000-0000-0000-000000000000','authenticated','authenticated'),
 ('00000000-0000-0000-0000-00000000000b','pat@t.test','00000000-0000-0000-0000-000000000000','authenticated','authenticated'),
 ('00000000-0000-0000-0000-00000000000c','coach@t.test','00000000-0000-0000-0000-000000000000','authenticated','authenticated'),
 ('00000000-0000-0000-0000-00000000000d','second@t.test','00000000-0000-0000-0000-000000000000','authenticated','authenticated'),
 ('00000000-0000-0000-0000-00000000000e','other@t.test','00000000-0000-0000-0000-000000000000','authenticated','authenticated');

-- fixtures without the app's own sign-up triggers
set local session_replication_role = replica;
insert into public.app_settings(key, value) values ('season_year','2027') on conflict (key) do update set value = '2027';
insert into public.coaches(email, name, first_name, last_name, team_code, role_type, approved, team_admin, is_admin) values
 ('admin@t.test','Ada Admin','Ada','Admin','TST','head_coach',true,true,true),
 ('coach@t.test','Cal Coach','Cal','Coach','TST','head_coach',true,false,false);
insert into public.registrations(id, season_year, sport, gender, dob, age_on_dec31, division, first_name, last_name, address, city, zip, phone, email,
  emergency_name, emergency_phone, medical_option, parent1_name, athlete_signature, athlete_signature_method, parent_signature, parent_signature_method, team_code, status, proof_path)
values ('30000000-0000-0000-0000-000000000001', 2027,'Track & Field','Girl','2016-01-01',11,'10U','Kid','One','1 St','Town','90000','555','Pat@t.test','E','555','clear','Pat Parent','x','typed','x','typed','TST','verified','reg/30000000-0000-0000-0000-000000000001.pdf');
insert into public.registrations(id, season_year, sport, gender, dob, age_on_dec31, division, first_name, last_name, address, city, zip, phone, email,
  emergency_name, emergency_phone, medical_option, parent1_name, athlete_signature, athlete_signature_method, parent_signature, parent_signature_method, team_code, status, proof_path)
values ('30000000-0000-0000-0000-000000000002', 2027,'Track & Field','Girl','2016-01-01',11,'10U','Kid','Other','1 St','Town','90000','555','other@t.test','E','555','clear','Pat Parent','x','typed','x','typed','TST','verified','reg/30000000-0000-0000-0000-000000000002.pdf');
insert into public.meets(id, name, meet_date, entries_close, season_year) values ('40000000-0000-0000-0000-000000000001', 'Meet', '2026-05-01', now(), 2026);
insert into public.results(id, meet_id, registration_id, athlete_name, gender, division, event_code, event_name, mark, team_code, is_relay, relay_runners, entered_by) values
 ('50000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','Kid One','Girl','10U','100','100m','14.00','TST',false,null,'admin@t.test'),
 ('50000000-0000-0000-0000-000000000002', '40000000-0000-0000-0000-000000000001',null,'Kid One','Girl','10U','200','200m','30.00','TST',false,null,'pat@t.test'),
 ('50000000-0000-0000-0000-000000000003', '40000000-0000-0000-0000-000000000001',null,'Test Team','Girl','10U','400R','4x100','60.00','TST',true,'Kid One, Kid Other, One, Kid','admin@t.test'),
 ('50000000-0000-0000-0000-000000000004', '40000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000002','Kid Other','Girl','10U','100','100m','15.00','TST',false,null,'admin@t.test');
insert into public.stage_log(meet_id, email, name, role, action, subject, was) values ('40000000-0000-0000-0000-000000000001','pat@t.test','Pat Parent','volunteer','Result changed','Kid One','Kid One TST, mark 14.1');
insert into public.athlete_fees(id, registration_id, team_code, season_year, amount_due) values ('60000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001','TST',2027,100);
insert into public.fee_payments(fee_id, team_code, method, amount, status, reported_by) values ('60000000-0000-0000-0000-000000000001','TST','cash',100,'received','pat@t.test');
insert into public.msg_channels(id, team_code, season_year, name, audience, mode, created_by) values
 ('10000000-0000-0000-0000-000000000001', 'TST',2027,'Whole team','team','chat','admin@t.test'),
 ('10000000-0000-0000-0000-000000000002', 'TST',2027,'Cal Coach - Pat Parent','direct','chat','coach@t.test');
insert into public.msg_dm(channel_id, team_code, coach_email, coach_name, parent_email, parent_name, athlete_names) values ('10000000-0000-0000-0000-000000000002','TST','coach@t.test','Cal Coach','pat@t.test','Pat Parent','Kid');
insert into public.msg_messages(id, channel_id, sender_id, sender_name, sender_role, sender_label, body, attachments) values
 ('20000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-00000000000b','Pat Parent','parent','Kid''s parent','see you there','[{"path":"10000000-0000-0000-0000-000000000001/a.jpg","name":"a.jpg"}]'),
 ('20000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-00000000000c','Cal Coach','coach',null,'ok','[]');
insert into public.msg_push_subs(endpoint, user_id, email, p256dh, auth) values ('https://push.test/1','00000000-0000-0000-0000-00000000000b','pat@t.test','k','a'), ('https://push.test/2','00000000-0000-0000-0000-00000000000c','coach@t.test','k','a');
insert into public.msg_prefs(email, email_on, email_always) values ('pat@t.test', true, true);
insert into public.msg_blocks(blocker_id, blocked_id, blocker_email, blocked_name) values ('00000000-0000-0000-0000-00000000000b','00000000-0000-0000-0000-00000000000c','pat@t.test','Cal Coach');
insert into public.store_orders(team_code, email, buyer_name, phone, athlete_name) values ('TST','pat@t.test','Pat Parent','555','Kid One');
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

create temp table who as select * from (values ('admin','00000000-0000-0000-0000-00000000000a'::uuid),('pat','00000000-0000-0000-0000-00000000000b'),('coach','00000000-0000-0000-0000-00000000000c'),('second','00000000-0000-0000-0000-00000000000d'),('other','00000000-0000-0000-0000-00000000000e')) w(n, id);
create function pg_temp.uid(p text) returns uuid language sql as $$ select id from who where n = p $$;
-- every row in the database that still mentions a word
create function pg_temp.seen(p text) returns text language plpgsql as $$
declare t record; n bigint; found_in text := '';
begin
  for t in select relname from pg_class where relkind = 'r' and relnamespace = 'public'::regnamespace loop
    execute format('select count(*) from public.%I x where x::text ~* $1', t.relname) into n using p;
    if n > 0 then found_in := found_in || ' ' || t.relname || '=' || n; end if;
  end loop;
  return trim(found_in);
end $$;

-- 1. what the page shows
select pg_temp.ok((account_deletion_check(pg_temp.uid('pat'))->'children')::text = '["Kid One"]', 'the parent sees only their own athlete');
select pg_temp.ok(jsonb_array_length(account_deletion_check(pg_temp.uid('coach'))->'last_admin_of') = 0, 'a coach is not a last admin');

-- 2. the last admin can't lock the league out
select pg_temp.ok(account_deletion_start(pg_temp.uid('admin'), false, false, false)->>'request' is null, 'the only admin is stopped');
insert into public.coaches(email, name, first_name, last_name, team_code, role_type, approved, is_admin) values ('ghost@t.test','No Signin','No','Signin','TST','head_coach',true,true);
select pg_temp.ok(account_deletion_start(pg_temp.uid('admin'), false, false, false)->>'request' is null, 'another admin without a sign-in does not count');
insert into public.coaches(email, name, first_name, last_name, team_code, role_type, approved, is_admin) values ('second@t.test','Sam Second','Sam','Second','TST','head_coach',true,true);
select pg_temp.ok((account_deletion_start(pg_temp.uid('admin'), false, false, false)->>'is_new')::boolean, 'with a second admin it goes through');
select pg_temp.ok(account_deletion_start(pg_temp.uid('second'), false, false, false)->>'request' is null, 'then the second admin is the last one and is stopped');
select cancel_account_deletion(id) from public.account_deletion_requests where user_id = pg_temp.uid('admin') limit 1;
select pg_temp.ok(not exists (select 1 from public.account_deletion_requests where status = 'open'), 'a request can be cancelled');

-- 3. asking switches alerts off at once
create temp table req as select account_deletion_start(pg_temp.uid('pat'), true, true, false) as j;
select pg_temp.ok((select j->>'is_new' from req) = 'true', 'the parent''s request is saved');
select pg_temp.ok(account_deletion_start(pg_temp.uid('pat'), true, false, false)->>'request' = (select j->>'request' from req), 'asking twice is the same request');
select pg_temp.ok((select count(*) from public.msg_push_subs) = 1, 'their phone alerts are gone, nobody else''s');
select pg_temp.ok((select bool_and(not email_on and not email_always and sms_phone is null) from public.msg_prefs where email = 'pat@t.test'), 'their email alerts are off');
select pg_temp.ok(not exists (select 1 from public.msg_blocks), 'their blocks are gone');
select pg_temp.ok(exists (select 1 from public.registrations where first_name = 'Kid' and last_name = 'One'), 'nothing else is deleted yet');

-- 4. preview first
create function pg_temp.req() returns uuid language sql as $$ select (j->>'request')::uuid from req $$;
select pg_temp.fails($q$select * from finish_account_deletion(pg_temp.req(), 'pat@t.test')$q$, 'finishing without looking at the list is refused');
create temp table shown as select * from finish_account_deletion(pg_temp.req());
select pg_temp.ok((select items from shown where step like 'Athlete registrations deleted%' limit 1) = 1, 'the preview counts the registration');
select pg_temp.ok((select max(items) from shown where step = 'Results kept without the name') = 2, 'and both results, linked or not');
select pg_temp.ok(exists (select 1 from auth.users where email = 'pat@t.test') and (select count(*) from public.results where athlete_name = 'Kid One') = 2, 'the preview changes nothing');
select pg_temp.fails($q$select * from finish_account_deletion(pg_temp.req(), 'coach@t.test')$q$, 'the wrong email is refused');

-- 5. finish
create temp table done as select * from finish_account_deletion(pg_temp.req(), 'Pat@t.test');
select pg_temp.ok((select jsonb_agg(items order by step, items) from done where step !~ 'PREVIEW') = (select jsonb_agg(items order by step, items) from shown where step !~ 'PREVIEW'), 'it did exactly what the preview said');
select pg_temp.ok(not exists (select 1 from auth.users where email = 'pat@t.test'), 'the sign-in is gone');
select pg_temp.ok(pg_temp.seen('(^|[^-])pat@t\.test') = '', 'their email is nowhere: ' || pg_temp.seen('pat@t\.test'));
select pg_temp.ok(pg_temp.seen('kid one|one, kid') = '', 'the athlete''s name is nowhere: ' || pg_temp.seen('kid one|one, kid'));
select pg_temp.ok(pg_temp.seen('pat parent') in ('registrations=1'), 'the parent''s name is only on the other family''s test row: ' || pg_temp.seen('pat parent'));
select pg_temp.ok((select count(*) from public.results where mark in ('14.00','30.00') and athlete_name = 'Athlete' and registration_id is null) = 2, 'the published marks stay without a name');
select pg_temp.ok((select relay_runners from public.results where is_relay and relay_runners ~ 'Kid Other') = 'Athlete, Kid Other, Athlete', 'the relay keeps the other runner');
select pg_temp.ok((select body from public.msg_messages where id = '20000000-0000-0000-0000-000000000001') = 'see you there' and (select sender_name from public.msg_messages where id = '20000000-0000-0000-0000-000000000001') = 'Deleted account', 'the message stays without the person');
select pg_temp.ok(exists (select 1 from public.registrations where last_name = 'Other') and exists (select 1 from public.results where athlete_name = 'Kid Other') and exists (select 1 from public.coaches where email = 'coach@t.test'), 'other people are untouched');
select pg_temp.ok((select sum(jsonb_array_length(files)) from public.account_deletion_requests where status = 'finished') = 2, 'the files to remove are listed');
select pg_temp.ok((select kept_payments::text from public.account_deletion_requests where status = 'finished' and jsonb_array_length(kept_payments) = 1) ~ '100', 'the payment is kept as an amount only');

-- 6. server only
select pg_temp.ok(not has_table_privilege('authenticated','public.account_deletion_requests','select') and not has_table_privilege('anon','public.account_deletion_requests','insert'), 'no app access to the requests');
select pg_temp.ok(not has_function_privilege('authenticated','public.account_deletion_start(uuid,boolean,boolean,boolean)','execute') and not has_function_privilege('anon','public.account_deletion_check(uuid)','execute')
  and not has_function_privilege('service_role','public.finish_account_deletion(uuid,text)','execute') and has_function_privilege('service_role','public.account_deletion_start(uuid,boolean,boolean,boolean)','execute'), 'only the server can call the functions');

rollback;
\echo ALL PASSED
