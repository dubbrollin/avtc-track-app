// A practice meet can be open (to try Meet Register): families never see it, and only coaches of its teams do.
import test from 'node:test';
import assert from 'node:assert';
import fs from 'node:fs';

const read = f => fs.readFileSync(new URL('../' + f, import.meta.url), 'utf8');
const body = (src, start, lines = 6) => { const a = src.indexOf(start); assert.ok(a >= 0, 'missing ' + start); return src.slice(a).split('\n').slice(0, lines).join('\n'); };

test('Parent Dashboard never lists a practice meet', () => {
  assert.match(body(read('parent.html'), 'async function loadMeets('), /\.eq\('is_practice',false\)/);
});

test('team pages never list a practice meet', () => {
  assert.match(body(read('team-hub.js'), 'async function teamMeets(', 3), /\.eq\('is_practice',false\)/);
});

test('Meet Register shows a practice meet only to admins and coaches of its teams', () => {
  const line = read('entries.html').split('\n').find(l => l.trim().startsWith('meets=(data||[]).filter('));
  assert.ok(line, 'Meet Register filters its meet list');
  const run = (data, myCoachRow) => { const window = { meetHasTeam: (m, c) => { const L = m.team_codes || []; return !L.length || L.includes(c); } };
    return new Function('data', 'myCoachRow', 'window', ['let meets;', line, 'return meets.map(m => m.id);'].join(String.fromCharCode(10)))(data, myCoachRow, window); };
  const data = [{ id: 'real', team_codes: ['A', 'B'] }, { id: 'practice', is_practice: true, team_codes: ['A'] }];
  assert.deepStrictEqual(run(data, { team_code: 'A' }), ['real', 'practice']);
  assert.deepStrictEqual(run(data, { team_code: 'B' }), ['real']);
  assert.deepStrictEqual(run(data, { team_code: 'B', is_admin: true }), ['real', 'practice']);
});
