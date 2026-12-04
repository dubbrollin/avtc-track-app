-- 2026-12-09: Meet Day Staging timed out on a one-team meet (found testing the practice meet, Dec 3): the database picked a plan
-- that re-ran the "may see locked results" check for every athlete x every result. Ask it once, and index results by athlete.
begin;
create index if not exists results_registration_idx on public.results (registration_id);
do $do$
declare d text := pg_get_functiondef('public.staging_board(uuid)'::regprocedure); n text;
begin
  if position('(select public.sees_locked_results()) or' in d) > 0 then return; end if;
  n := replace(d, 'public.sees_locked_results() or', '(select public.sees_locked_results()) or');
  if n = d then raise exception 'staging_board does not look as expected; nothing changed'; end if;
  execute n;
end $do$;
notify pgrst, 'reload schema';
commit;
