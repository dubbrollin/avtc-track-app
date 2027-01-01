// node --test tests/*.test.mjs
// The parent Call Board page against a stand-in database and page, and: nothing sends calls to phones any more.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';

const read=f=>fs.readFileSync(new URL('../'+f,import.meta.url),'utf8');
const script=read('callboard.html').match(/<script>([\s\S]*?)<\/script>/)[1];
const LIBS=['staging.js','callboard.js'];
const tick=()=>new Promise(r=>setTimeout(r,5));

// the event list is asked for apart from the calls
const EVENTS={ rules:{}, schedule:[], events:[
  { code:'100', name:'100m Dash', division:'Gremlin', gender:'Girl', is_relay:false, is_field:false, event_number:97, yours:['Maya'], age_group:['Maya'] },
  { code:'200', name:'200m Dash', division:'Gremlin', gender:'Girl', is_relay:false, is_field:false, event_number:98, yours:['Maya'], age_group:['Maya'] },
  { code:'LJ', name:'Long Jump', division:'Gremlin', gender:'Boy', is_relay:false, is_field:true, event_number:82, yours:[], age_group:['Jo'] } ] };
async function open(search, rpc, events=()=>ok(EVENTS)){
  const els={}, calls=[], gone=[], timers=[];
  const el=id=>els[id]??={id, textContent:'', innerHTML:'', className:'', href:'', hidden:true,
    classList:{ add(){ els[id].hidden=true; }, remove(){ els[id].hidden=false; }, toggle(_c,on){ els[id].hidden=on; } },
    querySelectorAll:()=>[], insertAdjacentHTML(_w,h){ this.innerHTML+=h; }};
  let onAuth;
  const client={ auth:{ onAuthStateChange(cb){ onAuth=cb; } }, rpc(fn,args){ calls.push([fn,args]); return Promise.resolve(fn==='call_board_events'?events():rpc(fn,args)); } };
  const ctx={ URLSearchParams, encodeURIComponent, scrollBy(){}, setInterval:(f,ms)=>timers.push([f,ms]), console,
    document:{ hidden:false, getElementById:el, addEventListener(){} },
    location:{ search, replace:u=>gone.push(u) }, supabase:{ createClient:()=>client }, ORG:{ code:'club-x' }, eventsReady:Promise.resolve(), STANDARD_EVENTS:STD, DIVISIONS:['Gremlin','Bantam'].map(name=>({name})), DIV_KEY:{Gremlin:'G',Bantam:'B'} };
  ctx.window=Object.assign(ctx,{ APP_CONFIG:{}, addEventListener(){}, mountLoginWidget(){} });
  vm.createContext(ctx); for(const f of LIBS) vm.runInContext(read(f),ctx); vm.runInContext(script,ctx);
  await onAuth('SIGNED_IN',{ user:{ id:'u1' } }); await tick();
  return { el, calls, gone, timers };
}
const meet=(id,o={})=>({ id, name:'Meet '+id, meet_date:'2027-04-10', is_practice:false, is_today:false, athletes:['Maya'], ...o });
const STD=[{code:'100',name:'100m Dash',divs:'G B'},{code:'200',name:'200m Dash',divs:'G B'},{code:'LJ',name:'Long Jump',divs:'G B',field:true}];
const now=()=>new Date().toISOString();
const board=o=>({ meet:{ name:'League <b>3</b>', date:'2027-04-10', is_practice:false, is_today:true, athletes:['Maya','Jo'] }, paused_at:null,
  calls:[ { id:'2', at:now(), label:'Final call', level:3, source:'staging', ev:'82', title:'Gremlin Boys Long Jump', event_code:'LJ', is_relay:false, groups:[{division:'Gremlin',gender:'Boy'}], yours:[], age_group:['Jo'] },
          { id:'1', at:now(), label:'1st call', level:1, source:'staging', ev:'97', title:'Gremlin Girls 100m Dash', event_code:'100', is_relay:false, groups:[{division:'Gremlin',gender:'Girl'}], yours:['Maya'], age_group:['Maya'] } ], ...o });
const ok=data=>({ data, error:null });

test('meet day goes straight to that board',async()=>{
  const today=new Date().toLocaleDateString('en-CA',{ timeZone:'America/Los_Angeles' });
  const p=await open('',()=>ok([meet('a',{ meet_date:today }),meet('b'),meet('p',{ meet_date:today, is_practice:true })])); assert.deepEqual(p.gone,['callboard.html?meet=a']);
});
test('no meets says why',async()=>{ const p=await open('',()=>ok([])); assert.match(p.el('meetList').innerHTML,/No meets for your athletes/); });
// one event's row, by its title
const ROW={ 'Girls 100m Dash':'100_Gremlin_Girl', 'Girls 200m Dash':'200_Gremlin_Girl', 'Boys Long Jump':'LJ_Gremlin_Boy' };
const box=(h,title)=>h.split('<div class="ev').find(x=>x.includes(`id="ev-${ROW[title]}`));
test('running events on one side, field events on the other, in running order under each race',async()=>{
  const p=await open('?meet=a',()=>ok(board())), h=p.el('calls').innerHTML;
  assert.deepEqual(p.calls.map(c=>c[0]).sort(),['call_board','call_board_events']); assert.ok(p.calls.every(c=>c[1].p_meet==='a'));
  const [run,field]=h.split('<section').slice(1), at=x=>run.indexOf(x);
  assert.match(run,/Running events/); assert.ok(at('100m Dash</h3>')<at(ROW['Girls 100m Dash'])&&at(ROW['Girls 100m Dash'])<at('200m Dash</h3>')&&at('200m Dash</h3>')<at(ROW['Girls 200m Dash'])); assert.doesNotMatch(run,/Long Jump/);
  assert.match(field,/Field events/); assert.match(field,/Long Jump<\/h3>/); assert.match(box(field,'Boys Long Jump'),/Gremlin Boys/);
  assert.equal(p.el('meetTitle').textContent,'League <b>3</b>'); assert.match(p.el('meetSub').textContent,/your athletes: Maya and Jo/);
  assert.equal(p.el('paused').hidden,true); assert.deepEqual(p.timers.map(t=>t[1]),[5000]);
});
test('each race is named once, above its divisions',async()=>{
  const two={ ...EVENTS, events:[...EVENTS.events,{ ...EVENTS.events[0], gender:'Boy', event_number:96, yours:[] }] };
  const h=(await open('?meet=a',()=>ok(board()),()=>ok(two))).el('calls').innerHTML; assert.equal(h.split('100m Dash</h3>').length,2); assert.match(h,/id="ev-100_Gremlin_Boy/);
});
test('on one line under each event: 1st, 2nd and 3rd call, with the time once called',async()=>{
  const h=(await open('?meet=a',()=>ok(board()))).el('calls').innerHTML;
  const lines=t=>[...box(h,t).matchAll(/<span class="cl( on)?">(\w+)<i class="sr"> call: (not yet)?<\/i>(?:<b>(\d+:\d\d)<\/b>)?<\/span>/g)].map(m=>[m[2],m[1]&&m[4]&&!m[3]?'time':!m[1]&&!m[4]&&m[3]?'-':'mixed']);
  assert.deepEqual(lines('Girls 100m Dash'),[['1st','time'],['2nd','-'],['3rd','-']]);
  assert.deepEqual(lines('Girls 200m Dash'),[['1st','-'],['2nd','-'],['3rd','-']]);
  assert.deepEqual(lines('Boys Long Jump'),[['1st','-'],['2nd','-'],['3rd','time']]);
});
test('own athlete in blue; told to report only once the event is called',async()=>{
  const h=(await open('?meet=a',()=>ok(board()))).el('calls').innerHTML;
  assert.match(box(h,'Girls 100m Dash'),/^ yours/); assert.match(box(h,'Girls 100m Dash'),/Maya is in this event\. Report to the staging area\./);
  assert.match(box(h,'Girls 200m Dash'),/Maya is in this event\./); assert.doesNotMatch(box(h,'Girls 200m Dash'),/Report to/);
  assert.match(box(h,'Boys Long Jump'),/^ recent/); assert.match(box(h,'Boys Long Jump'),/Jo's age group/);
});
test('Called now lists the last 10 minutes only, newest first, and links to the event',async()=>{
  const b=board(); b.calls[1].at=new Date(Date.now()-11*60000).toISOString();
  const p=await open('?meet=a',()=>ok(b)), n=p.el('now').innerHTML;
  assert.match(n,/Called now/); assert.match(n,/Long Jump/); assert.doesNotMatch(n,/100m/);
  const id=n.match(/href="#([^"]+)"/)[1]; assert.ok(box(p.el('calls').innerHTML,'Boys Long Jump').includes(`id="${id}"`));
});
test('words from the database are escaped',async()=>{
  const ev={ ...EVENTS, events:[{ code:'X', name:'<img src=x>', division:'Gremlin', gender:'Girl', is_relay:false, is_field:false, event_number:1, yours:['<i>M'], age_group:[] }] };
  const h=(await open('?meet=a',()=>ok(board({ calls:[] })),()=>ok(ev))).el('calls').innerHTML; assert.doesNotMatch(h,/<img|<i>/); assert.match(h,/&lt;img/);
});
test('a paused meet says so; before any call every event shows "not yet"',async()=>{
  const p=await open('?meet=a',()=>ok(board({ paused_at:now(), calls:[] })));
  assert.match(p.el('paused').textContent,/paused since/); assert.match(p.el('calls').innerHTML,/200m Dash/); assert.equal(p.el('now').innerHTML,'');
});
test('the event list is asked for about once a minute, the calls every time',async()=>{
  const p=await open('?meet=a',()=>ok(board())); await p.timers[0][0](); await p.timers[0][0]();
  assert.equal(p.calls.filter(c=>c[0]==='call_board').length,3); assert.equal(p.calls.filter(c=>c[0]==='call_board_events').length,1);
});
test('the event list failing is no connection, and it is asked for again',async()=>{
  let off=true; const p=await open('?meet=a',()=>ok(board()),()=>off?{ data:null, error:{ message:'TypeError: Failed to fetch' } }:ok(EVENTS));
  assert.match(p.el('status').textContent,/No connection/); off=false; await p.timers[0][0](); await tick(); assert.match(p.el('calls').innerHTML,/200m Dash/);
});
test('a meet that is not yours is refused',async()=>{
  const p=await open('?meet=z',()=>({ data:null, error:{ code:'42501', message:'This call board is for families with an athlete at the meet.' } }));
  assert.equal(p.el('board').hidden,true); assert.match(p.el('msg').innerHTML,/families with an athlete/);
});
test('losing signal keeps the last calls and says how old they are',async()=>{
  let off=false; const p=await open('?meet=a',()=>off?{ data:null, error:{ message:'TypeError: Failed to fetch' } }:ok(board()));
  off=true; await p.timers[0][0](); await tick();
  assert.match(p.el('status').textContent,/No connection\. This list is from .*Listen for the announcer/); assert.match(p.el('calls').innerHTML,/100m Dash/);
});

test('the board is saved for the installed app',()=>{ for(const f of ['callboard.html','callboard.js']) assert.ok(read('sw.js').includes(`'${f}'`),f); });
