// Look-only helpers for the top bar: the phone "Menu" button, the logo, and the current-page highlight.
// Nothing here reads or writes app data. If logo.png is missing the logo spot simply stays empty.
(function(){
  function setup(){ try{
    var bar=document.querySelector('.topnav'), inner=document.querySelector('.topnav-inner'), nav=document.querySelector('.topnav nav');
    if(!bar||!inner||!nav) return;
    var brand=inner.querySelector('.brand');
    if(brand && !brand.querySelector('.brand-logo')){
      var img=document.createElement('img'); img.className='brand-logo'; img.alt=''; img.setAttribute('data-redesign','');
      img.onerror=function(){ img.remove(); }; img.src='logo.png'; brand.insertBefore(img, brand.firstChild);
    }
    if(!inner.querySelector('.navtoggle')){
      var b=document.createElement('button'); b.type='button'; b.className='navtoggle'; b.setAttribute('data-redesign','');
      b.setAttribute('aria-expanded','false'); b.innerHTML='<i></i><span>Menu</span>';
      b.addEventListener('click',function(){ var open=bar.classList.toggle('open'); b.setAttribute('aria-expanded',open?'true':'false'); b.lastChild.textContent=open?'Close':'Menu'; });
      inner.insertBefore(b, nav);
      document.documentElement.classList.add('js-nav');
    }
    mark();
  }catch(e){} }
  function mark(){ try{
    var here=location.pathname.split('/').pop()||'home.html', view=new URLSearchParams(location.search).get('view')||'';
    var links=[].slice.call(document.querySelectorAll('.topnav nav a')), best=null;
    links.forEach(function(a){ a.removeAttribute('aria-current'); var u=new URL(a.getAttribute('href'), location.href);
      if((u.pathname.split('/').pop()||'home.html')!==here) return; var v=u.searchParams.get('view')||'';
      if(v===view) best=a; else if(!v && !best) best=a; });
    if(best) best.setAttribute('aria-current','page');
  }catch(e){} }
  if(document.readyState==='loading') document.addEventListener('DOMContentLoaded',setup); else setup();
  window.addEventListener('load',mark);
})();

// Installable app: register the service worker, and drive the "Get the app" card on Home (#getApp).
(function(){
  if('serviceWorker' in navigator && location.protocol!=='file:'){
    window.addEventListener('load',function(){ navigator.serviceWorker.register('sw.js').catch(function(){}); });
    // Pages open from the saved copy, so after a release this visit may still be the old version. When the new version
    // takes over, offer a one-tap refresh instead of reloading by itself (that could lose something being typed).
    if(navigator.serviceWorker.controller){
      navigator.serviceWorker.addEventListener('controllerchange',function(){ try{
        if(document.getElementById('appUpdated')) return;
        var t=document.createElement('button'); t.type='button'; t.id='appUpdated';
        t.textContent='App updated \u00b7 Tap to refresh';
        t.style.cssText='position:fixed;left:50%;bottom:calc(16px + env(safe-area-inset-bottom,0px));transform:translateX(-50%);z-index:2147483000;'+
          'padding:12px 20px;border:0;border-radius:999px;background:#111827;color:#fff;font:600 15px/1.2 system-ui,sans-serif;box-shadow:0 6px 20px rgba(0,0,0,.25);cursor:pointer';
        t.addEventListener('click',function(){ location.reload(); });
        document.body.appendChild(t);
      }catch(e){} });
    }
  }
  var deferred=null, open=false;
  var APP_NAME='VYC Track';
  try{ if(/[?&]source=android/.test(location.search)||/^android-app:/.test(document.referrer)) sessionStorage.setItem('vyc_in_app','1'); }catch(e){}
  var standalone=function(){ try{ if(sessionStorage.getItem('vyc_in_app')) return true; }catch(e){} return (window.matchMedia&&matchMedia('(display-mode: standalone)').matches)||navigator.standalone===true; };
  var ua=navigator.userAgent||'', ios=/iPhone|iPad|iPod/.test(ua)||(navigator.platform==='MacIntel'&&navigator.maxTouchPoints>1);
  var android=/Android/i.test(ua), inApp=/FBAN|FBAV|FB_IAB|Instagram|Line\/|TikTok|musical_ly|Snapchat|GSA\//i.test(ua);
  var CSS='#getApp[hidden]{display:none!important}'+
    '#getApp{display:block;background:#001C3B;color:#fff;border-radius:14px;padding:16px;margin:0 0 14px;box-shadow:0 4px 14px rgba(0,28,59,.25)}'+
    '#getApp .ga-top{display:flex;gap:12px;align-items:center}'+
    '#getApp img{width:56px;height:56px;border-radius:13px;flex:none}'+
    '#getApp .ga-title{font-size:19px;font-weight:800;line-height:1.2;color:#fff}'+
    '#getApp .ga-sub{font-size:14px;line-height:1.35;color:#cbd5e1;margin-top:2px}'+
    '#getApp .ga-btn{display:flex;width:100%;align-items:center;justify-content:center;gap:8px;min-height:52px;margin-top:12px;border:0;border-radius:11px;'+
      'background:#fbbf24;color:#111827;font-weight:800;font-size:17px;cursor:pointer;text-decoration:none}'+
    '#getApp .ga-how{margin:12px 0 0;padding:12px 14px 12px 34px;background:#fff;color:#111827;border-radius:11px;font-size:15px;line-height:1.5;list-style:decimal}'+
    '#getApp .ga-how li{margin:4px 0;list-style:decimal}'+
    '#getApp .ga-stores{display:flex;flex-wrap:wrap;gap:10px;margin-top:10px}'+
    '#getApp .ga-store{flex:1 1 150px;display:flex;align-items:center;justify-content:center;gap:10px;min-height:52px;padding:7px 12px;border:1px solid #fff;border-radius:11px;background:#fff;color:#111827;text-decoration:none;line-height:1.2}'+
    '#getApp .ga-store.soon{background:transparent;color:#e2e8f0;border-color:#64748b}'+
    '#getApp .ga-store svg{width:24px;height:24px;flex:none}'+
    '#getApp .ga-store small{display:block;font-size:12px;font-weight:600}'+
    '#getApp .ga-store b{display:block;font-size:17px;font-weight:800;white-space:nowrap}'+
    '#getApp a:focus-visible,#getApp button:focus-visible{outline:3px solid #fff;outline-offset:2px}';
  var PLAY_LOGO='<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="#34a853" d="M3.6 2.3 13.5 12l-9.9 9.7c-.4-.2-.6-.6-.6-1.1V3.4c0-.5.2-.9.6-1.1z"/><path fill="#fbbc04" d="m17 8.6-3.5 3.4L17 15.4l3.6-2.1c.9-.5.9-1.9 0-2.4z"/><path fill="#4285f4" d="M3.6 2.3c.3-.2.8-.2 1.2 0L17 8.6 13.5 12z"/><path fill="#ea4335" d="M13.5 12 17 15.4 4.8 21.7c-.4.2-.9.2-1.2 0z"/></svg>';
  var APPLE_LOGO='<svg viewBox="0 0 24 24" aria-hidden="true" fill="currentColor"><path d="M16.4 12.6c0-2.5 2-3.7 2.1-3.8-1.2-1.7-3-1.9-3.6-2-1.5-.2-3 .9-3.8.9-.8 0-2-.9-3.3-.9-1.7 0-3.3 1-4.1 2.5-1.8 3.1-.5 7.6 1.3 10.1.8 1.2 1.8 2.6 3.1 2.5 1.2 0 1.7-.8 3.2-.8s1.9.8 3.2.8c1.3 0 2.2-1.2 3-2.4.9-1.4 1.3-2.7 1.3-2.8 0 0-2.4-1-2.4-4.1zM14 5.2c.7-.8 1.1-1.9 1-3-1 0-2.2.7-2.9 1.5-.6.7-1.2 1.8-1 2.9 1.1.1 2.2-.6 2.9-1.4z"/></svg>';
  function cfg(k){ return (window.APP_CONFIG&&window.APP_CONFIG[k])||''; }
  function badge(url,logo,top,name){
    var inner=logo+'<span><small>'+top+'</small><b>'+name+'</b></span>';
    return url?'<a class="ga-store" href="'+url+'" target="_blank" rel="noopener">'+inner+'</a>':'<span class="ga-store soon">'+inner+'</span>';
  }
  // Both stores, on every phone and computer. The one already on the yellow button is left out. The App Store says
  // "Coming soon" until APP_STORE_URL is set in config.js.
  function stores(main){
    var play=cfg('PLAY_STORE_URL'), apple=cfg('APP_STORE_URL'); if(!play) return '';
    return '<div class="ga-stores">'+(main===play?'':badge(play,PLAY_LOGO,'Get it on','Google Play'))+
      (apple&&main===apple?'':badge(apple,APPLE_LOGO,apple?'Download on the':'Coming soon','App Store'))+'</div>';
  }
  // What this phone should be offered: the Google Play app, the browser's one-tap install, or the steps.
  function offer(){
    var play=cfg('PLAY_STORE_URL'), apple=cfg('APP_STORE_URL');
    if(ios&&apple) return {play:apple, label:'Get it on the App Store', sub:'Free. Meets, results, messages and your athletes, one tap from your home screen.'};
    if(android&&play) return {play:play, label:'Get it on Google Play', sub:'Free. Meets, results, messages and your athletes, one tap from your home screen.'};
    if(deferred) return {install:true, label:'Install the app', sub:'Free, one tap. It goes on your home screen like any other app.'};
    var steps;
    if(inApp) steps=['You are inside another app\u2019s browser. Tap the <b>\u22ef</b> or <b>\u22ee</b> menu and choose <b>Open in '+(ios?'Safari':'Chrome')+'</b>.','Then tap the yellow button here again.'];
    else if(ios) steps=['Tap the <b>Share</b> button (the square with an arrow) at the bottom or top of Safari.','Scroll down and tap <b>Add to Home Screen</b>.','Tap <b>Add</b>. Open the app from its new icon.'];
    else if(android) steps=['Tap the <b>\u22ee</b> menu at the top right of your browser.','Tap <b>Install app</b> or <b>Add to Home screen</b>.','Open the app from its new icon.'];
    else steps=['On your phone, open <b>'+location.host+'</b>.','Tap the yellow <b>Put the app on my phone</b> button there.'];
    return {steps:steps, label:ios?'Add it to my iPhone':android?'Add it to my phone':'Put the app on my phone', sub:ios||android?'Free. No app store needed: it takes about 10 seconds.':'Free. Meets, results, messages and your athletes in one place.'};
  }
  function draw(){ try{
    var box=document.getElementById('getApp'); if(!box) return;
    if(window.IN_IOS||standalone()||(window.ORG&&window.ORG.inStoreApp)){ box.hidden=true; return; } // already in the app (home-screen or Google Play app)
    if(!document.getElementById('gaCss')){ var s=document.createElement('style'); s.id='gaCss'; s.textContent=CSS; document.head.appendChild(s); }
    var o=offer();
    var btn=o.play?'<a class="ga-btn" href="'+o.play+'" target="_blank" rel="noopener">\uD83D\uDCF2 '+o.label+'</a>'
      :'<button type="button" class="ga-btn"'+(o.install?' data-install':' data-steps aria-expanded="'+open+'"')+'>\uD83D\uDCF2 '+o.label+'</button>';
    box.innerHTML='<div class="ga-top"><img src="icons/icon-192.png" alt=""><div><div class="ga-title">Get the '+APP_NAME+' app on your phone</div>'+
      '<div class="ga-sub">'+o.sub+'</div></div></div>'+btn+
      (o.steps&&open?'<ol class="ga-how">'+o.steps.map(function(t){ return '<li>'+t+'</li>'; }).join('')+'</ol>':'')+stores(o.play);
    box.hidden=false;
  }catch(e){} }
  window.addEventListener('beforeinstallprompt',function(e){ e.preventDefault(); deferred=e; draw(); });
  window.addEventListener('appinstalled',function(){ deferred=null; var b=document.getElementById('getApp'); if(b) b.hidden=true; });
  document.addEventListener('click',function(e){
    var t=e.target.closest&&e.target.closest('#getApp button'); if(!t) return;
    if(t.hasAttribute('data-steps')){ open=!open; draw(); return; }
    if(t.hasAttribute('data-install')&&deferred){ deferred.prompt(); deferred.userChoice.finally(function(){ deferred=null; draw(); }); }
  });
  if(document.readyState==='loading') document.addEventListener('DOMContentLoaded',draw); else draw();
})();

// "Look around" banner (2026-10-23): while a reviewer is in the look-around view (flag vyc_demo_role, set by the sign-in
// widget in shared.js and cleared by every sign-out), each page says so at the top and offers a way out or a switch of view.
(function(){
  function draw(){ try{
    var k=localStorage.getItem('vyc_demo_role'); if(!k||document.getElementById('demoBanner')) return;
    var role={coach:'coach',teamadmin:'team admin',parent:'parent',timer:'timer'}[k]||'reviewer';
    var bar=document.createElement('div'); bar.id='demoBanner';
    bar.style.cssText='position:sticky;top:0;z-index:60;background:#fef3c7;color:#78350f;border-bottom:1px solid #f59e0b;padding:8px 16px;font:600 14px/1.4 Archivo,system-ui,sans-serif;display:flex;flex-wrap:wrap;gap:6px 14px;align-items:center;justify-content:center;text-align:center';
    var btn='style="text-decoration:underline;font:inherit;background:none;border:0;color:inherit;cursor:pointer;padding:0"';
    bar.innerHTML='<span>👀 You are looking around as a demo <b></b> on the sample team (AVTC). Everything is view-only; changes are turned off.</span>'+
      '<span><button type="button" data-demo-switch '+btn+'>Switch view</button> · <button type="button" data-demo-exit '+btn+'>Exit look-around</button></span>';
    bar.querySelector('b').textContent=role;
    var leave=function(to){
      var done=function(){ location.href=to; };
      try{ var sb=(window.supabase&&window.APP_CONFIG)?window.supabase.createClient(window.APP_CONFIG.SUPABASE_URL,window.APP_CONFIG.SUPABASE_ANON_KEY):null;
        if(window.endLookAround){ window.endLookAround(sb).then(done,done); return; } }catch(e){}
      try{ localStorage.removeItem('vyc_demo_role'); }catch(e){} done(); };
    bar.querySelector('[data-demo-exit]').onclick=function(){ leave('home.html'); };
    bar.querySelector('[data-demo-switch]').onclick=function(){ leave(location.pathname.split('/').pop()||'home.html'); };   // back to this page's sign-in screen, where the look-around buttons are
    document.body.insertBefore(bar, document.body.firstChild);
  }catch(e){} }
  window.drawDemoBanner=draw;   // the sign-in widget calls this right after a look-around sign-in, so the banner shows without a reload
  if(document.readyState==='loading') document.addEventListener('DOMContentLoaded',draw); else draw();
})();

// Comfort pass (2026-11-12, widened 2026-12-10), look-only. Screen readers still hear the page's own words throughout.
// (1) A bare "Loading…" line is shown as soft placeholder bars. Any other loading message (a card or table cell that says
//     "Loading…", "Loading team page…", "Loading results…") gets a small spinning ring beside its words, so nothing looks frozen.
// (2) When something is still loading after 15 seconds, one "Still loading" line (one per page) with a Try again button (reloads the page): on a weak
//     signal at a meet, a request can hang with no error.
// (3) The browser's own "Failed to fetch" wording, wherever a page prints it, is swapped for plain words.
(function(){
  var P='vyc', BARS=P+'-loading', BUSY=P+'-busy', SLOW=P+'-slow', WAIT=15000;
  var NET=/(TypeError: )?(Failed to fetch|NetworkError when attempting to fetch resource\.?|Load failed)\.?/g;
  var SAY="can't reach the server. Check your internet connection, then reload the page.";
  var BARE=/^Loading(…|\.\.\.)?$/, WORDS=/^Loading\b.{0,40}?(…|\.\.\.)$/, TAGS={P:1,DIV:1,TD:1,SPAN:1,LI:1};
  function kind(el){ if(!TAGS[el.tagName]||el.childElementCount) return '';
    var t=(el.textContent||'').trim(); if(t.length>48) return '';
    if(BARE.test(t)) return el.tagName==='P'?BARS:BUSY;
    return WORDS.test(t)?BUSY:''; }
  function hintOf(el){ var h=el.nextElementSibling; return h&&h.classList.contains(SLOW)?h:null; }
  function unflag(el){ el.classList.remove(BARS); el.classList.remove(BUSY); el.removeAttribute('data-busy-since');
    if(el.getAttribute('role')==='status') el.removeAttribute('role'); var h=hintOf(el); if(h) h.remove(); }
  function flag(el,k){ if(el.classList.contains(k)) return; unflag(el); el.classList.add(k);
    if(!el.getAttribute('role')) el.setAttribute('role','status'); el.setAttribute('data-busy-since',String(Date.now())); }
  function tidy(roots){ try{
    // Anything flagged earlier that has finished loading goes back to normal.
    [].forEach.call(document.querySelectorAll('.'+BARS+',.'+BUSY),function(el){ if(kind(el)!==(el.classList.contains(BARS)?BARS:BUSY)) unflag(el); });
    roots.forEach(function(root){
      if(!root||root.nodeType!==1||!root.isConnected) return;
      if((root.textContent||'').indexOf('Loading')>-1){
        var list=[root].concat([].slice.call(root.querySelectorAll('p,div,td,span,li')));
        list.forEach(function(el){ var k=kind(el); if(k) flag(el,k); });
      }
      var w=document.createTreeWalker(root,NodeFilter.SHOW_TEXT,null), n;
      while((n=w.nextNode())){ if(n.nodeValue&&n.nodeValue.search(NET)>-1){ NET.lastIndex=0; n.nodeValue=n.nodeValue.replace(NET,SAY); } NET.lastIndex=0; }
    });
  }catch(e){} }
  function slowCheck(){ try{
    [].forEach.call(document.querySelectorAll('.'+SLOW),function(h){ var p=h.previousElementSibling;
      if(!p||!(p.classList.contains(BARS)||p.classList.contains(BUSY))) h.remove(); });
    if(document.querySelector('.'+SLOW)) return;   // one line per page is enough
    [].some.call(document.querySelectorAll('.'+BARS+',.'+BUSY),function(el){
      if(el.tagName!=='P'&&el.tagName!=='DIV') return false;
      if(Date.now()-Number(el.getAttribute('data-busy-since')||Date.now())<WAIT) return false;
      var h=document.createElement('div'); h.className=SLOW; h.setAttribute('role','status');
      h.innerHTML='<span>Still loading. The signal may be weak.</span> <button type="button">Try again</button>';
      h.querySelector('button').addEventListener('click',function(){ location.reload(); });
      el.parentNode.insertBefore(h,el.nextSibling); return true;
    });
  }catch(e){} }
  var queued=[], pending=false;
  function queue(n){ if(n) queued.push(n.nodeType===1?n:n.parentNode); if(pending) return; pending=true;
    setTimeout(function(){ pending=false; var r=queued; queued=[]; tidy(r); },50); }
  function start(){ try{
    tidy([document.body]);
    new MutationObserver(function(ms){ ms.forEach(function(m){
      queue(m.type==='characterData'?m.target.parentNode:m.target);
      [].forEach.call(m.addedNodes,function(n){ queue(n); }); }); })
      .observe(document.body,{childList:true,subtree:true,characterData:true});
    setInterval(slowCheck,2000);
  }catch(e){} }
  if(document.readyState==='loading') document.addEventListener('DOMContentLoaded',start); else start();
})();
