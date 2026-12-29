// The "Get the app" box names both stores: Google Play as a link, the App Store as "Coming soon" until its link is set.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
const code = readFileSync(new URL('../theme.js', import.meta.url), 'utf8');
const PLAY = 'https://play.google.com/store/apps/details?id=x', APPLE = 'https://apps.apple.com/app/x';
const IPHONE = 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)', ANDROID = 'Mozilla/5.0 (Linux; Android 15)', PC = 'Mozilla/5.0 (Windows NT 10.0)';
function box(ua, cfg, extra = {}) {
  const el = () => ({ style: {}, appendChild() {}, insertBefore() {}, querySelector: () => null, querySelectorAll: () => [], setAttribute() {}, classList: { add() {}, remove() {}, toggle() {} }, addEventListener() {} });
  const app = { ...el(), hidden: true, innerHTML: '' }, store = { getItem: () => null, setItem() {}, removeItem() {} };
  const document = { ...el(), readyState: 'complete', referrer: '', head: el(), body: el(), documentElement: el(), createElement: el, getElementById: (id) => (id === 'getApp' ? app : null) };
  const w = { document, APP_CONFIG: cfg, navigator: { userAgent: ua, platform: '', maxTouchPoints: 0 }, location: { host: 'h', search: '', pathname: '/home.html', href: 'https://h/' }, sessionStorage: store, localStorage: store, matchMedia: () => ({ matches: false, addEventListener() {} }), addEventListener() {}, setTimeout() {}, clearTimeout() {}, setInterval() {}, requestAnimationFrame() {}, console, URL, ...extra };
  w.window = w;
  try { vm.runInNewContext(code, w); } catch (e) { if (!app.innerHTML && !app.hidden) throw e; }
  return app;
}
test('iPhone and computer: Google Play link plus App Store coming soon, and the add-to-phone steps stay', () => {
  for (const ua of [IPHONE, PC]) { const h = box(ua, { PLAY_STORE_URL: PLAY }).innerHTML; assert.ok(h.includes('href="' + PLAY + '"')); assert.match(h, /Coming soon/); assert.match(h, /App Store/); assert.match(h, /data-steps/); }
});
test('Android: one Google Play button, App Store coming soon', () => {
  const h = box(ANDROID, { PLAY_STORE_URL: PLAY }).innerHTML;
  assert.equal(h.split(PLAY).length - 1, 1); assert.match(h, /Get it on Google Play/); assert.match(h, /Coming soon/);
});
test('once the App Store link is set it is a real button and "Coming soon" is gone', () => {
  for (const ua of [IPHONE, ANDROID, PC]) { const h = box(ua, { PLAY_STORE_URL: PLAY, APP_STORE_URL: APPLE }).innerHTML; assert.equal(h.split(APPLE).length - 1, 1); assert.doesNotMatch(h, /Coming soon/i); }
});
test('hidden inside the iPhone app', () => { const b = box(IPHONE, { PLAY_STORE_URL: PLAY }, { IN_IOS: true }); assert.equal(b.hidden, true); assert.equal(b.innerHTML, ''); });
