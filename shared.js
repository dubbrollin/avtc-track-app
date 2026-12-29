// Shared helpers used by both pages
// The 16 real Valley Youth Conference (VYC) member teams, with their Hy-Tek team codes.
// Pulled from the league's own roster (tcl01-01.tcl) and results (reslt002.csv) exports.
window.VYC_TEAMS = [
  {code:"AVTC", name:"Antelope Valley Track Club", conference:"East"},
  {code:"BV",   name:"Burbank Vikings", conference:"East"},
  {code:"CAL",  name:"Calabasas Cheetahs", conference:"West"},
  {code:"WVE",  name:"West Valley Eagles", conference:"East"},
  {code:"FP",   name:"Flying Phoenix", conference:"East"},
  {code:"LRR",  name:"Lancaster Runnin Rebels", conference:"West"},
  {code:"L5",   name:"Lane 5", conference:"West"},
  {code:"LAF",  name:"Los Angeles Falcons", conference:"West"},
  {code:"NPTC", name:"Northridge Pacers", conference:"East"},
  {code:"PB",   name:"Palmdale Bullets", conference:"East"},
  {code:"SFR",  name:"San Fernando Valley Rush", conference:"West"},
  {code:"SCTC", name:"Santa Clarita Track Club", conference:"West"},
  {code:"TT",   name:"Thimsha Tigers", conference:"East"},
  {code:"VRTC", name:"Valley Raiders", conference:"West"},
  {code:"VC",   name:"Village Christian Schools", conference:"East"},
  {code:"SCW",  name:"Santa Clarita Warriors", conference:"East"},
  {code:"NVGB", name:"North Valley Golden Bears", conference:"West"}
];
// Backward-compatible plain-name list, kept in case anything still expects window.TEAMS.
// Some Hy-Tek files use a different code for the same team (e.g. RUSH for San Fernando Valley Rush = SFR); map them to the official code.
window.TEAM_CODE_ALIASES = { RUSH:'SFR' };
window.normTeamCode = function(code){ const c=String(code||'').trim().toUpperCase(); return window.TEAM_CODE_ALIASES[c]||c; };
window.conferenceForTeamCode = function(code){
  code = window.normTeamCode(code);
  const t = window.VYC_TEAMS.find(t=>t.code===code);
  return t ? t.conference : null;
};
window.TEAMS = window.VYC_TEAMS.map(t=>t.name);
window.DIVISIONS = [
  {name:"Sub-Gremlin", min:5, max:6},{name:"Gremlin", min:7, max:8},{name:"Bantam", min:9, max:10},
  {name:"Juniors", min:11, max:12},{name:"Youth", min:13, max:14},{name:"Intermediates", min:15, max:18}
];
// Age as of Dec 31 of the season year
window.ageOnDec31 = function(dobStr, seasonYear){
  if(!dobStr) return null;
  const y = parseInt(dobStr.slice(0,4),10);
  if(isNaN(y)) return null;
  return seasonYear - y;
};
window.divisionFor = function(age){
  const d = window.DIVISIONS.find(d=>age>=d.min && age<=d.max);
  return d ? d.name : null;
};
// ---- Qualifying standards lookup (Team Manager's standards use ages 0-99 for the oldest division) ----
window.STD = {
  AGES:{'Gremlin':[7,8],'Bantam':[9,10],'Juniors':[11,12],'Youth':[13,14],'Intermediates':[0,99]},
  find(stds,r){ if(!r||r.is_relay||r.mark_value==null) return null; const a=this.AGES[r.division]; if(!a) return null;
    return (stds||[]).find(s=>s.gender===r.gender&&s.event_code===r.event_code&&!s.is_relay&&s.age_low===a[0]&&s.age_high===a[1])||null; },
  met(r,s){ return !!s&&r.mark_value!=null&&(r.mark_value===s.mark_value||(r.is_time?r.mark_value<s.mark_value:r.mark_value>s.mark_value)); },
  fmt(s,r){ const v=s.mark_value;
    if(r.is_time){ if(v>=60){ const m=Math.floor(v/60); return m+':'+(v-m*60).toFixed(2).padStart(5,'0'); } return v.toFixed(2); }
    const inch=v/0.0254, ft=Math.floor(inch/12+1e-9), i=inch-ft*12; return ft+'-'+(Math.round(i*4)/4).toFixed(2).replace(/\.00$/,'').padStart(2,'0'); }
};
window.fmtDate = function(iso){
  if(!iso) return "";
  const [y,m,d] = iso.slice(0,10).split("-");
  return `${m}/${d}/${y}`;
};

// ---- Hy-Tek Meet Manager roster export (semi-colon delimited "I" records) ----
// Spec: File > Import > Semi-Colon Delimited Rosters/Entries. One I record per athlete, 25 fields.
window.hytekRoster = function(rows, cfg){
  const clean = (s, max) => String(s ?? "").replace(/[;\r\n]/g, " ").trim().slice(0, max);
  const phone = p => clean(p, 20);
  const lines = rows.map(r => [
    "I",
    clean(r.last_name, 20),
    clean(r.first_name, 20),
    "",                                              // initial
    r.gender === "Girl" ? "F" : "M",
    window.fmtDate(r.dob),                           // MM/DD/YYYY
    clean(cfg.TEAM_CODE || "UNA", 4).toUpperCase(),
    clean(cfg.CLUB_NAME || "Unattached", 30),
    String(r.age_on_dec31 ?? ""),
    "",                                              // school year
    clean(r.address, 30),
    clean("c/o " + r.parent_name, 30),               // parent/guardian name (address line 2)
    clean(r.city, 30),
    clean(cfg.STATE || "", 3),
    clean(r.zip, 10),
    "USA",
    "USA",
    phone(r.phone),                                  // home phone (parent)
    phone(r.emergency_phone),                        // office phone slot = emergency phone
    "",                                              // fax
    "",                                              // shirt size
    "",                                              // registration #
    String(r.comp_number ?? ""),                     // competitor # (VYC competition number)
    clean(r.email, 30),
    ""                                               // disabled classification
  ].join(";"));
  return lines.join("\r\n") + "\r\n";
};

// ---- shared login widget: email+password sign-in/sign-up, plus "Continue with Google" ----
// Replaces the old magic-link (OTP) flow everywhere. Mount into any container element;
// calls opts.onAuth(session) once signed in (also fires automatically after a Google redirect).
// ---- "Look around" without an account (2026-10-23): four demo logins on the sample team (AVTC). The database refuses every
// insert / update / delete from a look-around login (trigger zz_demo_readonly), so they are view-only everywhere. The login
// details come from the database (RPC look_around_login) so they can be changed without touching the pages.
window.DEMO_LOGINS = [
  { key:'coach',     label:'a coach',      home:'coach.html',                  pages:['coach.html','entries.html','team.html','messages.html'] },
  { key:'teamadmin', label:'a team admin', home:'coach.html?view=roster',      pages:['coach.html','admin.html','entries.html','meets-admin.html','team.html','messages.html'] },
  { key:'parent',    label:'a parent',     home:'parent.html',                 pages:['parent.html','callboard.html','entries.html','team.html','pay.html'] },
  { key:'timer',     label:'a timer',      home:'meets-admin.html?view=timer', pages:['meets-admin.html'] } ];
window.isDemoEmail = e => /@lookaround\.demo$/i.test(e || '');

window.mountLoginWidget = function(sb, container, opts){
  opts = opts || {};
  const hint = opts.hint || "Sign in with your email and password.";
  container.innerHTML = `
    <p class="text-sm text-gray-600 mb-2">${hint}</p>
    <label class="authlbl" for="authEmail">Email</label>
    <input type="email" id="authEmail" class="w-full border rounded p-2 mb-2" placeholder="you@example.com" autocomplete="email" inputmode="email" autocapitalize="none" spellcheck="false">
    <label class="authlbl" for="authPass">Password</label>
    <div class="authpass mb-3">
      <input type="password" id="authPass" class="w-full border rounded p-2" placeholder="Your password" autocomplete="current-password">
      <button type="button" id="authShow" aria-pressed="false" aria-label="Show password">Show</button>
    </div>
    <div class="authbtns mb-2">
      <button type="button" id="authSignIn" class="btn bg-blue-600 text-white">Sign in</button>
      <button type="button" id="authSignUp" class="btn bg-gray-200">First time? Create password</button>
    </div>
    <div class="flex items-center gap-2 my-2 text-xs text-gray-400"><div class="flex-1 border-t"></div>or<div class="flex-1 border-t"></div></div>
    <button type="button" id="authGoogle" class="btn bg-white border w-full flex items-center justify-center gap-2">
      <svg width="18" height="18" viewBox="0 0 48 48"><path fill="#EA4335" d="M24 9.5c3.5 0 6.6 1.2 9 3.6l6.7-6.7C35.9 2.5 30.4 0 24 0 14.6 0 6.5 5.4 2.6 13.2l7.8 6.1C12.2 13.1 17.6 9.5 24 9.5z"/><path fill="#4285F4" d="M46.5 24.5c0-1.6-.1-3.1-.4-4.5H24v9h12.6c-.5 3-2.2 5.5-4.7 7.2l7.3 5.7C43.8 37.9 46.5 31.8 46.5 24.5z"/><path fill="#FBBC05" d="M10.4 19.3C9.8 21 9.5 22.9 9.5 24.9s.3 3.9.9 5.6l-7.8 6.1C1 32.9 0 29 0 24.9s1-8 2.6-11.7l7.8 6.1z"/><path fill="#34A853" d="M24 49c6.4 0 11.8-2.1 15.7-5.7l-7.3-5.7c-2 1.4-4.6 2.2-8.4 2.2-6.4 0-11.8-3.6-13.7-8.8l-7.8 6.1C6.5 43.6 14.6 49 24 49z"/></svg>
      Continue with Google
    </button>
    ${(window.APP_CONFIG||{}).LOOK_AROUND ? `<div class="mt-3 pt-3 border-t">
      <p class="text-sm font-semibold">Just reviewing? Look around without an account</p>
      <p class="text-xs text-gray-500 mb-2">One tap opens the app the way a real user sees it, with a sample team's data. Everything is view-only; changes are turned off until you sign in with your own account.</p>
      <div class="flex flex-wrap gap-2">${(window.DEMO_LOGINS||[]).map(d=>`<button type="button" class="btn bg-white border text-sm authdemo" data-demo="${d.key}">👀 As ${d.label}</button>`).join('')}</div>
    </div>` : ''}
    <p id="authMsg" class="text-sm mt-2" role="status" aria-live="polite"></p>`;
  const g = sel => container.querySelector(sel);
  const emailEl = g('#authEmail'), passEl = g('#authPass'), msgEl = g('#authMsg');
  const setMsg = (t, ok) => { msgEl.textContent = t; msgEl.className = 'text-sm mt-2 ' + (ok ? 'text-green-700' : 'text-red-600'); };
  // While a sign-in is on its way: grey the buttons out so a second tap can't double-send, then put them back.
  const busy = async (fn) => { const bs = container.querySelectorAll('#authSignIn,#authSignUp,#authGoogle,#authApple'); bs.forEach(b => b.disabled = true);
    try { await fn(); } catch (e) { setMsg(plain((e && e.message) || e)); } finally { bs.forEach(b => b.disabled = false); } };
  const plain = m => /banned/i.test(m || '') ? window.WL_CLOSED : /Failed to fetch|NetworkError|Load failed/i.test(m || '') ? "Can't reach the server. Check your internet connection and try again." : m;
  // Enter in either box signs in (the widget can sit inside another form, so it must not submit that one).
  [emailEl, passEl].forEach(el => el.addEventListener('keydown', e => { if (e.key === 'Enter') { e.preventDefault(); g('#authSignIn').click(); } }));
  g('#authShow').onclick = () => { const show = passEl.type === 'password'; passEl.type = show ? 'text' : 'password';
    const b = g('#authShow'); b.textContent = show ? 'Hide' : 'Show'; b.setAttribute('aria-pressed', show ? 'true' : 'false'); b.setAttribute('aria-label', show ? 'Hide password' : 'Show password'); passEl.focus(); };
  g('#authSignIn').onclick = async () => {
    const email = emailEl.value.trim(), password = passEl.value;
    if (!email) { emailEl.focus(); return setMsg('Enter your email.'); }
    if (!password) { passEl.focus(); return setMsg('Enter your password.'); }
    setMsg('Signing in…', true);
    await busy(async () => {
    const { error } = await sb.auth.signInWithPassword({ email, password });
    if (error && /not confirmed/i.test(error.message)) return needConfirm(email);
    if (error) setMsg(/Invalid login credentials/i.test(error.message)
      ? "Wrong email/password, or you haven't set a password yet — try \"First time? Create password.\""
      : plain(error.message));
    });
  };
  // New logins must prove the email is theirs: we email a link, and the login only works after they open it.
  const needConfirm = (email) => {
    msgEl.className = 'text-sm mt-2 text-green-700';
    msgEl.innerHTML = 'Almost done — we emailed a link to <b></b>. Open that email and tap the link to confirm it is you — ' + (window.IN_IOS ? 'then come back to this app and sign in.' : 'you will come right back here signed in.') + ' (Check spam too.) <button type="button" class="underline text-blue-700">Send it again</button>';
    msgEl.querySelector('b').textContent = email;
    msgEl.querySelector('button').onclick = async () => {
      const { error } = await sb.auth.resend({ type: 'signup', email, options: { emailRedirectTo: location.href.split('#')[0] } });
      setMsg(error ? error.message : 'Sent again to ' + email + ' — it can take a minute to arrive.', !error);
    };
  };
  g('#authSignUp').onclick = async () => {
    const email = emailEl.value.trim(), password = passEl.value;
    if (!email || !password) return setMsg('Enter your email and choose a password.');
    if (password.length < 6) return setMsg('Password must be at least 6 characters.');
    setMsg('Creating your login…', true);
    await busy(async () => {
    const { data, error } = await sb.auth.signUp({ email, password, options: { emailRedirectTo: location.href.split('#')[0] } });
    if (error) setMsg(/already registered|already exists/i.test(error.message)
      ? 'That email already has a password set — use Sign in instead.'
      : plain(error.message));
    else if (data && !data.session) needConfirm(email);   // email confirmation is on: no session until they open the link
    else setMsg('Account created — signing you in…', true);
    });
  };
  g('#authGoogle').onclick = async () => {
    if (window.IN_IOS) return inApp('google');
    const { error } = await sb.auth.signInWithOAuth({ provider: 'google', options: { redirectTo: location.href.split('#')[0] } });
    if (error) setMsg(plain(error.message));
  };
  // Inside the iPhone app Google opens in Apple's sign-in window, and Sign in with Apple is offered above it.
  const inApp = provider => busy(async () => { setMsg('Signing in…', true); const r = await window.wlSignIn(sb, provider); setMsg(r.error || '', !r.error); });
  if (window.IN_IOS || !window.wlGoogleOn()) {
    const b = window.wlSignInButtons(g('#authGoogle'), inApp); if (b) b.id = 'authApple'; else g('#authGoogle').previousElementSibling.style.display = 'none';
  }
  container.querySelectorAll('[data-demo]').forEach(b => b.onclick = async () => {
    const d = (window.DEMO_LOGINS || []).find(x => x.key === b.dataset.demo); if (!d) return;
    setMsg('Opening the look-around view…', true);
    try {
      const { data: login, error: e1 } = await sb.rpc('look_around_login', { p_role: d.key }); if (e1) throw e1;
      const { error } = await sb.auth.signInWithPassword(login); if (error) throw error;
    } catch (e) { return setMsg("The look-around view isn't available right now: " + (e.message || e)); }
    try { localStorage.setItem('vyc_demo_role', d.key); } catch (e) {}   // the banner on every page reads this
    // This page may not be one that role uses (a parent on the Timer page, say): send them to that role's own page.
    const here = (location.pathname.split('/').pop() || 'home.html').toLowerCase();
    if (!d.pages.includes(here)) { location.href = d.home; return; }
    if (window.drawDemoBanner) window.drawDemoBanner(); else location.reload();
  });
};
// ---- Delete athletes (Coach Dashboard roster + Site Admin > Athletes). Who may: site admins (anyone), team admins (own team,
// not certified yet), Conference Presidents; the database enforces it. Entries go with the athlete, past results stay but are
// unlinked, unpaid fees are voided, and the uploaded proof-of-birth file is deleted too. Returns an error message or null.
// What kind of proof of birth the parent said they uploaded (registrations.proof_type / proof_type_other).
// No permission for the AI check (registrations.proof_ai_ok), so a person compares the document with the form.
window.proofByEye = r => !!(r && r.proof_path && r.proof_ai_ok === false);
window.proofAsk = (r, doc) => window.proofByEye(r) ? 'The family did not agree to the AI check, so this document needs a person. Have you compared it with the form by eye?'
  : `The automatic ID check did not come back as a match (${r.dob_check_status}). Have you compared the ${doc} by eye?`;
window.proofTypeLabel = function(r){
  const t = { birth_certificate:'Birth certificate', state_id:'State-issued ID', passport:'Passport', other:'Other' }[r && r.proof_type];
  if (!t) return '';
  return r.proof_type === 'other' && r.proof_type_other ? 'Other: ' + r.proof_type_other : t;
};
window.removeAthleteRecords = async function(sb, ids){
  for (let i = 0; i < ids.length; i += 100) {
    const chunk = ids.slice(i, i + 100);
    const { data: regs } = await sb.from('registrations').select('id,proof_path').in('id', chunk);
    const { data: gone, error } = await sb.from('registrations').delete().in('id', chunk).select('id');
    if (error) return error.message;
    if ((gone || []).length < chunk.length) return 'Some athletes could not be deleted — you may not have permission for them.';
    const paths = (regs || []).map(r => r.proof_path).filter(p => p && !p.startsWith('test-data/'));
    if (paths.length) { const { error: fe } = await sb.storage.from('proof-of-birth').remove(paths); if (fe) console.warn('proof file cleanup:', fe.message); }
  }
  return null;
};
// Any sign-out (page buttons or the banner) ends the look-around view too.
window.endLookAround = async function(sb){ try { localStorage.removeItem('vyc_demo_role'); } catch (e) {} if (window.clearRoleFlags) window.clearRoleFlags(); try { if (sb) await sb.auth.signOut(); } catch (e) {} };

// ---- Live team list & season year (edited on the Site Admin page). The teams above are the fallback; this replaces them in place. ----
window.leagueReady = (async function(){
  try{
    const C=window.APP_CONFIG; if(!C||!C.SUPABASE_URL) return;
    const h={apikey:C.SUPABASE_ANON_KEY,Authorization:'Bearer '+C.SUPABASE_ANON_KEY};
    const [t,st]=await Promise.all([
      fetch(C.SUPABASE_URL+'/rest/v1/league_teams?select=*&order=sort_order,name',{headers:h}).then(r=>r.ok?r.json():null),
      fetch(C.SUPABASE_URL+'/rest/v1/app_settings?select=*',{headers:h}).then(r=>r.ok?r.json():null)]);
    if(Array.isArray(t)&&t.length){
      // active = in the TRACK league (every track page uses this); xc = in the CROSS COUNTRY league; enabled = not switched off at all.
      window.VYC_TEAMS.splice(0,window.VYC_TEAMS.length,...t.map(x=>({code:x.code,name:x.name,conference:x.conference,enabled:x.active!==false,active:x.active!==false&&x.in_track!==false,xc:x.active!==false&&!!x.in_xc})));
      window.TEAMS.splice(0,window.TEAMS.length,...window.VYC_TEAMS.filter(x=>x.active).map(x=>x.name));
    }
    if(Array.isArray(st)){ const y=st.find(x=>x.key==='season_year'); if(y&&+y.value) C.SEASON_YEAR=+y.value; }
    if(Array.isArray(st)){ const tm=st.find(x=>x.key==='entry_test_mode'); C.ENTRY_TEST_MODE=!!(tm&&tm.value==='on'); }
    // Cross country: its own season year and registration window (Site Admin > League Setup > Cross Country)
    if(Array.isArray(st)){ const g=k=>(st.find(x=>x.key===k)||{}).value||''; const y=+g('xc_season_year')||C.SEASON_YEAR;
      C.XC={season:y, open:g('xc_registration_open_'+y), close:g('xc_registration_close_'+y), start:g('xc_season_start_'+y), end:g('xc_season_end_'+y)}; }
  }catch(e){}
})();
// ---- Cross country registration window, in words: {state:'open'|'not_yet'|'closed'|'unset', text} (database enforces the same dates) ----
window.xcWindow = function(){
  const X=(window.APP_CONFIG||{}).XC||{}, today=new Date().toLocaleDateString('en-CA',{timeZone:'America/Los_Angeles'});
  const f=d=>d?new Date(d+'T12:00:00').toLocaleDateString('en-US',{month:'long',day:'numeric',year:'numeric'}):'';
  const season=(X.start||X.end)?` The season runs ${X.start?f(X.start):'?'} – ${X.end?f(X.end):'?'}.`:'';
  if(X.open&&today<X.open) return {state:'not_yet', text:`Cross country registration for the ${X.season} season opens ${f(X.open)}.${season}`};
  if(X.close&&today>X.close) return {state:'closed', text:`Cross country registration for the ${X.season} season closed ${f(X.close)}.${season}`};
  if(!X.open&&!X.close) return {state:'unset', text:`Cross country — ${X.season||''} season.${season}`};
  return {state:'open', text:`Cross country registration for the ${X.season} season is open${X.close?' until '+f(X.close):''}.${season}`};
};
// ---- VYC background screening: the league's official link (valleyconference.org > Background Screening, provider TCLogiQ) ----
window.VYC_BG_CHECK_URL = 'https://www.tclogiq.com/valleyyouth';
window.bgCheckLinkHtml = function(lead){
  return `<div class="mt-2 rounded-lg border-2 border-amber-400 bg-amber-50 p-3 text-sm text-gray-800">${lead||'You need a current background check to coach in the VYC.'}
    <a href="${window.VYC_BG_CHECK_URL}" target="_blank" rel="noopener" class="inline-block mt-2 px-4 py-2 rounded-lg bg-amber-600 text-white font-semibold no-underline">Start your VYC background check →</a>
    <span class="block text-xs text-gray-600 mt-1">Opens TCLogiQ, the league's official background-screening partner (the same link as valleyconference.org → Background Screening).</span></div>`;
};
// ---- Current season (from Site Admin > League Setup). Working meet lists show only this season's meets;
// past seasons are locked history (results still show on the Results page). ----
// "Is your athlete coming?" deadline: the Thursday before the meet at 8:00 PM. Late after that = late add, runs at the end of each heat.
window.attendanceDeadline = function(meetDate){ if(!meetDate) return null; const [y,m,d]=String(meetDate).slice(0,10).split('-').map(Number); const dt=new Date(y,m-1,d,20,0,0);
  let back=(dt.getDay()-4+7)%7; if(back===0) back=7; dt.setDate(dt.getDate()-back); return dt; };
window.fmtDeadline = function(dt){ return dt?dt.toLocaleDateString('en-US',{weekday:'long',month:'long',day:'numeric'})+' at 8:00 PM':''; };
window.LATE_ADD_RULE = 'If your team is not told by then and your athlete shows up on meet day, they are a late add and will run at the end of each heat.';
// Meet-day times, the same for every VYC meet (shown on the parents' Schedule). Change them here if the league changes them.
window.MEET_DAY = { field:'8:30 AM', firstRace:'3000m', firstRaceAt:'8:45 AM' };   // field events open the meet; the first race follows
// Which teams compete at a meet: meets.team_codes (empty = every team).
window.meetHasTeam = function(m, code){ const L=(m&&m.team_codes)||[]; return !L.length || L.includes(code); };
window.meetTeamsLabel = function(m){ const L=(m&&m.team_codes)||[]; if(!L.length) return 'All teams'; return L.map(c=>(window.VYC_TEAMS.find(t=>t.code===c)||{}).name||c).join(', '); };
// Meet entry test mode (Site Admin > League Setup): last season's certified athletes may be entered into this season's meets.
window.entryTestMode = async function(){ try{ if(window.leagueReady) await window.leagueReady; }catch(e){} return !!(window.APP_CONFIG||{}).ENTRY_TEST_MODE; };
window.TEST_MODE_BANNER = '<div class="rounded-lg border-2 border-amber-400 bg-amber-50 p-2 text-sm mb-2"><b>Test mode:</b> last season&rsquo;s athletes are included so meet entry can be tested. A site admin turns this off before go-live.</div>';
window.currentSeason = async function(){ try{ if(window.leagueReady) await window.leagueReady; }catch(e){} return (window.APP_CONFIG||{}).SEASON_YEAR; };
// ---- Role-based menu items, only for people who have that access (flags are set when they sign in on the Coach Dashboard
//      or Site Admin page, and cleared when they sign out): "Team Admin" for team admins, "Timer" for timers, "Site Admin" for admins ----
document.addEventListener('DOMContentLoaded',function(){ try{
  const nav=document.querySelector('.topnav nav'); if(!nav) return;
  const flag=k=>localStorage.getItem(k)==='1';
  const coachLink=nav.querySelector('a[href="coach.html"]');
  const addAfter=(ref,href,text)=>{ if(nav.querySelector('a[href="'+href+'"]')) return; const a=document.createElement('a'); a.href=href; a.textContent=text; if(ref&&ref.nextSibling) nav.insertBefore(a,ref.nextSibling); else nav.appendChild(a); return a; };
  let last=coachLink;
  if(flag('vyc_team_admin')) last=addAfter(last,'coach.html?view=roster','Team Admin')||last; // "Timer" is a fixed menu item: meets-admin.html?view=timer
  if(flag('vyc_admin')) addAfter(null,'admin.html','Site Admin');
}catch(e){} });
window.setRoleFlags=function(c){ try{ localStorage.setItem('vyc_admin',(c&&(c.is_admin||c.team_admin))?'1':'0'); localStorage.setItem('vyc_team_admin',(c&&(c.is_admin||c.team_admin))?'1':'0'); localStorage.setItem('vyc_timer',(c&&c.role_type==='timer')?'1':'0'); localStorage.setItem('vyc_coach',(c&&c.role_type!=='timer')?'1':'0'); }catch(e){} };
// ---- Where a parent lands after signing in: their team's page, so team news is the first thing they see. The team comes from
// their newest registration (waiting for review counts). Nobody registered yet = the Parent Dashboard, which walks them through it.
window.parentHome = async function(sb, email){
  try{
    if(window.leagueReady) await window.leagueReady;
    const {data}=await sb.from('registrations').select('team_code,status').eq('email',email).order('created_at',{ascending:false});
    const r=(data||[]).find(x=>x.status!=='rejected'&&window.VYC_TEAMS.some(t=>t.code===x.team_code));
    if(r) return 'team.html?team='+encodeURIComponent(r.team_code);
  }catch(e){}
  return 'parent.html';
};
window.clearRoleFlags=function(){ try{ ['vyc_admin','vyc_team_admin','vyc_timer','vyc_coach','vyc_demo_role'].forEach(k=>localStorage.removeItem(k)); }catch(e){} };

// ---- Download a meet's Meet Manager backup (private bucket meet-backups) under its original file name.
window.downloadMeetBackup = async function(sb, path, name){
  const {data,error}=await sb.storage.from('meet-backups').createSignedUrl(path,300,{download:name||true});
  if(error||!data){ (await uiAlert('Could not download the backup: '+(error?error.message:'no link'))); return; }
  const a=document.createElement('a'); a.href=data.signedUrl; a.download=name||''; document.body.appendChild(a); a.click(); a.remove();
};
// ---- "Meet Manager backups" card (Coach Dashboard): every meet backup this coach's team can download, any season, newest first.
// The database only returns meets the team was at (or league-wide meets), so nothing is filtered here.
window.mountMeetBackups = async function(el, opts){
  if(!el) return; const sb=opts.sb;
  const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
  el.innerHTML='<p class="text-sm text-gray-500">Loading…</p>';
  const {data,error}=await sb.from('meet_backups').select('meet_id,path,file_name,size_bytes,uploaded_at,meets(name,meet_date,season_year)').order('uploaded_at',{ascending:false}).limit(200);
  if(error){ el.innerHTML='<p class="text-sm text-red-700">Couldn\'t load the backups: '+esc(error.message)+'</p>'; return; }
  const seen=new Set(), list=(data||[]).filter(b=>!seen.has(b.meet_id)&&seen.add(b.meet_id));   // newest backup per meet
  list.sort((a,b)=>String((b.meets||{}).meet_date||'').localeCompare(String((a.meets||{}).meet_date||'')));
  if(!list.length){ el.innerHTML='<p class="text-sm text-gray-500">No Meet Manager backups yet. After each meet, the team that posts the results uploads the backup, and it shows here for every team that was at the meet.</p>'; return; }
  const day=d=>d?new Date(d+'T12:00:00').toLocaleDateString('en-US',{month:'short',day:'numeric',year:'numeric'}):'';
  el.innerHTML=`<ul>${list.map(b=>`<li class="py-2" style="border-top:1px solid #eef0f3"><div class="flex items-center gap-2"><div class="flex-1 min-w-0"><b>${esc((b.meets||{}).name||'Meet')}</b> <span class="text-gray-500">${esc(day((b.meets||{}).meet_date))}</span><div class="text-xs text-gray-500 truncate">${esc(b.file_name)}</div></div>
    <a href="#" class="font-semibold text-sm" style="color:var(--act,#1764c8)" data-bk="${esc(b.path)}" data-name="${esc(b.file_name)}">Download ⬇</a></div></li>`).join('')}</ul>`;
  el.querySelectorAll('[data-bk]').forEach(a=>a.onclick=e=>{ e.preventDefault(); window.downloadMeetBackup(sb,a.dataset.bk,a.dataset.name); });
};
// ---- "Our schedule" box on the Coach and Parent dashboards (like a team's season calendar on Athletic.net):
// only the meets the team is at this season — date, where they're going (or home meet), who they're up against, the school
// with directions, and Results → once results are posted. The league-wide schedule is schedule.html.
// mountTeamSchedule(el, {sb, teams:['AVTC',...]})  — several teams = a parent with athletes on more than one team.
window.mountTeamSchedule = async function(el, opts){
  if(!el) return; const sb=opts.sb, teams=(opts.teams||[]).filter(Boolean);
  const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
  if(!document.getElementById('tsStyle')){ const st=document.createElement('style'); st.id='tsStyle'; st.textContent=
    '.ts-row{display:flex;gap:12px;align-items:flex-start;padding:10px 2px;border-top:1px solid #eef0f3}.ts-row:first-child{border-top:0}'+
    '.ts-date{flex:none;width:52px;text-align:center;border:1px solid #e5e7eb;border-radius:8px;overflow:hidden;background:#fff;line-height:1.1}'+
    '.ts-date .mo{background:var(--navy,#001C3B);color:#fff;font-size:10px;font-weight:800;letter-spacing:.06em;padding:2px 0}.ts-date .dy{font-size:20px;font-weight:800;padding-top:2px}.ts-date .wd{font-size:10px;color:#6b7280;padding-bottom:3px}'+
    '.ts-main{flex:1;min-width:0;font-size:14px;line-height:1.4}.ts-title{font-weight:700}.ts-sub{color:#4b5563}.ts-where a{color:#1d4ed8;text-decoration:underline}.ts-where{font-size:13px}'+
    '.ts-side{flex:none;text-align:right;font-size:13px;white-space:nowrap}.ts-pill{display:inline-block;font-size:11px;font-weight:700;border-radius:999px;padding:1px 8px}'+
    '.ts-row.done{opacity:.6}.ts-row.next{background:var(--act-soft,#E6F0FC);border-radius:10px;padding-left:8px;padding-right:8px}'; document.head.appendChild(st); }
  if(!teams.length){ el.innerHTML='<p class="text-sm text-gray-500">Your team\'s meets will show here once you\'re on a team.</p>'; return; }
  el.innerHTML='<p class="text-sm text-gray-500">Loading…</p>';
  const season=+(await window.currentSeason());
  const {data,error}=await sb.from('meets').select('id,name,meet_date,location,venue,week_no,host_team_code,team_codes,is_championship,is_invitational,season_year').eq('season_year',season).eq('is_practice',false).order('meet_date').order('name');
  if(error){ el.innerHTML='<p class="text-sm text-red-700">Couldn\'t load the schedule: '+esc(error.message)+'</p>'; return; }
  // A team's meets: ones that list the team, plus league-wide meets with no team list (IEC, invitationals). A week's meet with no teams picked yet isn't anyone's.
  const unassigned=m=>m.week_no&&!m.host_team_code&&!(m.team_codes||[]).length&&!m.is_invitational&&!m.is_championship;
  const meets=(data||[]).filter(m=>!unassigned(m)&&teams.some(t=>window.meetHasTeam(m,t)));
  const today=new Date().toLocaleDateString('en-CA',{timeZone:'America/Los_Angeles'});
  const tName=c=>(window.VYC_TEAMS.find(t=>t.code===c)||{}).name||c;
  const res={}; await Promise.all(meets.filter(m=>m.meet_date&&m.meet_date<=today).map(async m=>{ const {count}=await sb.from('results').select('id',{count:'exact',head:true}).eq('meet_id',m.id); res[m.id]=count||0; }));
  // Coaches only: the Meet Manager backup each meet's uploader posted with the results (newest per meet). Parents never get these (the database says no).
  const bk={}; if(opts.backups&&meets.length){ try{ const {data:b}=await sb.from('meet_backups').select('meet_id,path,file_name,uploaded_at').in('meet_id',meets.map(m=>m.id)).order('uploaded_at',{ascending:false}); (b||[]).forEach(x=>{ if(!bk[x.meet_id]) bk[x.meet_id]=x; }); }catch(e){} }
  if(!meets.length){ el.innerHTML='<p class="text-sm text-gray-500">No meets on '+(teams.length>1?'your teams\'':'your team\'s')+' schedule yet this season. <a class="underline" href="schedule.html">See the league schedule →</a></p>'; return; }
  const next=meets.find(m=>m.meet_date&&m.meet_date>=today), T=window.MEET_DAY;
  const row=m=>{ const d=m.meet_date?new Date(m.meet_date+'T12:00:00'):null, done=m.meet_date&&m.meet_date<today;
    const mine=teams.filter(t=>window.meetHasTeam(m,t)), t0=mine[0];
    const title=(m.week_no?`Week ${m.week_no} · `:'')+(m.host_team_code?(mine.includes(m.host_team_code)?'Home meet':'@ '+tName(m.host_team_code)):m.name);
    const opp=(m.team_codes||[]).filter(c=>!mine.includes(c));
    const sub=!(m.team_codes||[]).length?'All VYC teams':!opp.length?'':opp.length<=5?'vs '+opp.map(tName).join(', '):'with '+opp.length+' other teams';
    const place=[m.venue,m.location].filter(Boolean).join(', ');
    const side=(res[m.id]?`<a class="font-semibold" style="color:var(--act,#1764c8)" href="results.html?meet=${m.id}">Results →</a>`+(opts.backups?`<br><a class="text-xs underline" style="color:var(--act,#1764c8)" href="labels.html?meet=${m.id}" title="Award labels and competitor labels, like Meet Manager">Labels 🏷</a>`:''):next&&m.id===next.id?'<span class="ts-pill" style="background:var(--act,#1764c8);color:#fff">Next</span>':done?'<span class="ts-pill" style="background:#e5e7eb;color:#4b5563">Done</span>':'')
      +(bk[m.id]?`<br><a href="#" class="text-xs underline" style="color:var(--act,#1764c8)" data-bk="${esc(bk[m.id].path)}" data-name="${esc(bk[m.id].file_name)}" title="Meet Manager backup — for your team's files">Backup ⬇</a>`:'');
    return `<div class="ts-row ${done?'done':''} ${next&&m.id===next.id?'next':''}">
      <div class="ts-date">${d?`<div class="mo">${d.toLocaleDateString('en-US',{month:'short'}).toUpperCase()}</div><div class="dy">${d.getDate()}</div><div class="wd">${d.toLocaleDateString('en-US',{weekday:'short'})}</div>`:'<div class="mo">TBA</div><div class="dy">–</div>'}</div>
      <div class="ts-main"><div class="ts-title">${esc(title)}${m.is_championship?' <span class="ts-pill" style="background:#fef3c7;color:#92400e">Championship</span>':''}${m.is_invitational?' <span class="ts-pill" style="background:#e5e7eb">Invitational</span>':''}</div>
        ${sub?`<div class="ts-sub">${esc(sub)}</div>`:''}
        ${teams.length>1?`<div class="text-xs text-gray-500">${esc(mine.map(tName).join(', '))}</div>`:''}
        <div class="ts-where">${place?`<a target="_blank" rel="noopener" href="https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(place)}">@ ${esc(m.venue||m.location)}</a>${m.venue&&m.location?` <span class="text-gray-500">· ${esc(m.location)}</span>`:''}`:'<span class="text-gray-400">Location to come</span>'}</div>
        ${T&&next&&m.id===next.id?`<div class="text-xs text-gray-600 mt-0.5">Field events ${esc(T.field)} · first race (${esc(T.firstRace)}) ${esc(T.firstRaceAt)}</div>`:''}
      </div><div class="ts-side">${side}</div></div>`; };
  el.innerHTML=`<div>${meets.map(row).join('')}</div><p class="text-xs mt-2"><a class="underline" style="color:var(--act,#1764c8)" href="schedule.html">Full league schedule →</a></p>`;
  el.querySelectorAll('[data-bk]').forEach(a=>a.onclick=e=>{ e.preventDefault(); window.downloadMeetBackup(sb,a.dataset.bk,a.dataset.name); });
  // In a fixed-height box (Coach Dashboard), open on the next meet instead of the top of the season.
  const nx=el.querySelector('.ts-row.next'); if(nx&&el.scrollHeight>el.clientHeight) el.scrollTop=Math.max(0,nx.offsetTop-el.offsetTop-8);
};
// ---- Results lockout notice (Coach + Parent dashboards): a conference president or the Commissioner has locked this
// team's results (whole team, relays included) because fees/fines are owed, so they're hidden on the Results pages until it's unlocked.
// mountLockoutNotice(el, {sb, teams:['AVTC'], parent:true})
window.mountLockoutNotice = async function(el, o){
  if(!el) return; el.innerHTML=''; const teams=(o.teams||[]).filter(Boolean); if(!teams.length) return;
  const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
  const season=+(await window.currentSeason());
  const {data,error}=await o.sb.from('results_lockouts').select('team_code,registration_id,reason,locked_at').eq('season_year',season).is('lifted_at',null);
  if(error||!data) return;
  const tName=c=>(window.VYC_TEAMS.find(t=>t.code===c)||{}).name||c;
  const teamL=data.filter(l=>!l.registration_id&&teams.includes(l.team_code));
  if(!teamL.length) return;
  const items=teamL.map(l=>`<li><b>All ${esc(tName(l.team_code))} results</b> — ${esc(l.reason)}</li>`).join('');
  el.innerHTML=`<div class="card" style="border:1px solid #dc2626;background:#fef2f2"><b>🔒 Results locked</b>
    <p class="text-sm mt-1">${o.parent?'The league has locked these results because fees or fines are owed. They won\'t show on the Results pages until it\'s paid and unlocked. Please contact your team.':'The league has locked these results because fees or fines are owed. They\'re hidden from everyone (including your team) until your conference president or the Commissioner unlocks them.'}</p>
    <ul class="text-sm mt-1 list-disc ml-5">${items}</ul></div>`;
};
// ---- Signature box (draw, or type a name in cursive) — used by the registration forms and the Valley United request ----
window.makeSig = function makeSig(container){
  const wrap=document.createElement('div');
  wrap.innerHTML=`
    <div class="flex gap-2 text-xs mb-1">
      <button type="button" class="btn bg-gray-100 sigmode" data-m="draw">Draw</button>
      <button type="button" class="btn bg-gray-100 sigmode" data-m="type">Type name</button>
    </div>
    <div class="sig-draw"><canvas width="400" height="100" aria-label="Sign here with your finger or mouse" style="display:block;width:100%;max-width:400px;height:auto;border:1px solid #d1d5db;border-radius:8px;background:#fff;touch-action:none"></canvas>
      <button type="button" class="btn bg-gray-100 sigclear mt-1">Clear</button></div>
    <div class="sig-type hidden"><input class="sigtypeinput" placeholder="Type full name"><div class="sig-font mt-1 sigpreview"></div></div>`;
  container.appendChild(wrap);
  const canvas=wrap.querySelector('canvas'), ctx=canvas.getContext('2d');
  let drawing=false, hasDrawn=false, mode='draw';
  ctx.lineWidth=2; ctx.lineCap='round'; ctx.strokeStyle='#111827';
  function pos(e){ const r=canvas.getBoundingClientRect(); const p=e.touches?e.touches[0]:e; const k=r.width?canvas.width/r.width:1; return {x:(p.clientX-r.left)*k, y:(p.clientY-r.top)*k}; }
  canvas.addEventListener('pointerdown',e=>{drawing=true;hasDrawn=true;const p=pos(e);ctx.beginPath();ctx.moveTo(p.x,p.y);});
  canvas.addEventListener('pointermove',e=>{if(!drawing)return;const p=pos(e);ctx.lineTo(p.x,p.y);ctx.stroke();});
  window.addEventListener('pointerup',()=>drawing=false);
  wrap.querySelector('.sigclear').onclick=()=>{ctx.clearRect(0,0,canvas.width,canvas.height);hasDrawn=false;};
  wrap.querySelectorAll('.sigmode').forEach(b=>b.onclick=()=>{
    mode=b.dataset.m;
    wrap.querySelector('.sig-draw').classList.toggle('hidden',mode!=='draw');
    wrap.querySelector('.sig-type').classList.toggle('hidden',mode!=='type');
  });
  wrap.querySelector('.sigtypeinput').addEventListener('input',e=>wrap.querySelector('.sigpreview').textContent=e.target.value);
  return {
    get(){
      if(mode==='type'){
        const name=wrap.querySelector('.sigtypeinput').value.trim();
        if(!name) return null;
        const c=document.createElement('canvas'); c.width=400;c.height=100; const cx=c.getContext('2d');
        cx.fillStyle='#fff'; cx.fillRect(0,0,400,100); cx.fillStyle='#111827'; cx.font="40px 'Dancing Script', cursive"; cx.fillText(name,10,60);
        return {png:c.toDataURL('image/png'), method:'typed'};
      }
      if(!hasDrawn) return null;
      return {png:canvas.toDataURL('image/png'), method:'drawn'};
    },
    clear(){ ctx.clearRect(0,0,canvas.width,canvas.height); hasDrawn=false; wrap.querySelector('.sigtypeinput').value=''; wrap.querySelector('.sigpreview').textContent=''; }
  };
};
