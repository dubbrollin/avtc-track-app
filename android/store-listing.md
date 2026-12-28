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

## Where it stands (2026-12-27)
Play Console app ID 4975754817456808804.

Done: upload key made and bundle signed; privacy page published; app created; bundle on internal testing (no testers yet); four fingerprints live in /.well-known/assetlinks.json; store listing, category, contact details; privacy policy, ads, financial features, government, health, advertising ID, trader status saved; data safety saved as a draft; content rating (ESRB Everyone, Users Interact); production release 1 (1.0.0) for the United States saved, not sent; reviewer account made.

## Still to do, in order
1. Owner: type the reviewer password in Play Console > App content > Sign in details, then Add and Save.
2. Target audience (18 and over), then submit the data safety draft.
3. Publishing overview: send for review.
4. When approved: set PLAY_STORE_URL in the server's config.js so the card says "Get it on Google Play".

Team chat report and block are live (December 27, 2026). The saved content rating still answers No to block users and report users: submit a new questionnaire (App content > Content ratings) with both Yes. It asks to accept the IARC terms again, which needs the owner's yes. Not checked: whether users accept terms defining objectionable content before posting, which Google's user-content policy also asks for.
