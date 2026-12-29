-- ============================================================================
-- "Delete my account" inside the app (2026-12-29). Run as supabase_admin. Safe to run more than once.
-- ============================================================================
-- A person asks in the app (delete-account.html). The edge function delete-account saves the request here, switches off
-- their alerts, signs them out everywhere and blocks sign-in. You finish it within 30 days:
--   1. See what is waiting:   select id, email, also_children, due_at from public.account_deletion_requests where status = 'open' order by due_at;
--   2. See what would go:     select * from public.finish_account_deletion('<id>');            -- changes nothing
--   3. Do it:                 select * from public.finish_account_deletion('<id>', '<the email>');  -- cannot be undone
--   4. Remove the files (birth documents, chat attachments): call the delete-account function on the server with the
--      service key:  { "op": "files", "request": "<id>" }
--   Changed their mind before step 3:  select public.cancel_account_deletion('<id>');
-- Database backups and saved meet backup files keep old copies until they are replaced.

create table if not exists public.account_deletion_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null,
  email text,                                    -- cleared when finished
  also_children boolean not null default false,
  used_apple boolean not null default false,
  apple_revoked boolean not null default false,
  status text not null default 'open' check (status in ('open','finished','cancelled')),
  requested_at timestamptz not null default now(),
  due_at timestamptz not null default now() + interval '30 days',
  previewed_at timestamptz,
  finished_at timestamptz,
  files jsonb not null default '[]',             -- stored files still to remove: [{bucket, name}]
  files_deleted_at timestamptz,
  kept_payments jsonb not null default '[]'      -- payment records we may have to keep: amounts and dates, no names
);
alter table public.account_deletion_requests enable row level security;   -- no policies: the server only
revoke all on table public.account_deletion_requests from public, anon, authenticated;
grant select, insert, update on table public.account_deletion_requests to service_role;
create unique index if not exists account_deletion_one_open on public.account_deletion_requests (user_id) where status = 'open';

-- What the page shows before someone confirms: their athletes, and whether they are the last person able to run a league.
create or replace function public.account_deletion_check(p_user uuid) returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
declare v_email text; v_open uuid;
begin
  select lower(u.email) into v_email from auth.users u where u.id = p_user;
  if v_email is null then raise exception 'Account not found.'; end if;
  select a.id into v_open from public.account_deletion_requests a where a.user_id = p_user and a.status = 'open' limit 1;
  return jsonb_build_object('email', v_email, 'open_request', v_open,
    'demo', v_email like '%@lookaround.demo',
    'children', coalesce((select jsonb_agg(distinct trim(g.first_name || ' ' || g.last_name)) from public.registrations g where lower(g.email) = v_email), '[]'),
    -- the last admin who can still sign in; someone already leaving doesn't count as the other one
    'last_admin_of', coalesce((select jsonb_agg('the league'::text) from (select 1) one
      where exists (select 1 from public.coaches m where lower(m.email) = v_email and m.approved is true and m.is_admin is true)
        and not exists (select 1 from public.coaches o join auth.users u on lower(u.email) = lower(o.email)
          where o.approved is true and o.is_admin is true and u.id <> p_user
            and not exists (select 1 from public.account_deletion_requests a where a.user_id = u.id and a.status = 'open'))), '[]'));
end $$;

-- Save the request and switch the person's alerts and chat settings off right away. Asking twice returns the first request.
create or replace function public.account_deletion_start(p_user uuid, p_children boolean, p_used_apple boolean, p_apple_revoked boolean) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare v jsonb; v_email text; v_id uuid := gen_random_uuid(); r record;
begin
  perform pg_advisory_xact_lock(hashtext('account_deletion'));   -- two admins leaving at the same moment can't both be "not the last"
  v := public.account_deletion_check(p_user);
  if v->>'open_request' is not null then return v || jsonb_build_object('request', v->>'open_request', 'is_new', false); end if;
  if jsonb_array_length(v->'last_admin_of') > 0 or (v->>'demo')::boolean then return v || jsonb_build_object('request', null, 'is_new', false); end if;
  v_email := v->>'email';
  insert into public.account_deletion_requests (id, user_id, email, also_children, used_apple, apple_revoked)
    values (v_id, p_user, v_email, coalesce(p_children, false), coalesce(p_used_apple, false), coalesce(p_apple_revoked, false));
  for r in select id from public.account_deletion_requests where id = v_id loop
    delete from public.msg_push_subs where (user_id = p_user or lower(email) = v_email);
    delete from public.msg_mutes where (user_id = p_user or lower(email) = v_email);
    delete from public.msg_blocks where blocker_id = p_user;
    delete from public.msg_rules_accepted where user_id = p_user;
    -- no row would mean "email me", so alerts are saved as off until the account is gone
    insert into public.msg_prefs (email, email_on, sms_on, sms_phone, sms_consent_at, alert_team_chat, email_always)
      values (v_email, false, false, null, null, false, false)
    on conflict (email) do update set email_on = false, sms_on = false, sms_phone = null, sms_consent_at = null, alert_team_chat = false, email_always = false, updated_at = now();
  end loop;
  return v || jsonb_build_object('request', v_id, 'is_new', true);
end $$;

-- Finish one request. Without the email it only lists what would happen: the same steps run and are then undone.
create or replace function public.finish_account_deletion(p_request uuid, p_confirm text default null)
returns table (step text, items bigint)
language plpgsql set search_path to 'public' as $$
#variable_conflict use_column
declare r public.account_deletion_requests; v_uid uuid; v_email text; v_kids uuid[]; v_teams text[]; v_re text; v_chats uuid[];
  v_files jsonb; v_kept jsonb; v_list jsonb := '[]'; n bigint; c record; v_mail_off text := 'deleted-' || p_request;
begin
  if session_user not in ('postgres','supabase_admin') then raise exception 'Run this on the server.'; end if;
  select * into r from public.account_deletion_requests where id = p_request and status = 'open' order by id limit 1;
  if r.id is null then raise exception 'No open request with that number.'; end if;
  v_uid := r.user_id; v_email := lower(r.email);
  if p_confirm is not null then
    if lower(trim(p_confirm)) <> v_email then raise exception 'That email does not match this request. Nothing was changed.'; end if;
    if r.previewed_at is null then raise exception 'Look at the list first: run this without the email.'; end if;
  end if;
  begin
    for r in select * from public.account_deletion_requests where id = p_request and status = 'open' order by id loop
      v_files := '[]'; v_kept := '[]';

      -- ------------------------------------------------ the children's records, only when they asked
      if r.also_children then
        select coalesce(array_agg(g.id), '{}'), coalesce(array_agg(distinct g.team_code), '{}'),
               string_agg(distinct f.fn || '\s+' || f.ln || '|' || f.ln || '\s*,\s*' || f.fn, '|')
          into v_kids, v_teams, v_re
          from public.registrations g, lateral (select regexp_replace(trim(g.first_name), '([^[:alnum:][:space:]])', '\\\1', 'g') fn,
                                                       regexp_replace(trim(g.last_name), '([^[:alnum:][:space:]])', '\\\1', 'g') ln) f
          where lower(g.email) = v_email;
        v_re := '\m(' || v_re || ')(?![[:alpha:]])';
        if cardinality(v_kids) > 0 then
          select v_files || coalesce(jsonb_agg(distinct jsonb_build_object('bucket', 'proof-of-birth', 'name', g.proof_path)), '[]') into v_files
            from public.registrations g where g.id = any(v_kids) and coalesce(g.proof_path, '') <> '';
          v_list := v_list || jsonb_build_object('s', 'Birth documents to remove (step 4)', 'n', jsonb_array_length(v_files));
          select coalesce(jsonb_agg(jsonb_build_object('season', f.season_year, 'team', f.team_code, 'method', p.method, 'amount', p.amount, 'status', p.status,
              'date', coalesce(p.received_on, p.reported_at::date), 'stripe_payment', p.stripe_payment_intent_id)), '[]') into v_kept
            from public.fee_payments p join public.athlete_fees f on f.id = p.fee_id where f.registration_id = any(v_kids);
          v_list := v_list || jsonb_build_object('s', 'Payment records kept without a name', 'n', jsonb_array_length(v_kept));
          -- published results stay, without the athlete's name
          update public.results x set athlete_name = 'Athlete', registration_id = null
            where not coalesce(x.is_relay, false) and (x.registration_id = any(v_kids)
              or (x.registration_id is null and x.team_code = any(v_teams) and public.match_result_registration(x.meet_id, x.team_code, x.athlete_name) = any(v_kids)));
          get diagnostics n = row_count; v_list := v_list || jsonb_build_object('s', 'Results kept without the name', 'n', n);
          update public.results x set relay_runners = regexp_replace(x.relay_runners, v_re, 'Athlete', 'gi')
            where x.relay_runners ~* v_re and x.team_code = any(v_teams);
          get diagnostics n = row_count; v_list := v_list || jsonb_build_object('s', 'Relay results with the name taken out', 'n', n);
          update public.conference_records x set holder = regexp_replace(x.holder, v_re, 'Athlete', 'gi'), relay_names = regexp_replace(x.relay_names, v_re, 'Athlete', 'gi')
            where (x.holder ~* v_re or x.relay_names ~* v_re);
          get diagnostics n = row_count; v_list := v_list || jsonb_build_object('s', 'Records with the name taken out', 'n', n);
          update public.stage_lanes x set runners = array(select u from unnest(x.runners) u where u <> all(v_kids)) where x.runners && v_kids;
          update public.stage_scratches x set who = regexp_replace(x.who, v_re, 'Athlete', 'gi') where x.who ~* v_re;
          update public.transfer_clearances x set match_registration_id = null, match_dob = null, match_parent = null where x.match_registration_id = any(v_kids);
          update public.meet_volunteers x set athlete_name = null where x.registration_id = any(v_kids);
          delete from public.athlete_change_requests x where x.registration_id = any(v_kids);
          delete from public.late_registration_passes x where x.used_registration_id = any(v_kids);
          delete from public.reg_imports x where x.registration_id = any(v_kids);
          delete from public.vus_roster x using public.registrations g where g.id = any(v_kids) and x.dob = g.dob
            and public.name_key(x.first_name) = public.name_key(g.first_name) and public.name_key(x.last_name) = public.name_key(g.last_name);
          select count(distinct b.meet_id) into n from public.meet_backups b join public.entries e on e.meet_id = b.meet_id where e.registration_id = any(v_kids);
          v_list := v_list || jsonb_build_object('s', 'NOT CHANGED: meets whose saved backup files may still hold the name', 'n', n);
          delete from public.registrations g where g.id = any(v_kids);
          get diagnostics n = row_count; v_list := v_list || jsonb_build_object('s', 'Athlete registrations deleted, with their entries, fees and birth details', 'n', n);
          -- last, because the changes above are written to the meet log too
          update public.stage_log x set subject = regexp_replace(x.subject, v_re, 'Athlete', 'gi'), was = regexp_replace(x.was, v_re, 'Athlete', 'gi'), became = regexp_replace(x.became, v_re, 'Athlete', 'gi')
            where (x.subject ~* v_re or x.was ~* v_re or x.became ~* v_re);
          get diagnostics n = row_count; v_list := v_list || jsonb_build_object('s', 'Meet log lines with the name taken out', 'n', n);
        end if;
        delete from public.postseason_registrations where v_email in (lower(email), lower(parent_email));
        get diagnostics n = row_count; v_list := v_list || jsonb_build_object('s', 'Postseason registrations deleted', 'n', n);
        delete from public.vus_requests where lower(email) = v_email;
        get diagnostics n = row_count; v_list := v_list || jsonb_build_object('s', 'VUS requests deleted', 'n', n);
        delete from public.reg_imports where v_email in (lower(guardian_email), lower(claimed_email));
        get diagnostics n = row_count; v_list := v_list || jsonb_build_object('s', 'Imported roster lines deleted', 'n', n);
      else
        select count(*) into n from public.registrations g where lower(g.email) = v_email;
        v_list := v_list || jsonb_build_object('s', 'NOT CHANGED: athlete registrations stay with the league (not asked for)', 'n', n);
      end if;

      -- ------------------------------------------------ messages: the words stay, the person comes off them
      select v_files || coalesce(jsonb_agg(jsonb_build_object('bucket', 'team-messages', 'name', (a->>'path'))), '[]') into v_files
        from public.msg_messages x, jsonb_array_elements(x.attachments) a where x.sender_id = v_uid;
      update public.msg_messages set sender_id = p_request, sender_name = 'Deleted account', sender_label = null, attachments = '[]' where sender_id = v_uid;
      get diagnostics n = row_count; v_list := v_list || jsonb_build_object('s', 'Messages with the name and files taken off', 'n', n);
      update public.msg_reactions set user_id = p_request, name = 'Deleted account' where user_id = v_uid;
      update public.msg_poll_votes set user_id = p_request, name = 'Deleted account' where user_id = v_uid;
      update public.msg_polls set created_by = p_request where created_by = v_uid;
      update public.msg_reports set reporter_id = p_request, reporter_name = 'Deleted account' where reporter_id = v_uid;
      update public.msg_reports set resolved_by = null where resolved_by = v_uid;
      select coalesce(array_agg(d.channel_id), '{}') into v_chats from public.msg_dm d where v_email in (lower(d.coach_email), lower(d.parent_email));
      update public.msg_channels set name = 'Direct message', archived = true where id = any(v_chats);
      update public.msg_dm set coach_email = v_mail_off, coach_name = 'Deleted account' where lower(coach_email) = v_email;
      update public.msg_dm set parent_email = v_mail_off, parent_name = 'Deleted account', athlete_names = null, registration_id = null where lower(parent_email) = v_email;
      v_list := v_list || jsonb_build_object('s', 'Direct chats closed, name taken off', 'n', cardinality(v_chats));
      update public.team_photos set uploaded_by = p_request, uploader_name = null where uploaded_by = v_uid;
      get diagnostics n = row_count; v_list := v_list || jsonb_build_object('s', 'Team photos kept without the uploader''s name', 'n', n);

      -- ------------------------------------------------ settings, roles and sign-ups under their name
      delete from public.msg_push_subs where (user_id = v_uid or lower(email) = v_email);
      delete from public.msg_prefs where lower(email) = v_email;
      delete from public.msg_mutes where (user_id = v_uid or lower(email) = v_email);
      delete from public.msg_notify_state where lower(email) = v_email;
      delete from public.msg_reads where (user_id = v_uid or lower(email) = v_email);
      delete from public.msg_blocks where v_uid in (blocker_id, blocked_id);
      delete from public.msg_rules_accepted where user_id = v_uid;
      delete from public.msg_coach_access where lower(email) = v_email;
      delete from public.staging_helpers where lower(email) = v_email;
      delete from public.stage_code_tries where lower(email) = v_email;
      delete from public.stage_volunteers where lower(email) = v_email;
      get diagnostics n = row_count; v_list := v_list || jsonb_build_object('s', 'Staging volunteer sign-ups deleted', 'n', n);
      delete from public.meet_volunteers where lower(email) = v_email;
      get diagnostics n = row_count; v_list := v_list || jsonb_build_object('s', 'Meet volunteer sign-ups deleted', 'n', n);
      update public.stage_log set email = null, name = 'Deleted account' where lower(email) = v_email;
      update public.team_pages set contact_name = null, contact_email = null, contact_phone = null where lower(contact_email) = v_email;
      update public.store_orders set email = v_mail_off, buyer_name = 'Deleted account', phone = null, athlete_name = null, note = null where lower(email) = v_email;
      get diagnostics n = row_count; v_list := v_list || jsonb_build_object('s', 'Store orders kept without a name', 'n', n);
      update public.vus_posts set author_name = 'Deleted account' where lower(author_email) = v_email;
      delete from public.vus_admins where lower(email) = v_email;
      delete from public.vus_coaches where lower(email) = v_email;
      get diagnostics n = row_count; v_list := v_list || jsonb_build_object('s', 'VUS coach profile deleted', 'n', n);
      delete from public.coaches where lower(email) = v_email;
      get diagnostics n = row_count; v_list := v_list || jsonb_build_object('s', 'Coach, timer or admin profile deleted', 'n', n);

      -- their email wherever the app noted who did something (approved by, entered by, updated by, ...)
      for c in select k.relname as t, a.attname as col from pg_attribute a join pg_class k on k.oid = a.attrelid
          where k.relnamespace = 'public'::regnamespace and k.relkind = 'r' and a.attnum > 0 and not a.attisdropped and a.atttypid = 'text'::regtype
            and (a.attname ~ '_by$' or a.attname in ('by_email','author_email')) and k.relname <> 'account_deletion_requests' loop
        execute format('update public.%I set %I = ''Deleted account'' where lower(%I) = $1', c.t, c.col, c.col) using v_email;
      end loop;
      v_list := v_list || jsonb_build_object('s', 'Their email taken off "who did this" notes', 'n', null);

      select coalesce(jsonb_agg(distinct f), '[]') into v_files from jsonb_array_elements(v_files) f;
      v_list := v_list || jsonb_build_object('s', 'Stored files to remove in step 4', 'n', jsonb_array_length(v_files));
      update public.account_deletion_requests set status = 'finished', finished_at = now(), email = null, files = v_files, kept_payments = v_kept where id = r.id;
    end loop;
    -- the sign-in itself, with its sessions and linked Google or Apple identity
    delete from auth.users where id = v_uid;
    get diagnostics n = row_count; v_list := v_list || jsonb_build_object('s', 'Sign-in deleted', 'n', n);
    if p_confirm is null then raise exception 'preview only' using errcode = 'DRY00'; end if;
  exception when sqlstate 'DRY00' then
    v_list := jsonb_build_array(jsonb_build_object('s', 'PREVIEW for ' || v_email || ': nothing has been changed', 'n', null)) || v_list;
  end;
  if p_confirm is null then update public.account_deletion_requests set previewed_at = now() where id = p_request; end if;
  return query select x->>'s', (x->>'n')::bigint from jsonb_array_elements(v_list) with ordinality t(x, o) order by o;
end $$;

create or replace function public.cancel_account_deletion(p_request uuid) returns text
language plpgsql set search_path to 'public' as $$
declare v_user uuid;
begin
  if session_user not in ('postgres','supabase_admin') then raise exception 'Run this on the server.'; end if;
  update public.account_deletion_requests set status = 'cancelled' where id = p_request and status = 'open' returning user_id into v_user;
  if v_user is null then return 'No open request with that number.'; end if;
  update auth.users set banned_until = null where id = v_user;
  return 'Cancelled. They can sign in again; their alerts stay off until they turn them on.';
end $$;

revoke all on function public.account_deletion_check(uuid), public.account_deletion_start(uuid,boolean,boolean,boolean),
  public.finish_account_deletion(uuid,text), public.cancel_account_deletion(uuid) from public, anon, authenticated;
revoke all on function public.finish_account_deletion(uuid,text), public.cancel_account_deletion(uuid) from service_role;
grant execute on function public.account_deletion_check(uuid), public.account_deletion_start(uuid,boolean,boolean,boolean) to service_role;

notify pgrst, 'reload schema';
