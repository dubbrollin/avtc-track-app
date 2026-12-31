// Conference names read properly whatever a club calls them, and a results page with nothing in it says so instead of "Loading…" forever.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
const read = (f) => readFileSync(new URL('../' + f, import.meta.url), 'utf8').replace(/\r/g, '');
const hub = read('team-hub.js'), results = read('results.html');
const line = (src, start) => { const l = src.split('\n').find((x) => x.trimStart().startsWith(start)); assert.ok(l, 'missing: ' + start); return l; };

test('conference names: only compass names get "ern", and "Conference" is never doubled', () => {
  const confName = vm.runInNewContext(line(hub, 'const confName=') + '\n;confName');
  assert.equal(confName('East'), 'Eastern Conference');
  assert.equal(confName('West'), 'Western Conference');
  assert.equal(confName('Sample League'), 'Sample League Conference');
  assert.equal(confName('Valley Conference'), 'Valley Conference');
  assert.doesNotMatch(hub, /\+'ern Conference/);
});
test('the team name block starts below the dark banner; only the logo overlaps it', () => {
  assert.doesNotMatch(line(hub, '.thp .hero .body{'), /margin-top:-/);
  assert.match(line(hub, '.thp .hero .logo{'), /margin-top:-/);
});

function page(state) {
  const els = {}, $ = (id) => (els[id] ??= { innerHTML: '', textContent: '', value: '', checked: false });
  const w = { $, mode: 'meet', allResults: [], seasonBest: [], resultsLoaded: false, resultsFailed: false, lastGroups: [], meets: [],
    localDay: () => '2026-12-30', curSeason: () => 2027, liveMeets: () => [], dayOf: (m) => m.meet_date, meetCard: () => '', selYears: () => new Set(), isLiveMeet: () => false, ...state };
  const from = results.indexOf('function emptyNote('), fn = (name) => { const s = results.indexOf('function ' + name + '('); assert.ok(s > 0, name); return results.slice(s, results.indexOf('\n}', s) + 2); };
  assert.ok(from > 0, 'emptyNote is missing');
  vm.runInNewContext([line(results, 'function emptyNote('), fn('renderLiveList'), fn('renderMeetList')].join('\n') + '\n;mode==="live"?renderLiveList():renderMeetList();', w);
  return els.list.innerHTML;
}
test('Loading… shows only until the results have arrived', () => {
  assert.match(page({}), /Loading…/);
  assert.match(page({ resultsLoaded: true }), /No results yet/);
  assert.match(page({ mode: 'live' }), /Loading…/);
  assert.match(page({ mode: 'live', resultsLoaded: true }), /No meet is going on right now/);
});
test('a failed load says so, and does not claim there are no results', () => {
  for (const mode of ['meet', 'live']) { const h = page({ mode, resultsLoaded: true, resultsFailed: true }); assert.match(h, /could not be loaded/i); assert.doesNotMatch(h, /No results yet|Loading/); }
});
test('the records tab can open when a club has records but no results', () => {
  const body = results.slice(results.indexOf('function render(){'), results.indexOf('populateEventFilter();', results.indexOf('function render(){')));
  assert.match(body, /mode!=='records'/);
});
