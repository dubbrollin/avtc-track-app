-- ============================================================================
-- Team Messenger — report a message, block a person (2026-12-27; Google Play asks for both)
--   * REPORT — anyone in a chat can report someone else's message. Team admins and site admins see the open
--     reports for their team, and either remove the message or dismiss the report.
--   * BLOCK  — hides that person's messages and polls from the blocker only, and stops alerts from them.
--     The blocker can unblock at any time. Admin exports still hold everything.
-- Run this AFTER 2026-10-31-messenger-phase4.sql. Safe to run more than once.
-- ============================================================================

-- ---------- 1. tables (the app reads and writes them only through the functions below) ----------
create table if not exists public.msg_reports (
  id uuid primary key default gen_random_uuid(),
  message_id uuid not null references public.msg_messages(id) on delete cascade,
  channel_id uuid not null references public.msg_channels(id) on delete cascade,
  reporter_id uuid not null, reporter_name text not null, reason text not null default '',
  body text not null default '', attachments jsonb not null default '[]',   -- what was said, kept even if the sender removes it
  created_at timestamptz not null default now(),
  resolved_at timestamptz, resolved_by uuid, removed boolean,
  unique (message_id, reporter_id));
alter table public.msg_reports enable row level security;   -- no policies: functions only
revoke all on table public.msg_reports from public, anon, authenticated;

create table if not exists public.msg_blocks (
  blocker_id uuid not null, blocked_id uuid not null,
  blocker_email text not null, blocked_name text not null default '',
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id));
alter table public.msg_blocks enable row level security;    -- no policies: functions only
revoke all on table public.msg_blocks from public, anon, authenticated;

create or replace function public.msg_blocked(p_sender uuid) returns boolean
language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.msg_blocks b where b.blocker_id = auth.uid() and b.blocked_id = p_sender)
$$;
revoke all on function public.msg_blocked(uuid) from public, anon;
grant execute on function public.msg_blocked(uuid) to authenticated;

-- ---------- 2. a blocked person's messages are not shown to the blocker (also covers live updates) ----------
drop policy if exists "msg messages read" on public.msg_messages;
create policy "msg messages read" on public.msg_messages for select to authenticated
  using (public.msg_can_read(channel_id) and not public.msg_blocked(sender_id));

-- ---------- 3. report ----------
create or replace function public.msg_report(p_message uuid, p_reason text default '') returns void
language plpgsql security definer set search_path to 'public' as $$
declare m public.msg_messages; ch public.msg_channels; nm text;
begin
  if auth.uid() is null then raise exception 'Please sign in.'; end if;
  select * into m from public.msg_messages where id = p_message and deleted_at is null;
  if m.id is null or not public.msg_can_read(m.channel_id) then raise exception 'Message not found.'; end if;
  if m.sender_id = auth.uid() then raise exception 'You can''t report your own message.'; end if;
  select * into ch from public.msg_channels where id = m.channel_id;
  select p.name into nm from public.msg_person(ch, public.msg_me()) p;
  insert into public.msg_reports (message_id, channel_id, reporter_id, reporter_name, reason, body, attachments)
  values (m.id, m.channel_id, auth.uid(), coalesce(nm, 'Someone'), left(trim(coalesce(p_reason,'')), 500), m.body, m.attachments)
  on conflict (message_id, reporter_id) do update set reason = excluded.reason, created_at = now(), resolved_at = null, resolved_by = null, removed = null;
end $$;
revoke all on function public.msg_report(uuid, text) from public, anon;
grant execute on function public.msg_report(uuid, text) to authenticated;

create or replace function public.msg_reports_open(p_team text)
returns table(id uuid, message_id uuid, channel_id uuid, channel_name text, sender_name text, body text, attachments jsonb, reporter_name text, reason text, created_at timestamptz)
language plpgsql stable security definer set search_path to 'public' as $$
#variable_conflict use_column
begin
  if not coalesce(public.msg_can_manage(p_team), false) then raise exception 'Only a team admin can see reports.'; end if;
  return query
  select r.id, r.message_id, r.channel_id, case when ch.audience = 'direct' then 'Direct message' else ch.name end,
    m.sender_name, r.body, r.attachments, r.reporter_name, r.reason, r.created_at
  from public.msg_reports r
  join public.msg_channels ch on ch.id = r.channel_id
  join public.msg_messages m on m.id = r.message_id
  where ch.team_code = p_team and r.resolved_at is null
  order by r.created_at;
end $$;
revoke all on function public.msg_reports_open(text) from public, anon;
grant execute on function public.msg_reports_open(text) to authenticated;

-- p_remove: take the message down (and close every report about it); otherwise dismiss this one report
create or replace function public.msg_report_resolve(p_report uuid, p_remove boolean) returns void
language plpgsql security definer set search_path to 'public' as $$
declare r public.msg_reports; t text;
begin
  select * into r from public.msg_reports where id = p_report;
  if r.id is null then raise exception 'Report not found.'; end if;
  select team_code into t from public.msg_channels where id = r.channel_id;
  if not coalesce(public.msg_can_manage(t), false) then raise exception 'Only a team admin can act on reports.'; end if;
  if p_remove then perform public.msg_delete(r.message_id); end if;
  update public.msg_reports set resolved_at = now(), resolved_by = auth.uid(), removed = p_remove
   where resolved_at is null and (id = p_report or (p_remove and message_id = r.message_id));
end $$;
revoke all on function public.msg_report_resolve(uuid, boolean) from public, anon;
grant execute on function public.msg_report_resolve(uuid, boolean) to authenticated;

-- ---------- 4. block / unblock ----------
create or replace function public.msg_block(p_message uuid) returns void
language plpgsql security definer set search_path to 'public' as $$
declare m public.msg_messages;
begin
  if auth.uid() is null then raise exception 'Please sign in.'; end if;
  select * into m from public.msg_messages where id = p_message;
  if m.id is null or not public.msg_can_read(m.channel_id) then raise exception 'Message not found.'; end if;
  if m.sender_id = auth.uid() then raise exception 'You can''t block yourself.'; end if;
  insert into public.msg_blocks (blocker_id, blocked_id, blocker_email, blocked_name)
  values (auth.uid(), m.sender_id, public.msg_me(), m.sender_name)
  on conflict (blocker_id, blocked_id) do nothing;
end $$;
revoke all on function public.msg_block(uuid) from public, anon;
grant execute on function public.msg_block(uuid) to authenticated;

create or replace function public.msg_unblock(p_user uuid) returns void
language sql security definer set search_path to 'public' as $$
  delete from public.msg_blocks where blocker_id = auth.uid() and blocked_id = p_user
$$;
revoke all on function public.msg_unblock(uuid) from public, anon;
grant execute on function public.msg_unblock(uuid) to authenticated;

create or replace function public.msg_my_blocks() returns table(user_id uuid, name text, created_at timestamptz)
language sql stable security definer set search_path to 'public' as $$
  select b.blocked_id, b.blocked_name, b.created_at from public.msg_blocks b where b.blocker_id = auth.uid() order by b.created_at desc
$$;
revoke all on function public.msg_my_blocks() from public, anon;
grant execute on function public.msg_my_blocks() to authenticated;

-- ---------- 5. the functions that read messages for people skip blocked senders too ----------
-- Patch the live function text in place so nothing else in them changes.
do $$
declare
  f record; def text; n text;
begin
  for f in select * from (values
      -- chat list: unread count
      ('msg_my_channels', 'm.sender_id <> auth.uid()', 'm.sender_id <> auth.uid() and not public.msg_blocked(m.sender_id)'),
      -- chat list: latest message preview
      ('msg_my_channels', 'where m.channel_id = ch.id and m.deleted_at is null order by', 'where m.channel_id = ch.id and m.deleted_at is null and not public.msg_blocked(m.sender_id) order by'),
      -- polls
      ('msg_polls_in', 'm.deleted_at is null', 'm.deleted_at is null and not public.msg_blocked(m.sender_id)'),
      -- alerts: nobody is alerted about someone they blocked
      ('msg_notify_targets', 'and not public.msg_is_muted(ch.id, cand.e)',
         'and not public.msg_is_muted(ch.id, cand.e) and not exists (select 1 from public.msg_blocks b where b.blocker_email = cand.e and b.blocked_id = m.sender_id)')
    ) v(fn, find, put)
  loop
    select pg_get_functiondef(p.oid) into def from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = f.fn;
    if def is null then raise exception 'Function % is missing.', f.fn; end if;
    if position(f.put in def) > 0 then continue; end if;   -- already done
    n := replace(def, f.find, f.put);
    if n = def then raise exception 'Could not update %: expected text not found.', f.fn; end if;
    execute n;
  end loop;
end $$;

notify pgrst, 'reload schema';
