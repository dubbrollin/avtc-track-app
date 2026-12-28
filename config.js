// Fill these in from your Supabase project: Settings > API
// The "anon / publishable" key is SAFE to put here. NEVER put the service_role key here.
window.APP_CONFIG = {
  SUPABASE_URL: "https://qwwmissmsrpfjrsqditi.supabase.co",
  SUPABASE_ANON_KEY: "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InF3d21pc3Ntc3JwZmpyc3FkaXRpIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTAwMjc2MjAsImV4cCI6MjEwNTYwMzYyMH0.ikMogaIeEB0CXESNwi7BI52ZGbyoXog6QINUr-pRoDY",
  CLUB_NAME: "Antelope Valley Track Club",
  TEAM_CODE: "AVTC",        // Hy-Tek team code, 4 characters max
  STATE: "CA",
  SEED_WRITE_IN: "coaches",  // who may type a seed time when an athlete has no recorded result: "coaches" or "parents"
  SEASON_YEAR: 2027,
  PLAY_STORE_URL: "https://play.google.com/store/apps/details?id=com.warnerlegacyholdings.vyctrack",  // the Google Play listing; Android phones get a "Get it on Google Play" button
  // App notifications (web push) public key — the matching PRIVATE key is a msg-notify secret, never in this file.
  LOOK_AROUND: false, // "Look around without an account" buttons — off: the demo logins were switched off in the 2026-11-04 security pass
  VAPID_PUBLIC_KEY: "BIVCORMkf6OBKFUcpaOM-wkBGoc1LOVzWLYf9Q5rEC2TnMEAIfkagW0o95w_UsUZbD6kuH57QpjBQNqeqJwSyzg"
};
