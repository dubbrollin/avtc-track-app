-- 2026-12-07: Volunteer sign-in: take the meet's lock BEFORE counting wrong codes, so many guesses sent at the same moment
-- cannot all pass the count. Replaces one function; its permissions stay as they are. Needs 2026-12-04-staging-volunteers.sql.
begin;

create or replace function public.staging_join(p_meet uuid, p_code text, p_name text, p_area text) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare me text := public.stage_me(); mine int; why text; k public.stage_codes; today date := public.stage_today(); nm text := left(trim(coalesce(p_name,'')),60);
begin
  if me = '' then return jsonb_build_object('ok', false, 'why', 'Please sign in first.'); end if;
  if length(nm) < 3 then return jsonb_build_object('ok', false, 'why', 'Type your first and last name.'); end if;
  if not public.stage_area_ok(p_area) then return jsonb_build_object('ok', false, 'why', 'Pick what you are helping with.'); end if;
  if not public.stage_meet_open(p_meet) then return jsonb_build_object('ok', false, 'why', 'Volunteer sign-in opens on the day of the meet.'); end if;
  perform pg_advisory_xact_lock(hashtext('stage_seat:' || p_meet::text));     -- one sign-in at a time per meet: guesses sent together can't slip past the limit
  select count(*) into mine from public.stage_code_tries where meet_id = p_meet and email = me and at > now() - interval '1 hour';
  -- once a meet has a flood of wrong codes, anyone who has already missed once waits; a first try with the right code still gets in
  if mine >= 8 or (mine >= 1 and (select count(*) from public.stage_code_tries where meet_id = p_meet and at > now() - interval '1 hour') >= 150) then
    return jsonb_build_object('ok', false, 'why', 'Too many wrong codes. Wait an hour, or ask the meet staff.');
  end if;
  if exists (select 1 from public.stage_volunteers where meet_id = p_meet and email = me and day = today and blocked) then
    return jsonb_build_object('ok', false, 'why', 'The meet staff removed this sign-in. Ask at the clerking table.');
  end if;
  select * into k from public.stage_codes where meet_id = p_meet and day = today and code = regexp_replace(coalesce(p_code,''), '\D', '', 'g');
  if k.code is null then
    insert into public.stage_code_tries (email, meet_id) values (me, p_meet);
    return jsonb_build_object('ok', false, 'why', 'That code doesn''t match this meet today. Ask for your team''s code.');
  end if;
  why := public.stage_seat_refusal(p_meet, p_area); if why is not null then return jsonb_build_object('ok', false, 'why', why); end if;
  insert into public.stage_volunteers (meet_id, email, day, team_code, code, name, area) values (p_meet, me, today, k.team_code, k.code, nm, p_area)
  on conflict (meet_id, email) do update set day = excluded.day, team_code = excluded.team_code, code = excluded.code, name = excluded.name, area = excluded.area, blocked = false, last_seen = now(), joined_at = now();
  perform public.stage_log_add(p_meet, 'Signed in as volunteer', null, nm, null, 'team code ' || k.team_code || ', helping with ' || p_area);
  return jsonb_build_object('ok', true, 'team_code', k.team_code);
end $$;

notify pgrst, 'reload schema';
commit;
