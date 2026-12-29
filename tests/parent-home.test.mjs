// A parent who signs in lands on their team page, and team news comes first on the Parent Dashboard.
import test from 'node:test';
import assert from 'node:assert';
import fs from 'node:fs';
const root = new URL('../', import.meta.url);
const read = f => fs.readFileSync(new URL(f, root), 'utf8');
const src = read('shared.js').match(/window\.parentHome = async function[\s\S]*?\n};/);
const teams = [{ code: 'AAA' }, { code: 'BBB' }];
const home = async rows => {
  assert.ok(src, 'shared.js has parentHome');
  const window = { leagueReady: Promise.resolve(), VYC_TEAMS: teams, MTM_TEAMS: teams };
  new Function('window', src[0])(window);
  const q = { select: () => q, eq: () => q, order: async () => { if (rows === 'down') throw new Error('offline'); return { data: rows }; } };
  return window.parentHome({ from: () => q }, 'p@example.com');
};
test('newest registration decides the team', async () => assert.equal(await home([{ team_code: 'BBB', status: 'verified' }, { team_code: 'AAA', status: 'verified' }]), 'team.html?team=BBB'));
test('waiting for review still counts', async () => assert.equal(await home([{ team_code: 'AAA', status: 'submitted' }]), 'team.html?team=AAA'));
test('rejected and unknown teams are skipped', async () => assert.equal(await home([{ team_code: 'BBB', status: 'rejected' }, { team_code: 'ZZZ', status: 'verified' }]), 'parent.html'));
test('no athlete yet: Parent Dashboard', async () => assert.equal(await home([]), 'parent.html'));
test('no connection: Parent Dashboard', async () => assert.equal(await home('down'), 'parent.html'));
test('both sign-in pages use it', () => { for (const f of ['home.html', 'parent.html']) assert.match(read(f), /window\.parentHome\(sb,/, f); });
test('team news is moved above the parent cards', () => assert.match(read('team-hub.js'), /if\(ctx\.parentView&&g\('posts'\)\) g\('left'\)\.prepend/));

// Browsers may keep an old script next to a new page, so pages name the exact version of the script they need.
import { createHash } from 'node:crypto';
import { readdirSync } from 'node:fs';
test('pages ask for the current shared.js and team-hub.js', () => {
  for (const js of ['shared.js', 'team-hub.js']) {
    const v = createHash('md5').update(read(js).replace(/\r\n/g, '\n')).digest('hex').slice(0, 8);
    for (const page of readdirSync(new URL('../', import.meta.url)).filter(f => f.endsWith('.html'))) for (const m of read(page).matchAll(new RegExp('src="' + js.replace('.', '\\.') + '([^"]*)"', 'g'))) assert.equal(m[1], '?v=' + v, page + ': set ' + js + '?v=' + v);
  }
});
