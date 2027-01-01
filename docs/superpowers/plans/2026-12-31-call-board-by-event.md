# Call Board by event: plan

**Goal:** one box per event with its 1st, 2nd and 3rd call, in all three apps.
**Spec:** ../specs/2026-12-31-call-board-by-event-design.md
**Architecture:** `callboard.js` (new, same file in VYC and My Track Manager) turns events + calls into boxes: `CALLBOARD.build({events,schedule,calls}, STAGE) -> {track:[box],field:[box]}`, box = `{id,ev,title,calls:{1,2,3},extra:[{label,at}],yours,age,last}`. League Hub: `buildBoxes(events, calls)` in `src/lib/call-board.ts`.

Each task: failing test, code, all tests, commit.
- [x] 1. VYC `callboard.js` + `tests/call-board-events.test.mjs`
- [x] 2. VYC `supabase/2026-12-31-call-board-by-event.sql` (+ `tests/call-board-events.sql`, run on a scratch copy)
- [x] 3. VYC `callboard.html`, help text, service worker
- [x] 4. My Track Manager: same, `db/28-call-board-by-event.sql`, club's own rules
- [x] 5. League Hub: migration `20261231000110_call_board_by_event.sql`, page, route, EN/ES
- [ ] 6. Browser check, back up each database, database change, push, pages, live check

**Review focus (each has a test):** over 200 calls keep the early times; combined race shares one box, and a race split later shows both; a call for an event missing from the meet's list still shows; no event list at all; another division's athlete is not told "you are in this event"; text from the database is escaped.
