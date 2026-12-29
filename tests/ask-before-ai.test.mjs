// The AI check reads a birth document only if the family says yes. Runs the real check-dob function with the network replaced.
import test from 'node:test';
import assert from 'node:assert';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';

const read = f => readFileSync(new URL('../' + f, import.meta.url), 'utf8').replace(/\r\n/g, '\n');
const code = stripTypeScriptTypes(read('supabase/functions/check-dob/index.ts').replace(/^import .*$/gm, ''));

async function check(proof_ai_ok) {
  const seen = { opened: 0, sent: [], used: 0, saved: null }; let handler;
  const reg = { id: 'r1', first_name: 'Kid', last_name: 'One', dob: '2016-01-01', proof_path: 'registrations/a.pdf', proof_ai_ok };
  const createClient = () => ({
    rpc: async name => { if (name === 'is_coach') return { data: true }; if (name === 'mtm_use_verification') seen.used++; return { data: true }; },
    from: () => ({
      select: cols => ({ eq: () => ({ single: async () => ({ data: Object.fromEntries(cols.split(',').map(c => [c, reg[c]])) }) }) }),
      update: row => ({ eq: async () => { seen.saved = row; return {}; } }) }),
    storage: { from: () => ({ download: async () => { seen.opened++; return { data: new Blob(['%PDF']) }; } }) },
  });
  const Deno = { serve: h => { handler = h; }, env: { get: k => k } };
  const fetch = async url => { seen.sent.push(url); return new Response(JSON.stringify({ content: [{ type: 'text', text: '{"name":"Kid One","dob":"2016-01-01","confidence":"high"}' }] })); };
  new Function('createClient', 'clubFetch', 'Deno', 'fetch', code)(createClient, () => fetch, Deno, fetch);
  const res = await handler(new Request('http://f', { method: 'POST', headers: { 'x-club': 'zz' }, body: '{"registration_id":"r1"}' }));
  return { ...seen, body: await res.json() };
}

test('no: the document is not opened or sent, no check is used up, and a person is asked to look', async () => {
  const r = await check(false);
  assert.deepEqual([r.opened, r.sent, r.used], [0, [], 0]);
  assert.equal(r.body.status, 'pending'); assert.equal(r.saved.dob_check_status, 'pending'); assert.match(r.saved.dob_check_note, /by eye/);
});
for (const [name, v] of [['yes', true], ['registered before we asked (null)', null]]) test(name + ': the check runs', async () => {
  const r = await check(v);
  assert.equal(r.opened, 1); assert.deepEqual(r.sent, ['https://api.anthropic.com/v1/messages']);
  assert.equal(r.body.status, 'match'); assert.equal(r.saved.dob_check_status, 'match');
});
test('the form picks neither answer, needs one, and saves it', () => {
  const h = read('index.html'), radios = h.match(/<input type="radio" name="proofAi"[^>]*>/g);
  assert.equal(radios.length, 2); assert.ok(!radios.some(r => /checked/.test(r)));
  assert.match(h, /if\(!skipProof&&!proofAi\)/); assert.match(h, /proof_ai_ok:proofAi\?proofAi==='yes':null/);
  assert.match(h.slice(h.indexOf('id="aiAsk"'), h.indexOf('</fieldset>', h.indexOf('id="aiAsk"'))), /Anthropic[^]*privacy\.html/);
});
test('the database, the function and the form agree on the note', () => {
  const sql = read('supabase/2026-12-29-ask-before-ai.sql'), note = read('supabase/functions/check-dob/index.ts').match(/const note = "(The family[^"]*)"/)[1];
  assert.ok(sql.includes(note));
});
