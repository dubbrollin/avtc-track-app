# Call Board: one box per event (approved by the owner Dec 31, 2026)

**Why:** parents and staff want to find an event and see which calls it has had. Before this the board only showed calls already sent, one box per call, newest first.

**What people see**
- Every event at the meet from the start, in running order, in two sections: Track events, Field events. Events called together share one box.
- Under each event, three lines: 1st call, 2nd call, 3rd call (final). Each shows a tick and the time, or "not yet". A call sent again shows its latest time.
- Events called in the last 10 minutes are lit up; the viewer's own athletes' events are blue and name them. "Report to the staging area" shows once the event is called.
- "Called now" strip on top: calls from the last 10 minutes, newest first; tapping one goes to its event.

**Not changed:** how staff send calls, who may open a board, the Call Room, nothing goes to phones, only the viewer's own athletes are named.

**Approaches:** (1) every event listed from the start: picked. (2) only group the calls already sent: smaller, but an event is hidden until its 1st call.

**Our calls on the how**
- Order comes from the staging rules (staging.js), so the board and the staging table agree. The list is the meet's own event list; a meet with no list shows the standard order. Events outside the running order come last.
- Calls are polled every 5 seconds as before; the event list (bigger, rarely changes) is a second read-only function, `call_board_events`, asked once a minute. Good for weak signal.
- The old 200-call limit would lose early events' times (130 events x 3 calls), so the board now gets the latest call per event and level.
- Call Room rows linked to an event fill that event's box. Rows not linked get their own box. Labels that are not 1st/2nd/3rd/final ("Report Time") show as an extra line once made.
- Same change in My Track Manager (each club's own order) and My League Hub (the meet's own order, English and Spanish).
