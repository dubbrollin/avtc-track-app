# Google Play store listing: VYC Track & Field (2026-12-27)

**App name (30 max):** VYC Track & Field
**Package:** com.warnerlegacyholdings.vyctrack (version 1.0.0, code 1). Permanent once uploaded.
**Developer account:** Warner Legacy Holdings (same as My Track Manager and My Personal Tutor)
**Short description (80 max):**
Valley Youth Conference track & field: registration, meets, results, messages.

**Full description:**

VYC Track & Field is the app for Valley Youth Conference track and field families and coaches in the Antelope Valley and San Fernando Valley.

FOR FAMILIES
• Register your athletes and sign the conference forms online
• See your team's schedule, meets and messages
• Follow results and personal records through the season
• Watch the Call Board on meet day

FOR COACHES
• Review your team's registrations and rosters on your phone
• Enter athletes into meet events
• Message your team's families

**Category:** Sports
**Contact email:** apps@warnerlegacyholdings.com
**Website:** https://vycregistration.avyouthathletics.org/
**Privacy policy:** https://vycregistration.avyouthathletics.org/privacy.html (published 2026-12-27)
**Delete account URL:** https://vycregistration.avyouthathletics.org/privacy.html#delete

## Pictures (store-assets/)
icon-512.png, feature-graphic-1024x500.png, phone-home.png, phone-schedule.png, phone-teams.png, phone-parent.png.
Public pages only, no athlete names. Remake with `python store-screenshots.py`.

## Play Console answers
- Target audience: 18 and over only (parents, coaches). Children do not use accounts.
- No ads. No in-app purchases (registration fees are for real-world youth sports, paid on the web pages).
- Data safety: name, email, phone, address, user IDs, photos and files (proof of birth), health info, messages, payment status. Encrypted in transit; deletion by request.
- Sign in details: restricted. Reviewer is a parent account with no athletes, play-review@warnerlegacyholdings.com (server-move/vyc-reviewer.ps1; the owner types the password).

## Where it stands (2026-12-28)
Play Console app ID 4975754817456808804.

First submission is published: Production shows Active, release 1 (1.0.0), United States. The public page https://play.google.com/store/apps/details?id=com.warnerlegacyholdings.vyctrack still said "not found" right after.

The new content rating (block users and report users both Yes) was sent for review December 28 after that. No review had to be restarted.

## Done since
The public page loads (December 28). PLAY_STORE_URL is set in the server's config.js and the repo's, so Android phones see "Get it on Google Play" on Home and the parent portal; iPhones still see "Add it to my iPhone".

Not checked: whether users accept terms defining objectionable content before posting, which Google's user-content policy also asks for.
