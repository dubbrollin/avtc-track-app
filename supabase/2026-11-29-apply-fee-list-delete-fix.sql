-- 2026-11-29 fix: "DELETE requires a WHERE clause" on Team Admin > Payments > "apply fee list".
-- The live database refuses a DELETE with no WHERE (safeupdate), the same error fixed for staging on 2026-11-26.
-- apply_fee_list cleared its temporary scratch table with a bare DELETE; it now says "where true". Nothing else changes.
begin;

-- Team admin: put the current list on the athletes. Adds a fee to anyone without one and re-works everyone who
-- hasn't paid anything yet. Returns how many athletes' totals changed (or were added).
create or replace function public.apply_fee_list(p_team text, p_season integer) returns integer
language plpgsql security definer set search_path to 'public' as $$
declare fam record; n integer := 0;
begin
  if not public.is_team_money_admin(p_team) then raise exception 'Only this team''s team admin (or a site admin) can do that.'; end if;
  create temp table if not exists _fee_before (id uuid primary key, amt numeric) on commit drop;
  delete from _fee_before where true;   -- (live database requires a WHERE on every DELETE)
  insert into _fee_before select id, amount_due from public.athlete_fees where team_code = p_team and season_year = p_season;
  perform public.ensure_athlete_fees(p_team, p_season);
  for fam in select distinct lower(g.email) as email from public.registrations g where g.team_code = p_team and g.season_year = p_season and public.fee_reg_counts(g) loop
    perform public.fee_rebuild_family(p_team, p_season, fam.email);
  end loop;
  select count(*) into n from public.athlete_fees a left join _fee_before b on b.id = a.id
   where a.team_code = p_team and a.season_year = p_season and (b.id is null or b.amt is distinct from a.amount_due);
  return n;
end $$;

commit;
