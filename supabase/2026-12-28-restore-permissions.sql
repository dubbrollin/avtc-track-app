-- Put the permissions back to what they were before the move to our own server.
-- The restore gave signed-out visitors (anon) and signed-in users (authenticated) rights that had been taken away:
-- server-only and signed-in-only functions, the private columns of meets and results, and some tables.
-- Checked against the record from before the move and the files here. Safe to run more than once.
begin;

revoke execute on function public._build_comp_blocks(integer,integer,integer,integer) from public, anon, authenticated;
revoke execute on function public.athlete_bests(uuid[]) from public, anon;
revoke execute on function public.build_comp_blocks(integer) from public, anon;
revoke execute on function public.fee_build_lines(uuid) from public, anon, authenticated;
revoke execute on function public.fee_line_guard(uuid) from public, anon, authenticated;
revoke execute on function public.fee_list_sync(text,integer) from public, anon, authenticated;
revoke execute on function public.fee_rebuild_family(text,integer,text) from public, anon, authenticated;
revoke execute on function public.fee_recalc(uuid) from public, anon, authenticated;
revoke execute on function public.lock_results(text,uuid,text) from public, anon;
revoke execute on function public.msg_can_delete_file(text) from public, anon;
revoke execute on function public.msg_can_manage(text) from public, anon;
revoke execute on function public.msg_can_post(uuid) from public, anon;
revoke execute on function public.msg_can_read(uuid) from public, anon;
revoke execute on function public.msg_coach_covers(coaches,text,text) from public, anon;
revoke execute on function public.msg_coach_covers_team(coaches) from public, anon;
revoke execute on function public.msg_delete(uuid) from public, anon;
revoke execute on function public.msg_enabled(text) from public, anon;
revoke execute on function public.msg_export(uuid) from public, anon;
revoke execute on function public.msg_file_channel(text) from public, anon;
revoke execute on function public.msg_has_team_admin(text) from public, anon;
revoke execute on function public.msg_is_muted(uuid,text) from public, anon, authenticated;
revoke execute on function public.msg_is_my_message(uuid) from public, anon;
revoke execute on function public.msg_mark_read(uuid) from public, anon;
revoke execute on function public.msg_me() from public, anon;
revoke execute on function public.msg_mute(uuid,integer) from public, anon;
revoke execute on function public.msg_my_channels(text) from public, anon;
revoke execute on function public.msg_my_teams() from public, anon;
revoke execute on function public.msg_notify_targets(uuid) from public, anon, authenticated;
revoke execute on function public.msg_parent_in(msg_channels,text) from public, anon, authenticated;
revoke execute on function public.msg_person(msg_channels,text) from public, anon, authenticated;
revoke execute on function public.msg_poll_close(uuid) from public, anon;
revoke execute on function public.msg_poll_create(uuid,text,jsonb,integer,boolean,boolean) from public, anon;
revoke execute on function public.msg_poll_vote(uuid,integer) from public, anon;
revoke execute on function public.msg_polls_in(uuid) from public, anon;
revoke execute on function public.msg_post(uuid,text,jsonb,uuid) from public, anon;
revoke execute on function public.msg_push_result(text,boolean) from public, anon, authenticated;
revoke execute on function public.msg_push_subscribe(text,text,text,text) from public, anon;
revoke execute on function public.msg_push_unsubscribe(text) from public, anon;
revoke execute on function public.msg_react(uuid,text) from public, anon;
revoke execute on function public.msg_role(uuid) from public, anon;
revoke execute on function public.msg_role_for(msg_channels,text) from public, anon, authenticated;
revoke execute on function public.msg_save_channel(uuid,text,text,text,text[],text[],text,boolean) from public, anon;
revoke execute on function public.msg_save_prefs(boolean,boolean,text,boolean,boolean) from public, anon;
revoke execute on function public.msg_seen(uuid) from public, anon;
revoke execute on function public.msg_set_coach_access(text,text,boolean) from public, anon;
revoke execute on function public.msg_set_enabled(text,boolean) from public, anon;
revoke execute on function public.msg_start_dm(uuid) from public, anon;
revoke execute on function public.msg_unmute(uuid) from public, anon;
revoke execute on function public.next_comp_number(text,integer) from public, anon, authenticated;
revoke execute on function public.reassign_comp_numbers(integer,integer,integer) from public, anon;
revoke execute on function public.results_athletes() from public, anon;
revoke execute on function public.submit_coach_profile(text,text,text,text,text,text,text,text,date,boolean,date,boolean,text[]) from public, anon;
revoke execute on function public.team_roster() from public, anon;
revoke execute on function public.unlock_results(uuid,text) from public, anon;
revoke execute on function public.vus_compute(uuid) from public, anon, authenticated;
-- added 2026-12-29 (delete my account, chat word filter); skipped if those files have not been run yet
do $$ declare f text; begin
  foreach f in array array['account_deletion_check(uuid)','account_deletion_start(uuid,boolean,boolean,boolean)','finish_account_deletion(uuid,text)','cancel_account_deletion(uuid)','msg_not_allowed(text)','msg_words_guard()','reg_proof_ai_guard()'] loop
    if to_regprocedure('public.'||f) is not null then execute 'revoke execute on function public.'||f||' from public, anon, authenticated'; end if;
  end loop;
  foreach f in array array['finish_account_deletion(uuid,text)','cancel_account_deletion(uuid)'] loop
    if to_regprocedure('public.'||f) is not null then execute 'revoke execute on function public.'||f||' from service_role'; end if;
  end loop;
  if to_regclass('public.account_deletion_requests') is not null then
    revoke all on public.account_deletion_requests from anon, authenticated;
  end if;
end $$;

-- visitors see only the public columns (not who created a meet or uploaded a result)
revoke select on public.meets, public.results from anon;
grant select (id, name, meet_date, location, entries_close, status, is_championship, season_year, is_invitational, team_codes, week_no, host_team_code, venue, is_practice) on public.meets to anon;
grant select (id, created_at, meet_id, registration_id, athlete_name, gender, division, event_code, event_name, is_relay, relay_runners, round, mark, mark_value, is_time, place, wind, team_code, heat, overall_place, raced_gender, raced_division, raced_place, raced_heat) on public.results to anon;

revoke select, insert, update, delete on public.msg_poll_votes from anon, authenticated;
revoke select, insert, update, delete on public.results_lockouts from anon;
revoke select, insert, update, delete on public.results_uploads from anon;
revoke update, delete on public.results_uploads from authenticated;
revoke insert, update, delete on public.season_best from anon, authenticated;

notify pgrst, 'reload schema';
commit;
