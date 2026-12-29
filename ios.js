// Inside our own iPhone app (a native shell that shows these pages): what the page does differently there.
// Loaded first on every page. On the website and in the Android app window.IN_IOS is false and nothing here changes anything.
// The shell adds window.WLApp before any page script runs. That only decides what is shown; the server never trusts it.
(function () {
  var W = window.WLApp, IN = window.IN_IOS = !!(W && W.platform === 'ios' && typeof W.call === 'function');
  var root = document.documentElement;
  if (IN) root.classList.add('in-ios');
  var css = document.createElement('style');
  // .no-ios = website and Android only (install steps, Google Play). .ios-only = iPhone app only.
  // .uses-google = wording about Google sign-in, hidden everywhere when this app has Google switched off.
  css.textContent = '.in-ios .no-ios,html:not(.in-ios) .ios-only,.no-google .uses-google{display:none!important}' +
    '.wl-apple{display:flex;align-items:center;justify-content:center;gap:8px;min-height:44px;background:#000!important;color:#fff!important;border:1px solid #000!important}' +
    '.wl-apple svg{width:18px;height:18px;flex:none}.wl-note{font-size:12px;line-height:1.4;color:#5b6878;margin:6px 0 10px}';
  (document.head || root).appendChild(css);

  // One call to the iPhone app. A failed call rejects with cancelled, denied, unavailable or failed.
  window.iosCall = function (type, payload) { return IN ? W.call(type, payload || {}) : Promise.reject(new Error('unavailable')); };

  // Is Google sign-in switched on for this app? (Apple is offered exactly where Google is.)
  window.wlGoogleOn = function () { return (window.APP_CONFIG || {}).GOOGLE_SIGN_IN !== false; };
  document.addEventListener('DOMContentLoaded', function () { if (!window.wlGoogleOn()) root.classList.add('no-google'); });

  /* ---------- sign in with Google or Apple inside the app ---------- */
  function hex(bytes) { return Array.prototype.map.call(new Uint8Array(bytes), function (b) { return ('0' + b.toString(16)).slice(-2); }).join(''); }
  // The page keeps the raw nonce; Apple gets its SHA-256 and puts that in the token; the server hashes the raw one and compares.
  async function appleAsk() {
    var raw = hex(crypto.getRandomValues(new Uint8Array(32)));
    var hash = hex(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(raw)));
    var res = await window.iosCall('appleSignIn', { nonce: hash });
    return Object.assign({ raw: raw }, res);
  }
  // A fresh one-time code, so the server can end Sign in with Apple when an account is deleted.
  window.wlAppleCode = async function () { return (await appleAsk()).authorizationCode || null; };

  async function google(sb) {
    var home = W.scheme + '://auth';
    var r = await sb.auth.signInWithOAuth({ provider: 'google', options: { redirectTo: home, skipBrowserRedirect: true } });
    if (r.error) throw r.error;
    var back = (await window.iosCall('webAuth', { url: r.data.url })).callbackUrl || '';
    if (back !== home && !/^[/?#]/.test(back.slice(home.length)) || back.indexOf(home) !== 0) throw new Error('failed');
    var cut = back.indexOf('#'), q = back.indexOf('?');
    var hash = new URLSearchParams(cut < 0 ? '' : back.slice(cut + 1));
    var query = new URLSearchParams(q < 0 || (cut >= 0 && q > cut) ? '' : back.slice(q + 1, cut < 0 ? undefined : cut));
    var get = function (k) { return hash.get(k) || query.get(k); };
    if (get('error') || get('error_description')) throw new Error(get('error') === 'access_denied' && !/banned/i.test(get('error_description') || '') ? 'cancelled' : get('error_description') || get('error'));
    if (get('code')) return sb.auth.exchangeCodeForSession(get('code'));
    if (get('access_token') && get('refresh_token')) return sb.auth.setSession({ access_token: get('access_token'), refresh_token: get('refresh_token') });
    throw new Error('failed');
  }
  async function apple(sb) {
    var a = await appleAsk();
    var r = await sb.auth.signInWithIdToken({ provider: 'apple', token: a.identityToken, nonce: a.raw });
    var s = r.data && r.data.session, C = window.APP_CONFIG || {};
    // Apple gives the name once, on the very first sign-in. keepalive: the page may already be moving to the dashboard.
    if (!r.error && s && a.fullName && !(s.user.user_metadata || {}).full_name) {
      fetch(C.SUPABASE_URL + '/auth/v1/user', { method: 'PUT', keepalive: true, body: JSON.stringify({ data: { full_name: String(a.fullName).slice(0, 120) } }),
        headers: { 'Content-Type': 'application/json', apikey: C.SUPABASE_ANON_KEY, Authorization: 'Bearer ' + s.access_token } }).catch(function () {});
    }
    return r;
  }
  // Signs in on this page. The page then carries on exactly as after a password sign-in (its own onAuthStateChange).
  // Returns {} when signed in, {cancelled:true} when they closed the window, or {error:'words to show'}.
  window.wlSignIn = async function (sb, provider) {
    try {
      var r = await (provider === 'apple' ? apple(sb) : google(sb));
      if (r && r.error) throw r.error;
      return {};
    } catch (e) {
      var m = String((e && e.message) || e);
      if (m === 'cancelled') return { cancelled: true };
      if (/banned/i.test(m)) return { error: window.WL_CLOSED };
      if (m === 'unavailable' || m === 'denied') return { error: (provider === 'apple' ? 'Sign in with Apple' : 'Google sign-in') + " isn't available on this phone right now. Use your email and password instead." };
      if (m === 'failed') return { error: 'That sign-in did not finish. Please try again.' };
      return { error: /fetch|network|load failed/i.test(m) ? "Can't reach the server. Check your internet connection and try again." : m };
    }
  };
  window.WL_CLOSED = 'This account is closed because we were asked to delete it. Changed your mind? Write to apps@warnerlegacyholdings.com.';

  // In the iPhone app: puts "Sign in with Apple" above a Google button, or hides the Google button when Google is off.
  window.wlSignInButtons = function (googleBtn, run) {
    if (!googleBtn) return null;
    if (!window.wlGoogleOn()) { googleBtn.style.display = 'none'; return null; }   // website and Android too
    if (!IN) return null;
    var b = document.createElement('button'); b.type = 'button';
    b.className = googleBtn.className.replace(/\bbg-white\b|\bborder\b/g, '') + ' wl-apple';
    b.innerHTML = '<svg viewBox="0 0 24 24" fill="#fff" aria-hidden="true"><path d="M17.05 12.54c-.03-2.7 2.2-4 2.3-4.06-1.26-1.84-3.21-2.09-3.9-2.12-1.66-.17-3.24.98-4.08.98-.84 0-2.14-.96-3.52-.93-1.81.03-3.48 1.05-4.41 2.67-1.88 3.26-.48 8.1 1.35 10.75.9 1.3 1.97 2.75 3.37 2.7 1.35-.06 1.86-.87 3.5-.87 1.63 0 2.09.87 3.52.85 1.45-.03 2.37-1.32 3.26-2.63 1.03-1.5 1.45-2.96 1.47-3.04-.03-.01-2.82-1.08-2.86-4.3ZM14.37 4.6c.74-.9 1.25-2.15 1.11-3.4-1.07.05-2.37.72-3.14 1.62-.69.8-1.3 2.07-1.13 3.29 1.19.09 2.41-.61 3.16-1.51Z"/></svg>Sign in with Apple';
    b.onclick = function () { run('apple'); };
    var note = document.createElement('p'); note.className = 'wl-note';
    note.textContent = "Use the same email your league has for you. If you pick Hide My Email, your registrations won't show up on their own.";
    googleBtn.parentNode.insertBefore(b, googleBtn); googleBtn.parentNode.insertBefore(note, googleBtn);
    googleBtn.style.minHeight = '44px';
    return b;
  };

  /* ---------- alerts on this iPhone ---------- */
  // The phone has one address (token). It is saved with the same database function as every other device.
  var MARK = 'wl_push:', KEY = function () { return MARK + ((window.ORG && window.ORG.code) || 'app'); };
  function mark(v) { try { if (v === undefined) return JSON.parse(localStorage.getItem(KEY()) || 'null'); if (v === null) localStorage.removeItem(KEY()); else localStorage.setItem(KEY(), JSON.stringify(v)); } catch (e) { return null; } }
  function marks() { try { return Object.keys(localStorage).filter(function (k) { return k.indexOf(MARK) === 0; }); } catch (e) { return []; } }
  var at = function (token) { return 'https://api.push.apple.com/3/device/' + String(token).toLowerCase(); };
  async function uid(sb) { var r = await sb.auth.getSession(); return r.data && r.data.session ? r.data.session.user.id : null; }
  async function save(sb, d) {
    var r = await sb.rpc('msg_push_subscribe', { p_endpoint: at(d.token), p_p256dh: 'apns', p_auth: d.environment === 'sandbox' ? 'sandbox' : 'production', p_device: 'iPhone app' });
    if (r.error) throw r.error;
    mark({ token: d.token, user: await uid(sb) });
  }
  window.wlPush = {
    // 'on' | 'off' | 'blocked' | 'unsupported'. Also saves the phone again if Apple gave it a new address.
    state: async function (sb) {
      try {
        var s = await window.iosCall('pushStatus'), m = mark();
        if (s.status === 'blocked') return 'blocked';
        if (s.status !== 'on' || !m || m.user !== await uid(sb)) return 'off';
        if (s.token && s.token !== m.token) { await save(sb, s); await sb.rpc('msg_push_unsubscribe', { p_endpoint: at(m.token) }); m = mark(); }
        var r = await sb.from('msg_push_subs').select('endpoint').eq('endpoint', at(m.token)).maybeSingle();
        return r.error || r.data ? 'on' : 'off';   // the server drops a phone Apple says is gone
      } catch (e) { return 'unsupported'; }
    },
    on: async function (sb) {
      var d; try { d = await window.iosCall('pushOn'); } catch (e) {
        throw new Error(e.message === 'denied' ? 'Notifications are off for this app. Turn them on in iPhone Settings, Notifications, then try again.' : 'Notifications could not be turned on. Please try again.'); }
      await save(sb, d);
    },
    off: async function (sb) {
      var m = mark(); if (m) { var r = await sb.rpc('msg_push_unsubscribe', { p_endpoint: at(m.token) }); if (r.error) throw r.error; }
      mark(null); if (!marks().length) await window.iosCall('pushOff').catch(function () {});
    },
    // The account is going: forget this phone everywhere (the server has already dropped its rows).
    forget: function () { marks().forEach(function (k) { try { localStorage.removeItem(k); } catch (e) {} }); return IN ? window.iosCall('pushOff').catch(function () {}) : Promise.resolve(); }
  };
})();
