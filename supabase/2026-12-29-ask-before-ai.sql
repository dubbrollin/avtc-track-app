-- ============================================================================
-- Ask the family before the AI check reads a birth document (2026-12-29)
-- Run as supabase_admin. Safe to run more than once.
-- ============================================================================
-- registrations.proof_ai_ok: true = the family said yes, false = they said no (or were never asked), null = registered before
-- we asked. check-dob sends nothing to the AI company when it is false. Nobody can turn a no into a yes afterwards.
begin;
alter table public.registrations add column if not exists proof_ai_ok boolean;
comment on column public.registrations.proof_ai_ok is 'May the AI check read the proof of birth? true = yes, false = no, null = registered before we asked.';

create or replace function public.reg_proof_ai_guard() returns trigger
language plpgsql set search_path to 'public' as $$
declare
  claims text := coalesce(current_setting('request.jwt.claims', true), '');
  me text := lower(coalesce(auth.jwt()->>'email', ''));
begin
  -- the server (service key) and the SQL editor
  if claims = '' or coalesce(claims::jsonb->>'role', '') = 'service_role' then return new; end if;

  if tg_op = 'INSERT' then
    if coalesce(trim(new.proof_path), '') = '' then new.proof_ai_ok := null; return new; end if;   -- nothing to read
    if me <> '' and lower(trim(coalesce(new.email, ''))) <> me then   -- signed in, and not their own family
      if public.is_coach() or public.is_site_admin() then new.proof_ai_ok := false; end if;   -- staff can't agree for a family
    end if;
    new.proof_ai_ok := coalesce(new.proof_ai_ok, false);   -- no answer (an old copy of the form) is not a yes
  else
    if new.proof_ai_ok is distinct from old.proof_ai_ok and new.proof_ai_ok is distinct from false then
      raise exception 'Only the family can agree to the AI check, when they send in the registration.';
    end if;
    if new.proof_path is distinct from old.proof_path then
      new.proof_ai_ok := case when coalesce(trim(new.proof_path), '') = '' then null else false end;   -- the yes was for the first document
    end if;
    if new.proof_ai_ok is not distinct from old.proof_ai_ok and new.proof_path is not distinct from old.proof_path then return new; end if;
  end if;

  if new.proof_ai_ok = false then
    new.dob_check_status := 'pending';
    new.dob_check_note := 'The family did not agree to the AI check, so this document was not sent to it. Please compare it with the form by eye.';
  end if;
  return new;
end $$;
drop trigger if exists reg_y_proof_ai_trg on public.registrations;   -- after the triggers that clear proof_path for returning athletes
create trigger reg_y_proof_ai_trg before insert or update of proof_ai_ok, proof_path on public.registrations
  for each row execute function public.reg_proof_ai_guard();

revoke all on function public.reg_proof_ai_guard() from public, anon, authenticated;

notify pgrst, 'reload schema';
commit;
