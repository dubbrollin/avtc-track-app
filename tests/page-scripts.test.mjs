// Every page's own script must at least parse: one stray apostrophe blanks a whole page.
import test from 'node:test';
import assert from 'node:assert';
import fs from 'node:fs';
const root = new URL('../', import.meta.url);
for (const f of fs.readdirSync(root).filter(f => /\.(html|js)$/.test(f))) {
  test('script parses: ' + f, () => {
    const s = fs.readFileSync(new URL(f, root), 'utf8');
    const parts = f.endsWith('.js') ? [s] : [...s.matchAll(/<script(?![^>]*\bsrc=)([^>]*)>([\s\S]*?)<\/script>/g)]
      .filter(m => !/type=["'](module|application\/ld\+json|text\/template)/.test(m[1])).map(m => m[2]);
    for (const p of parts) assert.doesNotThrow(() => new Function(p));
  });
}
