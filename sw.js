// Service worker for the installable app. Pages and app files open from the saved copy straight away and are refreshed
// in the background; a new release (new VERSION) saves the whole set fresh and the page offers a one-tap refresh.
// Supabase (all app data, sign-in, uploads) is never cached â€” it always goes straight to the network.
var VERSION = 'vyc-app-120';
var SHELL = ['./', 'home.html', 'ios.js', 'delete-account.html', 'index.html', 'parent.html', 'coach.html', 'entries.html', 'results.html', 'labels.html', 'labels.js', 'staging.html', 'staging.js', 'calls.html', 'callboard.html', 'callboard.js', 'schedule.html', 'team.html', 'vus.html', 'howto.html', 'faq.html', 'team-hub.js',
  'tw.css', 'dialog.js', 'theme.css', 'theme.js', 'config.js', 'shared.js', 'events.js', 'logo.png', 'manifest.webmanifest',
  'admin.html', 'meets-admin.html', 'pay.html', 'messenger.js', 'imports.js', 'league-records.js', 'live-connect.js', 'livestream.js', 'payments.js', 'pdf.js', 'results.js', 'team-admin-panels.js', 'icons/favicon-32.png', 'img/staging-field.jpg', 'img/staging-heats.jpg', 'img/staging-track.jpg',
  'icons/icon-192.png', 'icons/apple-touch-icon.png'];
var CDN = ['cdn.tailwindcss.com', 'cdn.jsdelivr.net', 'cdnjs.cloudflare.com', 'fonts.googleapis.com', 'fonts.gstatic.com'];

self.addEventListener('install', function (e) {
  e.waitUntil(caches.open(VERSION).then(function (c) {
    return Promise.all(SHELL.map(function (u) { return c.add(new Request(u, { cache: 'reload' })).catch(function () {}); }));
  }).then(function () { return self.skipWaiting(); }));
});

self.addEventListener('activate', function (e) {
  e.waitUntil(caches.keys().then(function (keys) {
    return Promise.all(keys.filter(function (k) { return k !== VERSION; }).map(function (k) { return caches.delete(k); }));
  }).then(function () { return self.clients.claim(); }));
});

self.addEventListener('fetch', function (e) {
  var req = e.request;
  if (req.method !== 'GET') return;
  var url = new URL(req.url);
  // On the server (vycregistration.avyouthathletics.org) app data, sign-in, uploads, live updates and functions share this address: never cache them.
  if (url.origin === self.location.origin && /^\/(rest|auth|storage|realtime|functions)\/v1\//.test(url.pathname)) return;
  // Same-site pages and files: the saved copy opens at once, so a weak signal at a meet never leaves a blank screen,
  // and a fresh copy is fetched in the background for next time. Saved by address without the ?part, because pages read
  // that part themselves (coach.html?club=a and ?club=b are the same file). With nothing saved yet, wait for the network,
  // and fall back to Home when there is none. Each release bumps VERSION, which saves the whole new set in one go.
  if (url.origin === self.location.origin) {
    var key = url.origin + url.pathname;
    e.respondWith(caches.open(VERSION).then(function (c) {
      return c.match(key).then(function (hit) {
        var net = fetch(req, { cache: 'no-cache' }).then(function (res) {
          if (res && res.ok && !res.redirected) c.put(key, res.clone());
          return res;
        });
        if (hit) { e.waitUntil(net.catch(function () {})); return hit; }
        return net.catch(function () {
          return req.mode === 'navigate' ? c.match(url.origin + '/home.html') : Response.error();
        });
      });
    }));
    return;
  }

  // Pinned CDN libraries and fonts: saved copy first (they never change), refreshed in the background.
  if (CDN.indexOf(url.hostname) !== -1) {
    e.respondWith(caches.open(VERSION).then(function (c) {
      return c.match(req).then(function (hit) {
        var net = fetch(req).then(function (res) { if (res && (res.ok || res.type === 'opaque')) c.put(req, res.clone()); return res; })
          .catch(function (err) { if (hit) return hit; throw err; });
        return hit || net;
      });
    }));
  }
  // Everything else (Supabase, Stripe, mapsâ€¦) is left alone.
});

// App notifications: the msg-notify server function pushes { title, body, url, tag } for a new team message.
self.addEventListener('push', function (e) {
  var d = {}; try { d = e.data ? e.data.json() : {}; } catch (err) { d = { body: e.data && e.data.text() }; }
  e.waitUntil(self.registration.showNotification(d.title || 'VYC Track & Field', {
    body: d.body || 'You have a new team message.', icon: 'icons/icon-192.png', badge: 'icons/icon-192.png',
    tag: d.tag || 'vyc-msg', renotify: true, data: { url: d.url || 'home.html' }
  }));
});
// Tapping the notification opens (or focuses) the app on the messages.
self.addEventListener('notificationclick', function (e) {
  e.notification.close();
  var url = new URL((e.notification.data && e.notification.data.url) || 'home.html', self.location.href).href;
  e.waitUntil(self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(function (list) {
    for (var i = 0; i < list.length; i++) { if (list[i].url.indexOf(self.location.origin) === 0 && 'focus' in list[i]) { list[i].navigate(url); return list[i].focus(); } }
    return self.clients.openWindow(url);
  }));
});
