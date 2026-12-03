// Meet-day pages must be reachable from the menu on every page that has one.
import test from 'node:test';
import assert from 'node:assert';
import fs from 'node:fs';
const root = new URL('../', import.meta.url);
for (const f of fs.readdirSync(root).filter(f => f.endsWith('.html'))) {
  const nav = fs.readFileSync(new URL(f, root), 'utf8').match(/<header class="topnav">[\s\S]*?<nav>([\s\S]*?)<\/nav>/);
  if (!nav || !nav[1].includes('href="home.html"')) continue;
  test('menu has the meet pages: ' + f, () => {
    for (const h of ['entries.html', 'staging.html', 'callboard.html'])
      assert.equal(nav[1].split('href="' + h + '"').length - 1, 1, h);
  });
}
