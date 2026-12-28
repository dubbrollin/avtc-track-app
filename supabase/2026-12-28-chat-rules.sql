-- ============================================================================
-- Team Messenger: agree to the chat rules before posting (2026-12-28; Google Play asks for this)
-- Each person agrees once. The database refuses a message or poll from anyone who has not.
-- Run this AFTER 2026-12-27-messenger-safety.sql. Safe to run more than once.
-- ============================================================================
create table if not exists public.msg_rules_accepted (
  user_id uuid primary key,
  accepted_at timestamptz not null default now());
alter table public.msg_rules_accepted enable row level security;   -- no policies: functions only
revoke all on table public.msg_rules_accepted from public, anon, authenticated;

create or replace function public.msg_rules_ok() returns boolean
language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.msg_rules_accepted a where a.user_id = auth.uid())
$$;
revoke all on function public.msg_rules_ok() from public, anon;
grant execute on function public.msg_rules_ok() to authenticated;

create or replace function public.msg_accept_rules() returns void
language plpgsql security definer set search_path to 'public' as $$
begin
  if auth.uid() is null then raise exception 'Please sign in.'; end if;
  insert into public.msg_rules_accepted (user_id) values (auth.uid()) on conflict do nothing;
end $$;
revoke all on function public.msg_accept_rules() from public, anon;
grant execute on function public.msg_accept_rules() to authenticated;

-- every way of posting ends in a new row here (a poll is a message too)
create or replace function public.msg_rules_required() returns trigger
language plpgsql security definer set search_path to 'public' as $$
begin
  if new.sender_id = auth.uid() and not public.msg_rules_ok() then
    raise exception 'Please agree to the chat rules first.';
  end if;
  return new;
end $$;
revoke all on function public.msg_rules_required() from public, anon, authenticated;
drop trigger if exists msg_rules_required on public.msg_messages;
create trigger msg_rules_required before insert on public.msg_messages
  for each row execute function public.msg_rules_required();

notify pgrst, 'reload schema';
