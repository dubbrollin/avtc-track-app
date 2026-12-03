# Calls from Meet Day Staging to the Call Room

Approved by Riley on 2026-12-02 ("Ev 97 only").

## Intent
Whoever is entering athletes at staging can call the event they have open, and seeding it calls the next one,
so the clerking table and announcer hear calls without anyone running a second screen by hand.

## Goals
- 1st call / 2nd call / Final call buttons on every track race and field flight; they call only that race or flight.
- Track calls go to the next event number in run order (Ev 96 calls Ev 97). Changed by Riley after the first build: Seed heats = 1st call; heat 2 sent to Meet Manager = 2nd call; last heat sent = Final call.
- Every call stays on the Call Room's announcer list until the announcer ticks it off.
- Field events call the next flight in that event's order (changed by Riley later on 2026-12-02): "Done checking in" = 1st call; when 2nd attempts start = 2nd call; when 3rd attempts start = Final call. High jump: 1st call at check-in, 2nd call when the field is down to half of the starters, Final call at one jumper left.
- Every call shows on the Call Room with pop-up, chime and voice, with time and sender.
- An automatic call never repeats (late arrivals, re-seeding, a second phone).

## Not goals / anti-goals
- No change to the Call Room's timed schedule or its call marks.
- A call must never go out for the wrong event.
- Meet Day Staging offline saving (unpublished) is not part of this release.

## Approaches
1. **A staging call log the Call Room reads (picked).** New table; staging writes, Call Room shows. Works without any schedule typed in.
2. Mark the matching timed call on the Call Room schedule as made. Rejected: needs the order of events pasted and matched first; staging would do nothing without it.

## Builder's calls
- "Next" skips divisions with no athletes on the meet's teams, and races already seeded. After the last race of an event it is the first race of the next event in run order.
- Combined races are called as one, with all their event numbers.
- A button already sent shows the time; tapping again asks before sending again.
- Calls need signal; without it the page says the call was not sent.
- Parent alerts: once the change is on the server, a staging call alerts every family at the meet (see below), once per event and call level.
- The live database change is run only after Riley says yes, with a backup first.

## Added by Riley on 2026-12-02 (volunteers)
- Volunteers sign in with their own account and a code; chosen: **meet-day code**, then **a code per team** so we know who is who.
- Their event takes them straight there. One person per field event, up to two for the running events.
- Every change is recorded: who, which team, which event, what mark, what time.
- Call alerts go to **every family at the meet** (chosen over "that division only"), only for the meet happening that day.

Builder's calls: two spots are shared by all running events together; a quiet spot frees after 10 minutes; staff accounts are not limited; volunteers never get birth dates or the Meet Manager download; families who answered "not coming" are left out.

## Other apps
Same feature goes into My Track Manager and My League Hub in this job (standing rule). Neither has the Call Room yet.
