# Google Play store listing: VYC Track & Field (draft, 2026-12-27)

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
**Privacy policy:** https://vycregistration.avyouthathletics.org/privacy.html (not published yet)
**Delete account URL:** https://vycregistration.avyouthathletics.org/privacy.html#delete

## Pictures (store-assets/)
icon-512.png, feature-graphic-1024x500.png, phone-home.png, phone-schedule.png, phone-teams.png, phone-parent.png.
Public pages only, no athlete names. Remake with `python store-screenshots.py`.

## Play Console answers
- Target audience: 18 and over only (parents, coaches). Children do not use accounts.
- No ads. No in-app purchases (registration fees are for real-world youth sports, paid on the web pages).
- Data safety: name, email, phone, address, user IDs, photos and files (proof of birth), health info, messages, payment status. Encrypted in transit; deletion by request.
- App access: restricted. Needs a reviewer account on a sample team with made-up athletes (not made yet).

## Still to do, in order
1. Owner: RUN-ME-sign-android.cmd (makes the upload key; the owner types and keeps the password).
2. Publish privacy.html (draft: android/privacy-draft.html).
3. Create the app in Play Console, upload app-release-bundle.aab to internal testing.
4. Add the upload key and Google's app-signing key fingerprints to /.well-known/assetlinks.json on the VYC site (404 today).
5. Reviewer account, listing, forms, production release (United States), send for review.
6. When approved: set PLAY_STORE_URL in the server's config.js so the card says "Get it on Google Play".
