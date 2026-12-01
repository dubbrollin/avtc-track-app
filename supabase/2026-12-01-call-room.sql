-- 2026-12-01: Call Room (call schemes + Live Calls countdown for meet day).
-- Additive only: four new tables, nothing existing is altered. Run once with supabase\run-sql.ps1.
-- Who can use it: the same people who can upload results (public.can_upload_results(): site admins, team admins, timers).
begin;

-- A call scheme = the set of calls for an event and how many minutes before the start each goes out.
create table if not exists public.call_schemes (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  calls jsonb not null,                       -- [{"label":"1st Call","minutes":60}, ...] largest minutes first
  builtin boolean not null default false,
  created_at timestamptz not null default now()
);

insert into public.call_schemes (name, calls, builtin) values
  ('60 / 45 / 15 / 5 min', '[{"label":"1st Call","minutes":60},{"label":"2nd Call","minutes":45},{"label":"Report Time","minutes":15},{"label":"Leave Clerking","minutes":5}]', true),
  ('30 / 20 / 15 / 5 min', '[{"label":"First Call","minutes":30},{"label":"Second Call","minutes":20},{"label":"Report Time","minutes":15},{"label":"Leave Clerking","minutes":5}]', true)
on conflict (name) do nothing;

-- One row per event on a meet's schedule.
create table if not exists public.meet_schedule (
  id uuid primary key default gen_random_uuid(),
  meet_id uuid not null references public.meets(id) on delete cascade,
  ev_no text,                                 -- event number from the program (optional)
  name text not null,                         -- e.g. "Girls 100m Bantam"
  start_at timestamptz,                       -- null = no start time yet, so no calls
  scheme_id uuid references public.call_schemes(id) on delete set null,
  clerk text,
  sort int not null default 0,
  updated_at timestamptz not null default now(),
  updated_by text
);
create index if not exists meet_schedule_meet on public.meet_schedule(meet_id, start_at);

-- A call that was made (or skipped).
create table if not exists public.meet_call_marks (
  id uuid primary key default gen_random_uuid(),
  meet_id uuid not null references public.meets(id) on delete cascade,
  schedule_id uuid not null references public.meet_schedule(id) on delete cascade,
  call_idx int not null,
  state text not null check (state in ('made','skipped')),
  at timestamptz not null default now(),
  by_email text,
  unique (schedule_id, call_idx)
);

-- Pause (weather): paused_at is set while the meet is held; resume shifts the remaining start times.
create table if not exists public.meet_clock (
  meet_id uuid primary key references public.meets(id) on delete cascade,
  paused_at timestamptz,
  updated_by text,
  updated_at timestamptz not null default now()
);

do $$ declare t text; begin
  foreach t in array array['call_schemes','meet_schedule','meet_call_marks','meet_clock'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists "stagers all" on public.%I', t);
    execute format('create policy "stagers all" on public.%I for all to authenticated using (public.can_upload_results()) with check (public.can_upload_results())', t);
  end loop;
end $$;

commit;
