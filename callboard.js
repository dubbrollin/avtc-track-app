// The Call Board's boxes: every event at the meet in running order, with its 1st, 2nd and 3rd (final) call.
// Used by callboard.html. Needs staging.js (the running order). The same file is used by both track apps: change them together.
(function(){
const key=(code,division,gender,relay)=>[code,division,gender,!!relay].join('|');
const levelOf=c=>c.level||(/^\s*(1st|first)\b/i.test(c.label)?1:/^\s*(2nd|second)\b/i.test(c.label)?2:/^\s*(3rd|third|final)\b/i.test(c.label)?3:0);
const isField=name=>/jump|vault|shot|put\b|throw|javelin|discus|hammer/i.test(name||'');
const uniq=a=>[...new Set(a)];

// b: {events:[the meet's own events], schedule:[Call Room rows not linked to an event], calls:[newest first or any order]}
// S: window.STAGE. Returns {track:[box], field:[box]}; box = {id, ev, who, name, title, calls:{1:time,2:time,3:time}, extra:[{label,at}], yours, age, last}
function build(b,S){
  const calls=[...(b.calls||[])].sort((x,y)=>new Date(y.at)-new Date(x.at));                  // newest first
  const keysOf=c=>c.event_code&&c.groups?c.groups.map(g=>key(c.event_code,g.division,g.gender,c.is_relay)):c.schedule_id?['sched|'+c.schedule_id]:[];
  const own=new Map((b.events||[]).map(e=>[key(e.code,e.division,e.gender,e.is_relay),e])), called=new Set(calls.flatMap(keysOf));
  const wanted=k=>!own.size||own.has(k)||called.has(k);                                       // a meet with no list of its own: every event
  const who=(d,g)=>(S.DIVS.includes(d)&&(g==='Girl'||g==='Boy'))?S.gName(d,g):[d,g==='Girl'?'Girls':g==='Boy'?'Boys':g].filter(Boolean).join(' ');

  // 1. one unit per event, in running order; units in the same box are called together
  const boxes=[], boxOf=new Map();
  const add=(kind,units)=>{ if(!units.length) return; const x={kind,units}; boxes.push(x); units.forEach(u=>boxOf.set(u.k,x)); };
  S.TRACK.forEach(t=>t.groups.forEach(g=>{ const k=key(S.codeOf(t,g),g.division,g.gender,t.relay);
    if(wanted(k)) add('track',[{k,ev:S.evNum(t,g),who:who(g.division,g.gender),name:S.nameOf(t,g)}]); }));
  S.FIELD.forEach(f=>f.flights.forEach(groups=>{ const nos=S.flightEvnos(f,groups);
    add('field',groups.map((g,i)=>({k:key(f.code,g.division,g.gender,false),ev:nos[i],who:who(g.division,g.gender),name:f.name})).filter(u=>wanted(u.k))); }));
  [...own].filter(([k])=>!boxOf.has(k)).sort((x,y)=>(x[1].event_number??1e9)-(y[1].event_number??1e9))
    .forEach(([k,e])=>add(e.is_field?'field':'track',[{k,ev:e.event_number??'',who:who(e.division,e.gender),name:e.name}]));
  (b.schedule||[]).forEach(s=>add(isField(s.name)?'field':'track',[{k:'sched|'+s.id,ev:s.ev_no??'',who:'',name:s.name}]));
  calls.forEach(c=>{ const k=keysOf(c)[0]||'call|'+c.title; if(!keysOf(c).some(x=>boxOf.has(x))&&!boxOf.has(k)) add(isField(c.title)?'field':'track',[{k,ev:c.ev||'',who:'',name:c.title}]); });

  // 2. events called together share a box; the newest call says how an event is being run
  const settled=new Set();
  calls.forEach(c=>{ const ks=keysOf(c).filter(k=>boxOf.has(k)), fresh=ks.every(k=>!settled.has(k)); ks.forEach(k=>settled.add(k));
    const parts=uniq(ks.map(k=>boxOf.get(k))); if(!fresh||parts.length<2) return;
    const first=boxes.find(x=>parts.includes(x));
    parts.filter(x=>x!==first).forEach(x=>{ x.units.forEach(u=>boxOf.set(u.k,first)); first.units.push(...x.units); boxes.splice(boxes.indexOf(x),1); }); });

  // 3. the calls, latest time for each
  const out=new Map(boxes.map(x=>{ const mine=x.units.map(u=>own.get(u.k)).filter(Boolean), yours=uniq(mine.flatMap(e=>e.yours||[]));
    return [x,{id:x.units[0].k, ev:x.units.map(u=>u.ev).filter(n=>n!=='').join(' + '), who:x.units.map(u=>u.who).filter(Boolean).join(' + '), name:x.units[0].name, title:[x.units.map(u=>u.who).filter(Boolean).join(' + '),x.units[0].name].filter(Boolean).join(' '),
      calls:{}, extra:[], yours, age:uniq(mine.flatMap(e=>e.age_group||[])).filter(n=>!yours.includes(n)), last:null}]; }));
  calls.forEach(c=>{ const ks=keysOf(c), l=levelOf(c);
    uniq((ks.length?ks:['call|'+c.title]).map(k=>boxOf.get(k)).filter(Boolean)).forEach(x=>{ const o=out.get(x); o.last=o.last||c.at;
      if(l) o.calls[l]=o.calls[l]||c.at; else if(!o.extra.some(e=>e.label===c.label)) o.extra.push({label:c.label||'Call',at:c.at}); }); });
  const list=kind=>boxes.filter(x=>x.kind===kind).map(x=>out.get(x));
  return {track:list('track'), field:list('field')};
}
window.CALLBOARD={build};
})();
