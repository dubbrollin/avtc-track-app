// The Call Board's boxes: every event in running order, with its 1st, 2nd and 3rd call.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
const ctx={window:{}}; vm.createContext(ctx);
for(const f of ['staging.js','callboard.js']) vm.runInContext(fs.readFileSync(new URL('../'+f,import.meta.url),'utf8'),ctx);
const S=ctx.window.STAGE, build=b=>JSON.parse(JSON.stringify(ctx.window.CALLBOARD.build({events:[],schedule:[],calls:[],...b},S)));
const ev=(code,division,gender,o={})=>({code,name:code,division,gender,is_relay:false,is_field:['LJ','HJ','SP','JT'].includes(code),event_number:null,yours:[],age_group:[],...o});
const T=m=>`2027-04-10T17:${String(m).padStart(2,'0')}:00Z`;
const call=(level,at,code,groups,o={})=>({id:code+level+at,level,at,label:'',source:'staging',event_code:code,is_relay:false,groups:groups.map(([division,gender])=>({division,gender})),title:'t',ev:'',...o});
const G=['Gremlin','Girl'], B=['Gremlin','Boy'];

test('with no event list the whole standard order is shown, track and field apart',()=>{
  const r=build({}); assert.equal(r.track[0].ev,'10'); assert.equal(r.track[0].title,'Junior Girls 3000m Run');
  assert.ok(r.field.some(b=>b.title==='Youth Girls + 15-18 Women Javelin Throw')); });
test('the meet\'s own list decides which events show, in running order',()=>{
  const r=build({events:[ev('200',...B),ev('LJ',...G),ev('200',...G),ev('100',...G)]});
  assert.deepEqual(r.track.map(b=>b.title),['Gremlin Girls 100m Dash','Gremlin Girls 200m Dash','Gremlin Boys 200m Dash']); assert.deepEqual(r.field.map(b=>b.title),['Gremlin Girls Long Jump']); });
test('an event not called yet has no times',()=>assert.deepEqual(build({events:[ev('200',...G)]}).track[0].calls,{}));
test('calls land on their own event only, latest time wins',()=>{
  const r=build({events:[ev('200',...G),ev('200',...B)],calls:[call(1,T(9),'200',[G]),call(2,T(5),'200',[G]),call(1,T(1),'200',[G])]});
  assert.deepEqual(r.track[0].calls,{1:T(9),2:T(5)}); assert.equal(r.track[0].last,T(9)); assert.deepEqual(r.track[1].calls,{}); });
test('events called together share one box',()=>{
  const r=build({events:[ev('200',...G),ev('200',...B)],calls:[call(1,T(1),'200',[G,B])]});
  assert.equal(r.track.length,1); assert.equal(r.track[0].title,'Gremlin Girls + Gremlin Boys 200m Dash'); assert.equal(r.track[0].ev,'98 + 99'); });
test('a race combined at 1st call and split later: two boxes, both keep the 1st call',()=>{
  const r=build({events:[ev('200',...G),ev('200',...B)],calls:[call(2,T(5),'200',[G]),call(1,T(1),'200',[G,B])]});
  assert.deepEqual(r.track.map(b=>b.calls),[{1:T(1),2:T(5)},{1:T(1)}]); });
test('relay and flat race with the same code stay apart',()=>{
  const r=build({events:[ev('400',...G),ev('400',...G,{is_relay:true})],calls:[call(1,T(1),'400',[G],{is_relay:true})]});
  assert.deepEqual(r.track.map(b=>[b.title,b.calls]),[['Gremlin Girls 4x100m Relay',{1:T(1)}],['Gremlin Girls 400m Dash',{}]]); });
test('a called event missing from the meet\'s list still shows',()=>{
  const r=build({events:[ev('200',...G)],calls:[call(1,T(1),'100',[G])]}); assert.deepEqual(r.track.map(b=>b.title),['Gremlin Girls 100m Dash','Gremlin Girls 200m Dash']); });
test('a listed event outside the running order comes last, by its number',()=>{
  const r=build({events:[ev('DT','Open','Mixed',{name:'Discus',is_field:true,event_number:300}),ev('SP','Youth','Girl')]});
  assert.deepEqual(r.field.map(b=>[b.ev,b.title]),[[String(140+8),'Youth Girls Shot Put'],['300','Open Mixed Discus']]); });
test('own athletes come from the event, age group only names the others',()=>{
  const r=build({events:[ev('200',...G,{yours:['Maya'],age_group:['Maya','Zoe']})]}); assert.deepEqual([r.track[0].yours,r.track[0].age],[['Maya'],['Zoe']]); });
test('Call Room labels: first/second/final fill the lines, others are extra',()=>{
  const s=(label,at)=>call(null,at,'200',[G],{label,source:'schedule'});
  const b=build({events:[ev('200',...G)],calls:[s('First Call',T(1)),s('2nd Call',T(2)),s('Final call',T(3)),s('Report Time',T(4))]}).track[0];
  assert.deepEqual(b.calls,{1:T(1),2:T(2),3:T(3)}); assert.deepEqual(b.extra,[{label:'Report Time',at:T(4)}]); });
test('a schedule row with no linked event gets its own box',()=>{
  const r=build({events:[ev('200',...G)],schedule:[{id:'s1',ev_no:'7',name:'Coaches Mile'},{id:'s2',ev_no:null,name:'Alumni Long Jump'}],calls:[{id:'m',level:null,label:'1st Call',at:T(1),schedule_id:'s1',event_code:null,groups:null,title:'Coaches Mile',ev:'7'}]});
  assert.deepEqual(r.track.at(-1).calls,{1:T(1)}); assert.equal(r.track.at(-1).title,'Coaches Mile'); assert.equal(r.field[0].title,'Alumni Long Jump'); });
