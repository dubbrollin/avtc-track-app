# Staging Calls Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:executing-plans (native, in this session). Steps use checkbox syntax.

**Goal:** Call buttons and automatic final calls from Meet Day Staging, shown on the Call Room.

**Architecture:** A `stage_calls` log written only through `staging_call()`; the server enforces that automatic calls never repeat. Next-event order is pure logic in `staging.js`. The Call Room polls the log.

**Tech Stack:** Static HTML + supabase-js, Postgres (self-hosted Supabase), Deno edge function, `node --test`.

**Spec:** docs/superpowers/specs/2026-12-02-staging-calls-design.md

## Global Constraints
- Button labels: `1st call`, `2nd call`, `Final call`.
- Seeding Ev 96 calls Ev 97 only.
- Offline saving (uncommitted in the main checkout) is not included.
- No live database or server change without Riley's yes.

## Review Focus
- Late arrival re-seeded on Ev 96 after Ev 97 was seeded: no Final call for Ev 98.
- Tapping the "2. Enter marks" tab (not "Done checking in"): no call.
- Division with nobody on the meet's teams: skipped, not called.
- Database change not applied yet: staging and Call Room keep working, buttons say calls are not set up.
- No signal: page says the call was not sent.

### Task 1: Running order
**Files:** Modify `staging.js`; Test `tests/stage-calls.test.mjs`
**Produces:** `STAGE.flightEvnos(ev, groups): number[]`; `STAGE.nextTrack(afterEvnos:number[], skip(t,g,evno)=>bool): {t,g,evno}|null` (scans after the earliest of `afterEvnos`, never returns one of them); `STAGE.nextFlight(ev, i:number, skip(groups)=>bool): number|null`.
- [ ] Tests: `nextTrack([96])` is 97; `([97])` is 98; `([96])` skipping 97 is 98; after the last Hurdles race is evno 26 (4x100); after the last 4x400 is null; combined `[96,98]` is 97; `nextFlight(LJ,0)` is 1; skip all later is null; `flightEvnos(HJ,HJ.flights[0])` is `[120]`.
- [ ] `node --test tests/` fails, implement, passes, commit.

### Task 2: Database and notifications
**Files:** Create `supabase/2026-12-03-stage-calls.sql`; Modify `supabase/functions/call-notify/index.ts`
**Produces:** table `stage_calls(id, meet_id, kind 'track'|'field', call_key, from_key, ev_nos int[], title, level 1..3, auto, event_code, is_relay, groups jsonb, by_email, at, alerted_at, parents, devices, failed)`, readable by `can_stage()`; `staging_call(p jsonb) returns jsonb` `{sent, id}` or `{sent:false}` when `auto` and either an auto call from `from_key` exists or `call_key` already has level 3; `stage_call_targets(p_call uuid)` (service role) returning `email, athletes, push`; unique index on `(meet_id, call_key, level) where alerted_at is not null`; function accepts `{stage_call_id}`, requires `can_stage`, claims by setting `alerted_at`.
- [ ] Implement (additive only, advisory lock per meet in `staging_call`), commit.

### Task 3: Staging buttons and automatic calls
**Files:** Modify `staging.html` (loadAll, indivBody, relayBody, wireBody, flightHtml, wireField), bump `staging.js?v=3`, `sw.js` cache version
**Produces:** `sendCall(info, level, auto, fromKey)` where `info = {kind, evnos, title, code, relay, groups}`.
- [ ] Call bar on the open race and flight; sent buttons show `✓ <label> <time>` and confirm before resending.
- [ ] After a successful seed with heats present: Final call for the race holding `nextTrack(...)`, skipping groups with no athletes or already in heats.
- [ ] `data-checkdone` on "Done checking in" only: Final call for `nextFlight(...)`, skipping flights with no athletes, marked done, or with attempts.
- [ ] Commit.

### Task 4: Call Room
**Files:** Modify `calls.html`
- [ ] Poll `stage_calls` every 5 s; new calls under 3 minutes old get pop-up (stacked, own container), one chime, one spoken sentence; "Calls from Staging" card on Live Calls, even with an empty schedule; silent if the table is missing.
- [ ] Commit.

### Task 5: Browser check
- [ ] Scratchpad harness with a fake supabase client implementing `staging_call` per Task 2; walk through every Review Focus line and screenshot.

### Task 6: Docs, review, release
- [ ] How-To section, STAGING-README; `server-move/stage-calls-db.ps1` (backup, apply, copy function).
- [ ] Fresh reviewer on the whole branch. Ask Riley before running the live change; then push, deploy pages, check live.

### Task 7: My Track Manager and My League Hub
- [ ] Same behavior, blank of VYC names; Call Room comes with it.
