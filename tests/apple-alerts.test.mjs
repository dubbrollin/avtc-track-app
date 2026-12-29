// Alerts to the iPhone app (_shared/apple.ts), against a pretend Apple server on this computer that speaks HTTP/2.
import test from 'node:test';
import assert from 'node:assert';
import http2 from 'node:http2';
import { generateKeyPairSync, createPublicKey, verify } from 'node:crypto';
import { sendApple, revokeApple, isAppleRow, appleAlertsReady, keyBytes } from '../supabase/functions/_shared/apple.ts';

const pair = generateKeyPairSync('ec', { namedCurve: 'P-256' });
const p8 = pair.privateKey.export({ type: 'pkcs8', format: 'pem' });
const pub = createPublicKey(pair.privateKey);
const settings = { APNS_KEY_ID: 'KEY1', APNS_TEAM_ID: 'TEAM1', APNS_PRIVATE_KEY: p8, APNS_TOPIC: 'com.example.app',
  APPLE_SIGNIN_KEY_ID: 'KEY2', APPLE_TEAM_ID: 'TEAM1', APPLE_SIGNIN_PRIVATE_KEY: Buffer.from(p8).toString('base64') };
const env = n => settings[n];
const device = 'ab'.repeat(32);
const row = (o = {}) => ({ endpoint: 'https://api.push.apple.com/3/device/' + device, p256dh: 'apns', auth: 'production', ...o });
const alert = { title: 'Announcements', body: 'Coach: practice is at 5', url: 'https://x.test/messages.html', tag: 'msg-1' };
const read = jwt => { const [h, b, s] = jwt.split('.'); assert.ok(verify('sha256', Buffer.from(h + '.' + b), { key: pub, dsaEncoding: 'ieee-p1363' }, Buffer.from(s, 'base64url')), 'signature'); return [h, b].map(x => JSON.parse(Buffer.from(x, 'base64url'))); };

// the pretend Apple
let answers = [], seen = [];
const server = http2.createServer();
server.on('stream', (stream, headers) => { let body = ''; stream.on('data', d => body += d); stream.on('end', () => {
  seen.push({ headers, body }); const [status, json] = answers.shift() || [200, null];
  stream.respond({ ':status': status, 'content-type': 'application/json' }); stream.end(json ? JSON.stringify(json) : ''); }); });
await new Promise(r => server.listen(0, '127.0.0.1', r));
const base = 'http://127.0.0.1:' + server.address().port;
const session = http2.connect(base);
const h2fetch = (url, init) => new Promise((ok, no) => { const u = new URL(url), req = session.request({ ':method': init.method, ':path': u.pathname, ...init.headers });
  let status = 0, out = ''; req.on('response', h => status = h[':status']); req.on('data', d => out += d); req.on('error', no); req.on('end', () => ok(new Response(out || null, { status }))); req.end(init.body); });
const t = { fetch: h2fetch, hosts: { production: base, sandbox: base }, env };
test.after(() => { session.close(); server.close(); });
const go = (r, ...a) => { answers = a; seen = []; return sendApple(r, alert, 900, t); };

test('sends the alert the way Apple wants it', async () => {
  assert.equal(await go(row()), 'ok');
  const { headers: h, body } = seen[0];
  assert.equal(h[':path'], '/3/device/' + device);
  assert.equal(h['apns-topic'], 'com.example.app'); assert.equal(h['apns-push-type'], 'alert'); assert.equal(h['apns-priority'], '10');
  assert.deepEqual(JSON.parse(body), { aps: { alert: { title: alert.title, body: alert.body }, sound: 'default', 'thread-id': 'msg-1' }, url: alert.url });
  const [head, claims] = read(h.authorization.replace('bearer ', ''));
  assert.deepEqual(head, { alg: 'ES256', kid: 'KEY1' }); assert.equal(claims.iss, 'TEAM1'); assert.ok(Math.abs(claims.iat - Date.now() / 1000) < 60);
});
test('uses one token for many alerts, and a new one after 40 minutes', async () => {
  await go(row()); const first = seen[0].headers.authorization; await go(row()); assert.equal(seen[0].headers.authorization, first);
  const real = Date.now; Date.now = () => real() + 41 * 60e3; try { await go(row()); } finally { Date.now = real; }
  assert.notEqual(seen[0].headers.authorization, first);
});
test('knows when a phone is gone and when to try again later', async () => {
  assert.equal(await go(row(), [410, { reason: 'Unregistered' }]), 'gone');
  assert.equal(await go(row(), [400, { reason: 'BadDeviceToken' }]), 'gone');
  assert.equal(await go(row(), [400, { reason: 'DeviceTokenNotForTopic' }]), 'gone');
  assert.equal(await go(row(), [400, { reason: 'BadTopic' }]), 'fail');
  assert.equal(await go(row(), [429, { reason: 'TooManyRequests' }]), 'fail');
  assert.equal(await go(row(), [500, { reason: 'InternalServerError' }]), 'fail');
  assert.equal(await go(row(), [403, { reason: 'ExpiredProviderToken' }], [200, null]), 'ok'); assert.equal(seen.length, 2);
});
test('never contacts any other address', async () => {
  for (const endpoint of ['https://evil.test/3/device/' + device, 'https://api.push.apple.com.evil.test/3/device/' + device, 'https://api.push.apple.com/3/device/../../x', 'http://api.push.apple.com/3/device/' + device,
    'https://api.push.apple.com@evil.test/3/device/' + device, 'https://api.push.apple.com/3/device/' + device + '?x=1', 'https://api.push.apple.com/3/device/' + device + '\n', 'https://api.push.apple.com/3/device/abc']) {
    assert.equal(await go(row({ endpoint })), 'fail', endpoint); assert.equal(seen.length, 0, endpoint); }
});
test('tells iPhone app rows from web ones', () => {
  assert.ok(isAppleRow(row())); assert.ok(isAppleRow(row({ p256dh: 'BKey' })));
  assert.ok(!isAppleRow({ endpoint: 'https://web.push.apple.com/abc', p256dh: 'BKey', auth: 'x' })); assert.ok(!isAppleRow({ endpoint: 'https://fcm.googleapis.com/x', p256dh: 'BKey', auth: 'x' }));
});
test('without Apple settings nothing is sent', async () => {
  seen = []; assert.equal(appleAlertsReady(() => undefined), false);
  assert.equal(await sendApple(row(), alert, 900, { ...t, env: () => undefined }), 'fail'); assert.equal(seen.length, 0);
});
test('reads the key as text, with written-out line breaks, or as base64', () => {
  const want = Buffer.from(keyBytes(p8)).toString('hex');
  assert.equal(Buffer.from(keyBytes(p8.replace(/\n/g, '\\n'))).toString('hex'), want);
  assert.equal(Buffer.from(keyBytes(Buffer.from(p8).toString('base64'))).toString('hex'), want);
});
test('ends Sign in with Apple: code, then token, then revoke', async () => {
  answers = [[200, { refresh_token: 'r1' }], [200, null]]; seen = [];
  assert.equal(await revokeApple('code1', 'com.example.app', { fetch: h2fetch, base, env }), true);
  const [a, b] = seen.map(x => new URLSearchParams(x.body));
  assert.equal(seen[0].headers[':path'], '/auth/token'); assert.equal(a.get('code'), 'code1'); assert.equal(a.get('client_id'), 'com.example.app');
  const [, c] = read(a.get('client_secret')); assert.equal(c.aud, 'https://appleid.apple.com'); assert.equal(c.sub, 'com.example.app');
  assert.equal(seen[1].headers[':path'], '/auth/revoke'); assert.equal(b.get('token'), 'r1');
  answers = [[400, { error: 'invalid_grant' }]]; assert.equal(await revokeApple('bad', 'x', { fetch: h2fetch, base, env }), false);
});
