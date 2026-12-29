-- ============================================================================
-- Team Messenger: keep the worst words out of team chat and photo captions (2026-12-29; Apple asks for a filter on posts)
-- Run this AFTER 2026-12-28-chat-rules.sql. Safe to run more than once.
-- ============================================================================
-- A modest list: swear words, slurs, sexual words and telling someone to hurt themselves. Whole words only, so names and
-- ordinary words that contain them are fine. Common stand-ins (sh1t, f*ck, $ for s) are caught too.
-- It runs in the database, so no page or app can skip it. Report and block still cover everything else.
create or replace function public.msg_not_allowed(p_text text) returns boolean
language sql immutable set search_path to 'public' as $$
  select translate(lower(coalesce(p_text, '')), '013457@$', 'oieastas') ~
    ('\m((mother|bull|dumb|bat|horse)?(f+[u*]+c+k+|sh+[i*]+t+)(s|y|ed|er|ers|in|ing|ty|head|heads|face|hole)?|wtf|stfu|gtfo|b[i*]+t+ch(es|y|ing)?|c[u*]nts?|'
     || 'a+[s*]+holes?|dickheads?|jackoff|jerkoff|cocksuckers?|blow ?jobs?|puss(y|ies)|tits|porno?|nudes|sluts?|whores?|thots?|'
     || 'n[i*]gg(a|as|az|er|ers|uh)|fagg?ots?|retards?|retarded|wetbacks?|beaners?|kikes?|gooks?|trann(y|ies)|'
     || 'kys|kill (yourself|yourselves|urself|ur self)|go die)\M')
$$;

create or replace function public.msg_words_guard() returns trigger
language plpgsql security definer set search_path to 'public' as $$
declare v_text text;
begin
  -- a message with its file names, a poll's question and answers, or a team photo's caption
  if tg_table_name = 'msg_messages' then
    v_text := new.body || ' ' || coalesce((select string_agg(a->>'name', ' ') from jsonb_array_elements(new.attachments) a), '');
  elsif tg_table_name = 'team_photos' then
    v_text := new.caption;
  else
    v_text := new.question || ' ' || coalesce((select string_agg(o #>> '{}', ' ') from jsonb_array_elements(new.options) o), '');
  end if;
  if public.msg_not_allowed(v_text) then
    raise exception 'That has a word that isn''t allowed here. Please change it and send it again.';
  end if;
  return new;
end $$;
drop trigger if exists msg_words_guard on public.msg_messages;
create trigger msg_words_guard before insert or update of body on public.msg_messages
  for each row execute function public.msg_words_guard();
drop trigger if exists msg_words_guard on public.msg_polls;
create trigger msg_words_guard before insert or update of question, options on public.msg_polls
  for each row execute function public.msg_words_guard();
drop trigger if exists msg_words_guard on public.team_photos;
create trigger msg_words_guard before insert or update of caption on public.team_photos
  for each row execute function public.msg_words_guard();

revoke all on function public.msg_not_allowed(text), public.msg_words_guard() from public, anon, authenticated;

notify pgrst, 'reload schema';
