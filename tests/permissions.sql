-- Server-only things stay closed, visitors see only public columns, and the app keeps what it needs.
-- Run on a throwaway copy of the live schema. Changes nothing.
\set QUIET on
\set ON_ERROR_STOP on
begin;
do $$
declare f record; bad text := '';
begin
  for f in select p.oid, p.proname from pg_proc p where p.pronamespace='public'::regnamespace and p.proname in
    ('fee_build_lines','fee_list_sync','fee_rebuild_family','fee_recalc','vus_compute','msg_notify_targets','msg_person','msg_push_result',
     'account_deletion_check','account_deletion_start','finish_account_deletion','cancel_account_deletion','msg_not_allowed','msg_words_guard','reg_proof_ai_guard') loop
    if has_function_privilege('anon', f.oid, 'execute') or has_function_privilege('authenticated', f.oid, 'execute') then bad := bad||' '||f.proname; end if;
    if f.proname in ('msg_notify_targets','msg_push_result') and not has_function_privilege('service_role', f.oid, 'execute') then raise exception 'FAIL: the server lost %', f.proname; end if;
  end loop;
  for f in select p.oid, p.proname from pg_proc p where p.pronamespace='public'::regnamespace and p.proname in
    ('msg_post','team_roster','results_athletes','lock_results','build_comp_blocks','msg_export') loop
    if has_function_privilege('anon', f.oid, 'execute') then bad := bad||' anon:'||f.proname; end if;
    if not has_function_privilege('authenticated', f.oid, 'execute') then raise exception 'FAIL: signed-in users lost %', f.proname; end if;
  end loop;
  if has_table_privilege('authenticated','public.account_deletion_requests','select') or has_table_privilege('anon','public.account_deletion_requests','select') then bad := bad||' table:account_deletion_requests'; end if;
  if has_column_privilege('anon','public.results','entered_by','select') then bad := bad||' results.entered_by'; end if;
  if has_column_privilege('anon','public.results','source','select') then bad := bad||' results.source'; end if;
  if has_column_privilege('anon','public.meets','created_by','select') then bad := bad||' meets.created_by'; end if;
  if has_table_privilege('anon','public.results_uploads','select') then bad := bad||' table:results_uploads'; end if;
  if not has_column_privilege('anon','public.meets','is_practice','select') then raise exception 'FAIL: visitors lost the practice-meet filter'; end if;
  if not has_column_privilege('anon','public.results','mark','select') or not has_column_privilege('anon','public.meets','venue','select')
     or not has_table_privilege('anon','public.season_best','select') then raise exception 'FAIL: visitors lost the public results'; end if;
  if bad <> '' then raise exception 'FAIL: open that should be closed:%', bad; end if;
  raise info 'ok - closed things are closed, the app keeps its own';
end $$;
rollback;
\echo ALL PASSED
