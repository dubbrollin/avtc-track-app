-- The family's answer about the AI check: kept as given, never turned into a yes by anyone else.
-- Run ONLY on a throwaway copy of the schema (it adds rows and rolls them back).
\set QUIET on
begin;

insert into auth.users(id, email, instance_id, aud, role) values
 ('00000000-0000-0000-0000-00000000000a','admin@t.test','00000000-0000-0000-0000-000000000000','authenticated','authenticated'),
 ('00000000-0000-0000-0000-00000000000b','pat@t.test','00000000-0000-0000-0000-000000000000','authenticated','authenticated');
set local session_replication_role = replica;
insert into public.app_settings(key, value) values ('season_year','2027') on conflict (key) do update set value = '2027';
delete from public.app_settings where key like 'certification_date%' or key like 'late%';
insert into public.league_teams(code, name, conference) values ('TST','Test Team','East') on conflict do nothing;
insert into public.coaches(email, name, team_code, role_type, approved, team_admin, is_admin, president_conference, president_season) values ('admin@t.test','Ada Admin','TST','head_coach',true,true,true,'East',2027);
set local session_replication_role = origin;

create function pg_temp.be(n text) returns void language plpgsql security definer as $$
declare u record;
begin
  select id, email into u from auth.users where email = n || '@t.test';
  perform set_config('request.jwt.claims', case when u.id is null then '{"role":"anon"}' else json_build_object('sub', u.id, 'email', u.email, 'role','authenticated')::text end, true);
  perform set_config('request.jwt.claim.sub', coalesce(u.id::text,''), true);
  perform set_config('request.jwt.claim.email', coalesce(u.email,''), true);
end $$;
create function pg_temp.ok(v boolean, what text) returns void language plpgsql as $$
begin if v is not true then raise exception 'FAIL: %', what; end if; raise info 'ok - %', what; end $$;
create function pg_temp.fails(q text, what text) returns void language plpgsql as $$
begin
  begin execute q; exception when others then raise info 'ok - % (%)', what, sqlerrm; return; end;
  raise exception 'FAIL: %', what;
end $$;
-- a registration the way the form sends it (n = last part of the id and the child's name)
create function pg_temp.reg(n int, mail text, ans boolean, proof text default 'registrations/x.pdf', sp text default 'Track & Field') returns void language plpgsql as $$
begin
  insert into public.registrations(id, season_year, sport, gender, dob, age_on_dec31, division, first_name, last_name, address, city, zip, phone, email,
    emergency_name, emergency_phone, medical_option, parent1_name, athlete_signature, athlete_signature_method, parent_signature, parent_signature_method, team_code, status, dob_check_status, proof_path, proof_type, proof_ai_ok)
  values (('30000000-0000-0000-0000-00000000000'||n)::uuid, 2027, sp, 'Girl','2016-01-01',10,'10U','Kid'||chr(64+n),'One'||chr(64+n),'1 St','Town','90000','555',mail,
    'E','555','clear','Pat Parent','x','typed','x','typed','TST','submitted','pending',proof,'passport',ans);
end $$;
create function pg_temp.r(n int) returns public.registrations language sql security definer as $$ select * from public.registrations where id = ('30000000-0000-0000-0000-00000000000'||n)::uuid $$;
grant execute on all functions in schema pg_temp to anon, authenticated;

set local role anon;
select pg_temp.be('nobody');
select pg_temp.reg(1,'pat@t.test',true);
select pg_temp.reg(2,'pat@t.test',false);
select pg_temp.reg(3,'pat@t.test',null);
select pg_temp.ok((pg_temp.r(1)).proof_ai_ok and (pg_temp.r(1)).dob_check_note is null, 'signed out: yes is kept');
select pg_temp.ok((pg_temp.r(2)).proof_ai_ok = false and (pg_temp.r(2)).status = 'submitted' and (pg_temp.r(2)).dob_check_status = 'pending' and (pg_temp.r(2)).dob_check_note ~ 'by eye', 'signed out: no is kept, the registration goes in, and a person is asked to look');
select pg_temp.ok((pg_temp.r(3)).proof_ai_ok = false, 'an old copy of the form that never asked counts as no');

reset role; set local role authenticated;
select pg_temp.be('pat');
select pg_temp.reg(4,'pat@t.test',true);
select pg_temp.ok((pg_temp.r(4)).proof_ai_ok, 'signed-in parent: yes is kept');
update public.registrations set proof_ai_ok = false where id = '30000000-0000-0000-0000-000000000004';
update public.registrations set proof_ai_ok = true where id = '30000000-0000-0000-0000-000000000002';
select pg_temp.ok((pg_temp.r(4)).proof_ai_ok and (pg_temp.r(2)).proof_ai_ok = false, 'a parent cannot change either answer afterwards');

select pg_temp.be('admin');
select pg_temp.reg(5,'pat@t.test',true);
select pg_temp.ok((pg_temp.r(5)).proof_ai_ok = false, 'staff filling in the form for a family cannot agree for them');
select pg_temp.reg(6,'admin@t.test',true);
select pg_temp.ok((pg_temp.r(6)).proof_ai_ok, 'a coach registering their own child can agree');
select pg_temp.fails($q$update public.registrations set proof_ai_ok = true where id = '30000000-0000-0000-0000-000000000002'$q$, 'staff cannot turn a no into a yes');
select pg_temp.fails($q$update public.registrations set proof_ai_ok = null where id = '30000000-0000-0000-0000-000000000002'$q$, 'or clear it');
update public.registrations set status = 'reviewed' where id = '30000000-0000-0000-0000-000000000002';
select pg_temp.ok((pg_temp.r(2)).status = 'reviewed' and (pg_temp.r(2)).proof_ai_ok = false, 'staff can still review a registration with a no');

-- registered before we asked (put in by the server, no answer): stays null and can still be reviewed
reset role;
select set_config('request.jwt.claims','',true), set_config('request.jwt.claim.sub','',true), set_config('request.jwt.claim.email','',true);
select pg_temp.reg(7,'pat@t.test',null);
update public.registrations set dob_check_status = 'match', dob_check_note = 'ok' where id = '30000000-0000-0000-0000-000000000007';
select pg_temp.ok((pg_temp.r(7)).proof_ai_ok is null and (pg_temp.r(7)).dob_check_status = 'match', 'registered before we asked: unchanged');
rollback;
\echo ALL PASSED
