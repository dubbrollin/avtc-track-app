// The app's own message boxes, used instead of the browser's alert / confirm / prompt pop-ups.
// Browser pop-ups show the web address as their title ("vycregistration... says") and are tiny on phones; these match the app.
//   await uiAlert('Saved.')                      -> resolves when closed
//   if (!(await uiConfirm('Delete this?'))) ...  -> true for OK, false for Cancel / Esc / tapping outside
//   const note = await uiPrompt('Reason?', '')   -> the text, or null for Cancel (same as prompt())
// One box at a time: calls made while a box is open wait their turn. Text is shown as plain text, never as HTML.
(function () {
  if (window.uiAlert) return;
  var css = '' +
    '.uid-back{position:fixed;inset:0;z-index:2147483000;background:rgba(0,28,59,.45);display:flex;align-items:center;justify-content:center;padding:16px;animation:uid-in .12s ease-out}' +
    '.uid-box{background:#fff;color:var(--ink,#0F1B2D);width:100%;max-width:440px;max-height:calc(100vh - 32px);overflow:auto;border-radius:14px;box-shadow:0 20px 50px rgba(0,0,0,.28);padding:20px 20px 16px;font-family:inherit}' +
    '.uid-msg{margin:0 0 16px;font-size:1rem;line-height:1.5;white-space:pre-line;overflow-wrap:anywhere}' +
    '.uid-in{display:block;width:100%;margin:-4px 0 16px;padding:12px;font-size:16px;border:1px solid var(--field,#C7D1DE);border-radius:9px;color:inherit;background:#fff}' +
    '.uid-in:focus{outline:2px solid var(--act,#1764C8);outline-offset:1px;border-color:var(--act,#1764C8)}' +
    '.uid-row{display:flex;gap:10px;justify-content:flex-end;flex-wrap:wrap}' +
    '.uid-b{min-height:44px;min-width:96px;padding:10px 18px;border-radius:9px;font-size:1rem;font-weight:600;cursor:pointer;border:1px solid var(--field,#C7D1DE);background:#fff;color:var(--ink,#0F1B2D);font-family:inherit}' +
    '.uid-b:focus-visible{outline:2px solid var(--act,#1764C8);outline-offset:2px}' +
    '.uid-ok{background:var(--act,#1764C8);border-color:var(--act,#1764C8);color:#fff}' +
    '.uid-ok.uid-bad{background:var(--bad,#B42318);border-color:var(--bad,#B42318)}' +
    '@media (max-width:560px){.uid-back{align-items:flex-end;padding:0}.uid-box{max-width:none;border-radius:16px 16px 0 0;padding:22px 18px calc(18px + env(safe-area-inset-bottom))}' +
    '.uid-row{flex-direction:column-reverse}.uid-b{width:100%;min-height:48px}}' +
    '@keyframes uid-in{from{opacity:0}to{opacity:1}}';
  var styled = false;
  function addStyle() { if (styled) return; styled = true; var s = document.createElement('style'); s.textContent = css; (document.head || document.documentElement).appendChild(s); }

  var queue = Promise.resolve();
  function enqueue(make) { var p = queue.then(function () { return new Promise(make); }); queue = p.catch(function () {}); return p; }

  // Messages that destroy or undo something get a red OK button.
  var DANGER = /\b(delete|remove|erase|wipe|permanently|cannot be undone|can't be undone|overrule|clear all|reset)\b/i;

  function open(kind, message, value, opts) {
    opts = opts || {};
    return enqueue(function (resolve) {
      addStyle();
      var last = document.activeElement;
      var back = document.createElement('div'); back.className = 'uid-back';
      var box = document.createElement('div'); box.className = 'uid-box';
      box.setAttribute('role', kind === 'alert' ? 'alertdialog' : 'dialog'); box.setAttribute('aria-modal', 'true');
      var p = document.createElement('p'); p.className = 'uid-msg'; p.id = 'uid-msg-' + Date.now(); p.textContent = message == null ? '' : String(message);
      box.setAttribute('aria-labelledby', p.id); box.appendChild(p);
      var input = null;
      if (kind === 'prompt') {
        input = document.createElement('input'); input.type = 'text'; input.className = 'uid-in';
        input.value = value == null ? '' : String(value); input.setAttribute('aria-labelledby', p.id); box.appendChild(input);
      }
      var row = document.createElement('div'); row.className = 'uid-row';
      var cancel = null;
      if (kind !== 'alert') { cancel = document.createElement('button'); cancel.type = 'button'; cancel.className = 'uid-b'; cancel.textContent = opts.cancelText || 'Cancel'; row.appendChild(cancel); }
      var ok = document.createElement('button'); ok.type = 'button'; ok.className = 'uid-b uid-ok'; ok.textContent = opts.okText || 'OK';
      if (kind === 'confirm' && (opts.danger || DANGER.test(String(message)))) ok.className += ' uid-bad';
      row.appendChild(ok); box.appendChild(row); back.appendChild(box);
      var oldOverflow = document.documentElement.style.overflow;
      document.documentElement.style.overflow = 'hidden';
      (document.body || document.documentElement).appendChild(back);

      var done = false;
      function finish(result) {
        if (done) return; done = true;
        document.removeEventListener('keydown', onKey, true);
        back.remove(); document.documentElement.style.overflow = oldOverflow;
        try { if (last && last.focus && document.contains(last)) last.focus(); } catch (e) {}
        resolve(result);
      }
      var yes = function () { finish(kind === 'prompt' ? input.value : kind === 'confirm' ? true : undefined); };
      var no = function () { finish(kind === 'prompt' ? null : kind === 'confirm' ? false : undefined); };
      ok.addEventListener('click', yes);
      if (cancel) cancel.addEventListener('click', no);
      back.addEventListener('mousedown', function (e) { if (e.target === back) no(); });
      function onKey(e) {
        if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); no(); }
        else if (e.key === 'Enter' && (e.target === input || e.target === ok || !box.contains(e.target))) { e.preventDefault(); e.stopPropagation(); yes(); }
        else if (e.key === 'Tab') { // keep focus inside the box
          var f = [].slice.call(box.querySelectorAll('input,button')); var i = f.indexOf(document.activeElement);
          if (e.shiftKey && i <= 0) { e.preventDefault(); f[f.length - 1].focus(); } else if (!e.shiftKey && i === f.length - 1) { e.preventDefault(); f[0].focus(); }
        }
      }
      document.addEventListener('keydown', onKey, true);
      setTimeout(function () { if (input) { input.focus(); input.select(); } else ok.focus(); }, 0);
    });
  }
  window.uiAlert = function (message, opts) { return open('alert', message, null, opts); };
  window.uiConfirm = function (message, opts) { return open('confirm', message, null, opts); };
  window.uiPrompt = function (message, value, opts) { return open('prompt', message, value, opts); };
})();
