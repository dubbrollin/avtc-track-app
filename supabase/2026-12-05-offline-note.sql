-- 2026-12-05: Offline saving on Meet Day Staging. A change typed without signal reaches the database (and the change log) later;
-- this adds a log line saying when it was typed. Additive: one function. Needs 2026-12-04-staging-volunteers.sql first.
begin;

create or replace function public.staging_offline_note(p_meet uuid, p_what text, p_at timestamptz) returns void
language plpgsql security definer set search_path to 'public' as $$
begin
  perform public.stage_guard_meet(p_meet);
  if not public.can_stage() and (select count(*) from public.stage_log where meet_id = p_meet and email = public.stage_me()
        and action = 'Entered offline' and at > now() - interval '1 hour') >= 300 then return; end if;   -- nobody can bury the log
  perform public.stage_log_add(p_meet, 'Entered offline', null, p_what, null,
    'typed on the phone ' || to_char(least(p_at, now()) at time zone 'America/Los_Angeles', 'Mon FMDD, FMHH12:MI:SS AM') || ' (phone clock); uploaded at the time on this line');
end $$;
revoke all on function public.staging_offline_note(uuid,text,timestamptz) from public, anon;
grant execute on function public.staging_offline_note(uuid,text,timestamptz) to authenticated;

notify pgrst, 'reload schema';
commit;
