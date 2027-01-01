# Meet Day Staging (`staging.html`)

For meets where teams don't enter ahead of time. Athletes are entered **at the meet**: the staging area ticks who is there at final call, the app seeds them by this season's best time, and each heat goes to the Meet Manager laptop.

Open it at **vycregistration.avyouthathletics.org/staging.html** (also linked from the Timer page). It works on a phone, tablet or laptop.

## Who can use it
- Site admins, team admins and approved timers.
- **Volunteers** (see *Volunteers, team codes and the change log* below): their own account plus their team's code for today.
- **Data entry people**: the data entry person at staging and at each field event. A site admin adds them on the page's *Data entry* tab, using their email. They sign in with that email (password or Google). They can use this page and nothing else. They get no rosters, athlete records or coach tools.

## Before the first meet: Meet Manager setup (once per meet database)
Meet Manager's import file carries entries and seed times but **not lanes**. Meet Manager assigns lanes when you seed. Set it up once so its lanes match the VYC chart the app shows (Playing Rules XI):

1. **Set-up › Seeding Preferences › Lane Preferences › Standard Lane Preferences** (used by the 100 and the hurdles):
   - 6 lanes: `4 3 5 2 6 1`
   - 8 lanes: `4 5 3 6 2 7 1 8`
   - 9 lanes: `5 6 4 7 3 8 2 9 1`
2. 200, 400, 4x100 and 4x400 use a different chart. Set those events to **Custom lanes**:
   - 6 lanes: `3 4 2 5 6 1`
   - 8 lanes: `3 4 5 2 6 1 7 8`
   - 9 lanes: `4 5 6 3 7 2 8 1 9`
3. **Randomization rule: A (No randomization)** for timed finals. If you skip this, Meet Manager shuffles lanes within groups and they won't match.
4. **Heat order: Fast to Slow** (the fastest heat runs first).
5. 800 and longer use **Waterfall start**.

## On meet day
1. Open the meet. The first time, the app asks **how many lanes the track has** (6, 8 or 9). You can change it at the top.
2. **Track staging.** Events are listed in the order they run (rule IV.C.1.b). Open a division. You'll see every certified athlete on that meet's teams with their competition number, **this season's best** (no-time athletes at the bottom) and how many events they're already in.
   - Tick each athlete who is in the staging area at final call, then **Seed heats**.
   - Seeding is fastest heat first, filled first, and laned by the VYC chart. 800 and longer get waterfall positions, with a maximum of 18 per 800 heat (rule VI.A).
   - **Send to Meet Manager** on each heat as it's ready. Use **Mark run** once it has gone.
   - **Late arrival:** tick them and Seed again. They go into an empty lane of a heat that's been sent but not run. If there's no room, they go into the next heat.
   - **Mixed races** (800s and up, relays): *Combine divisions into one race*. Each athlete is still entered in their own division's event.
   - **Relays:** add each team's relay with all 4 runners (required). The A relay gets the team's best relay time this season and B the second best. A C relay, or any relay without a time, can have a time typed in or run as NT.
   - **Event limits (rule IV.C.1) are enforced and can't be overridden.** Sub-Gremlin and Gremlin get any 3 events. Bantam through Youth get 3 individual events + 1 relay, or 2 + 2. 15-18 get any 4. An athlete at the limit can't be ticked into another event, and the database refuses it too.
3. **Field events.** The data entry person at each field event opens their event. Flights are listed in the rulebook order (IV.C.1.a), with the one that's up now and the one that's next. Each flight has two steps:
   - **1. Check in.** A plain checklist: tick every athlete who is there (40 kids is fine). Nothing pops up.
   - **2. Enter marks.** Lists **only the athletes you checked in**, numbered, each with their own attempt boxes. Go down the list; marks save as they're typed. A late athlete: go back to *Check in*, tick them, and they're added to the list.
   - Long jump: 4 attempts (Gremlin and Sub-Gremlin 3). Shot put: 4. Javelin: 3. Type feet-inches like `12-04.25` (or `12 4.25`), `F` for a foul, `P` for a pass.
   - High jump: one column per bar height (starting heights per rule V.B.1, up 2"); add the next height above the list. Type `O`, `XO`, `XXO`, `XXX` or `P` at each height. The app flags an athlete out after 3 misses in a row.
   - **Flight done** moves to the next division. **Print sheet** prints the flight.
4. **Meet Manager table** (on the laptop): shows how many athletes and relays are waiting, and checks every 15 seconds.
   - **Download new heats** gives a file of only what Meet Manager doesn't have yet.
   - In Meet Manager: **File › Import › Semi-Colon Delimited Rosters/Entries**, pick the file, answer **No** to "Only update seed times?", then seed that event.
   - A late arrival added to a heat that's already seeded: place them in the lane the heat sheet shows, using **Adjust (F8)**.
   - The red list shows anyone taken out after Meet Manager already had them. Scratch them there, then click Done.
   - Field marks are listed in Meet Manager's format, ready to type on the Run screen.

## Field marks into Meet Manager automatically (FieldLynx)
Your Meet Manager license includes the **Field Event Interface** (checked Nov 26, 2026: Gold, with Photo Finish, Field Event, Button Finish and Multi-User).

**One-time setup on the Meet Manager laptop:**
1. Make a folder, e.g. `C:\FieldLynx`.
2. **Set-up › Field Event Interface** → **FieldLynx File Sharing**.
3. **Run › Interfaces › Field Event Scoring › Update Start Lists** → **Change Data Location** → that folder → tick **Activate update of start lists** → OK.

**On meet day:**
1. On the laptop, open the staging page's **Meet Manager table** tab in Chrome or Edge. Click **Connect Meet Manager's FieldLynx folder** and pick the same folder. Keep the tab open.
2. Every 15 seconds the page writes one results file per field event that has marks, named `<event#>-1-1.lff`, and only rewrites a file when its marks change.
3. In Meet Manager's Run screen, pick the field event and press **F3 (Get Marks)**. The marks, every attempt, the bests and the places all come in. Press F3 again any time to pick up new marks.

Tested in Meet Manager 6.0 on a copy of VYC-26-28:
- Long jump: attempts, FOUL, PASS, best and places.
- A changed mark, re-sent and picked up.
- High jump: heights with O/XO/XXX, including a new bar height.

Athletes need their competition number in Meet Manager. Any athlete without one is listed on the panel and not sent.

## Practice meets
A meet marked **practice** (`meets.is_practice`) is for trying the page out. Its lists use **last season's** certified athletes and their last-season best marks. It's hidden from parents, coaches, the schedule and results; the fee check is skipped, but event limits still apply. The staging page shows a PRACTICE label.

To try **Meet Register** too, a practice meet can be left **open** (not archived). Families never see it (Parent Dashboard, team pages, schedule, results, Call Board); on Meet Register only admins and coaches of its teams do. Archive it on the Meets page when testing is done.

Nov 26, 2026: **"PRACTICE - Meet Day Staging test (not a real meet)"** was created for Riley with SCTC, WVE, LRR, SFR and FP. Those are the 5 teams with the most certified 2026 athletes who have results: 1,176 athletes in all. Delete it when you're done testing; its entries go with it.

## If something breaks on meet day
Meet Manager still has every heat it has imported. Fall back to the paper heat sheets and field event sheets from valleyconference.org. With no connection the page keeps working from the last list it loaded on that device (see Offline saving).

## Tested (Nov 26, 2026)
- **Database:** 26 automated checks on a real Postgres engine. They cover permissions, season-best seeding, limits (including the 4th-event refusal), relays, late adds, scratches, and re-saving for an athlete already at the limit.
- **Page:** clicked through in a browser.
- **Meet Manager:** the file was imported into a copy of VYC-26-28 in Meet Manager 6.0 with 0 exceptions. Entries arrived with competition numbers and seeds, and relay seeds arrived as 1:08.40 / 1:10.12.

## What it doesn't do yet
- It doesn't write lanes into Meet Manager directly. Meet Manager's Seed (set up as above) or Adjust does that.
- It doesn't send field marks into Meet Manager automatically. They're typed on the Run screen; the official results still come from the Meet Manager upload after the meet.
- Relays added but not yet seeded are only saved on the device that added them.

Files: `staging.html`, `staging.js`, `supabase/2026-11-26-meet-day-staging.sql`.

## Calls to the Call Room
- Every race (when open) and every field flight has 1st call, 2nd call and Final call buttons for that event only.
- Track calls go to the next event in running order: Seed heats = 1st call (Ev 96 calls Ev 97); heat 2 sent to Meet Manager = 2nd call (2 heats: the first one); last heat sent = Final call. Field calls go to the next flight of that event: "Done checking in" = 1st call; first 2nd-attempt mark = 2nd call; first 3rd-attempt mark = Final. High jump: half or fewer of the starters left = 2nd call, one left = Final. "Flight done" sends the Final call if it never went.
- Skipped: divisions with nobody on the meet's teams, races already in heats, flights marked done or already marking. Automatic calls never repeat.
- The Call Room (calls.html) has the announcer list: every call waits there until tapped Announced. It checks every 5 seconds and pops up each new call with chime and voice. Keep it open on the announcer's device.
- Database: supabase/2026-12-03-stage-calls.sql. Calls are not sent to phones (since Dec 3). Parents read them on the Call Board (callboard.html): every signed-in parent with a certified athlete on one of the meet's teams, except those who answered "not coming". It names only the viewer's own athletes. Staff can also open any meet's board, practice meets included. Since Dec 31 it lists every event in running order with its 1st, 2nd and 3rd (final) call (callboard.js). Database: supabase/2026-12-08-call-board.sql, then 2026-12-31-call-board-by-event.sql.
- Order logic tests: node --test tests/*.test.mjs

## Volunteers, team codes and the change log
- Staff open the meet, tab **Volunteers & codes**: one 6-digit code per team (plus League officials). Give each team only its own. Codes work for that meet on that day only; **New code** signs that team out.
- A volunteer opens staging.html, signs in with their own email or Google, types their name and team code, and picks the event. The page opens on it. Birth dates are not sent to volunteers; the Meet Manager table, Data entry and the Call Room stay staff only.
- Spots: **one person per field event, two across all the running events**. A volunteer can only save into the spot they hold. A spot frees when they sign out or switch, after 10 minutes with the page closed or asleep, or when staff tap *Free the spot* (that person can't retake it for 30 minutes). Staff accounts are not limited. A volunteer can send at most 15 calls in 5 minutes.
- Tab **Change log** (site and team admins): every heat, field mark, call and result change with the person, team code, before, after and time; changes to the person's own child are flagged. The app has no way to edit or delete it.
- The name is whatever the volunteer types; the email is their account, and the team is the code they used.
- Database: supabase/2026-12-04-staging-volunteers.sql (after 12-02 and 12-03). Practice meets take volunteers too, and never show on a parent's Call Board.

## Offline saving
- Heats, lane changes, ticks and field marks typed without signal wait on that phone and upload in order when it returns. The page must have been opened once with signal.
- A waiting change uploads only under the sign-in of the person who typed it. Staff can take over another person's waiting changes ("Upload under my name"); the log then shows the staff member.
- If the server's copy of that heat or athlete changed meanwhile, the page asks which to keep. A change the database refuses is listed. If the volunteer's spot was taken or their sign-in ended, changes are held, with Try again / Throw them away.
- A volunteer cannot sign out or switch events with changes waiting.
- The change log stamps the upload time and adds an "Entered offline" line with the time typed (phone clock). Calls are never saved for later.
- Database: supabase/2026-12-05-offline-note.sql.
