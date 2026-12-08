-- Stop the same athlete being registered twice (same name and birth date, same season and sport).
-- A second copy was also getting the sibling discount, because it looked like a second child in the family.
-- Rejected registrations don't count, so a family can register again after a rejection.
create or replace function public.reg_duplicate_guard() returns trigger
language plpgsql security definer set search_path to 'public' as $$
declare k text;
begin
  k := regexp_replace(lower(coalesce(new.first_name,'')), '[[:space:][:punct:]]', '', 'g') || '|' || regexp_replace(lower(coalesce(new.last_name,'')), '[[:space:][:punct:]]', '', 'g');
  perform pg_advisory_xact_lock(hashtextextended(k || new.dob::text, 0));   -- two taps at once
  if exists (select 1 from public.registrations r
   where r.dob = new.dob and r.season_year = new.season_year and r.sport = new.sport and r.status <> 'rejected'
     and regexp_replace(lower(coalesce(r.first_name,'')), '[[:space:][:punct:]]', '', 'g') || '|' || regexp_replace(lower(coalesce(r.last_name,'')), '[[:space:][:punct:]]', '', 'g') = k) then
    raise exception '% % is already registered for % %. You don''t need to register again - sign in to the Parent Dashboard to see or pay for that registration. If this is a different athlete, or something needs to change, contact your team admin.',
      new.first_name, new.last_name, new.sport, new.season_year;
  end if;
  return new;
end $$;
revoke all on function public.reg_duplicate_guard() from public;
drop trigger if exists reg_0_duplicate_guard on public.registrations;
create trigger reg_0_duplicate_guard before insert on public.registrations for each row execute function public.reg_duplicate_guard();
