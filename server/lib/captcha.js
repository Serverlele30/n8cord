'use strict';
// Anmeldeseite fürs iPhone (ein einziger QR-Code am N8):
//   1. Knopf „In Discord öffnen“ → Discord-App fragt, ob man sich auf dem neuen Gerät anmelden will
//   2. Verlangt Discord danach ein Captcha (hCaptcha), erscheint es auf derselben Seite;
//      der Mensch löst es selbst, die Lösung geht an die Brücke.
// Erreichbar nur mit dem Zufallsschlüssel aus dem QR-Code, nur solange die Anmeldung läuft.

const http = require('http');
const crypto = require('crypto');

class CaptchaPage {
  constructor(port, log) {
    this.port = port;
    this.log = log || console.log;
    this.server = null;
    this.s = null;   // laufende Anmeldung
  }

  // Neue Anmeldung; liefert den Pfad für den QR-Code
  session() {
    this._ensure();
    const id = crypto.randomBytes(12).toString('hex');
    this.s = { id, ra: '', phase: 'scan', who: '', err: '', cap: null, cb: null, until: Date.now() + 600000 };
    return '/l/' + id;
  }
  setRa(url) { if (this.s) { this.s.ra = url; this.s.until = Date.now() + 600000; } }
  setPhase(phase, extra) { if (this.s) { this.s.phase = phase; Object.assign(this.s, extra || {}); } }
  // Captcha verlangt; cb(key) bekommt die Lösung
  offer(cap, cb) {
    if (!this.s) this.session();
    Object.assign(this.s, { phase: 'captcha', cap: { sitekey: cap.sitekey, rqdata: cap.rqdata || '' }, cb, until: Date.now() + 240000 });
    return '/l/' + this.s.id;
  }
  done() {
    const s = this.s;
    this.setPhase('done', { cap: null, cb: null });
    setTimeout(() => { if (this.s === s) this.s = null; }, 60000);
  }
  fail(t) { this.setPhase('fail', { err: String(t || ''), cap: null, cb: null }); }
  close() { this.s = null; }

  _ensure() {
    if (this.server) return;
    this.server = http.createServer((req, res) => this._handle(req, res));
    this.server.on('error', (e) => this.log('Anmeldeseite: ' + e.message));
    this.server.listen(this.port, () => this.log('Anmeldeseite auf Port ' + this.port));
  }

  _handle(req, res) {
    const s = this.s;
    const m = /^\/l\/([0-9a-f]{24})(\/s|\/done)?$/.exec(req.url.split('?')[0]);
    if (!s || !m || m[1] !== s.id || Date.now() > s.until) {
      if (m && m[2] === '/s') { send(res, 200, 'application/json', JSON.stringify({ phase: 'gone' })); return; }
      send(res, 404, 'text/plain', 'Keine laufende Anmeldung. Bitte in der N8-App einen neuen Code holen.');
      return;
    }
    if (m[2] === '/s') {
      send(res, 200, 'application/json', JSON.stringify({ phase: s.phase, ra: s.ra, who: s.who, err: s.err, cap: s.phase === 'captcha' ? s.cap : null }));
      return;
    }
    if (m[2] === '/done' && req.method === 'POST') {
      let body = '';
      req.on('data', (c) => { body += c; if (body.length > 20000) req.destroy(); });
      req.on('end', () => {
        const key = body.trim();
        const cb = s.cb;
        send(res, 200, 'text/plain', 'ok');
        if (key && cb && s.phase === 'captcha') { s.cb = null; s.phase = 'checking'; cb(key); }
      });
      return;
    }
    send(res, 200, 'text/html', PAGE);
  }
}

function send(res, code, type, body) {
  res.writeHead(code, { 'Content-Type': type + '; charset=utf-8', 'Cache-Control': 'no-store' });
  res.end(body);
}

const PAGE = `<!DOCTYPE html><html lang="de"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>N8Cord – Anmeldung</title>
<style>
body{font-family:-apple-system,Helvetica,sans-serif;background:#313338;color:#f2f3f5;margin:0;padding:24px;text-align:center}
h1{font-size:22px;margin:8px 0 18px}p{color:#b5bac1;font-size:16px;line-height:1.4}
.btn{display:block;background:#5865f2;color:#fff;text-decoration:none;font-size:18px;font-weight:600;padding:15px;border-radius:10px;margin:22px 0}
.ok{color:#23a55a;font-size:20px}.err{color:#f0b232}#cap{display:inline-block;margin-top:8px}
.sp{width:34px;height:34px;border:4px solid #4e5058;border-top-color:#5865f2;border-radius:50%;margin:24px auto;animation:r 1s linear infinite}
@keyframes r{to{transform:rotate(360deg)}}.hide{display:none}
</style></head><body>
<h1>Discord fürs N8</h1>
<div id="scan"><p>Tippe auf den Knopf. Die Discord-App fragt dann, ob du dich auf einem neuen Gerät anmelden willst. Dort bestätigen und hierher zurückkommen.</p>
<a class="btn" id="ra" href="#">In Discord öffnen</a></div>
<div id="confirm" class="hide"><p id="who"></p><p>Bitte in der Discord-App bestätigen, dann hierher zurück.</p><div class="sp"></div></div>
<div id="captcha" class="hide"><p>Discord möchte sicher sein, dass ein Mensch sich anmeldet. Bitte das Captcha lösen.</p><div id="cap"></div></div>
<div id="checking" class="hide"><p>Anmeldung wird geprüft …</p><div class="sp"></div></div>
<div id="done" class="hide"><p class="ok">✓ Angemeldet – schau aufs N8.</p></div>
<div id="fail" class="hide"><p class="err" id="errt"></p><p>Bitte in der N8-App einen neuen Code holen.</p></div>
<script>
var B=location.pathname,cur='',capShown=false;
function show(p){['scan','confirm','captcha','checking','done','fail'].forEach(function(k){document.getElementById(k).className=k===p?'':'hide';});}
function solved(k){var x=new XMLHttpRequest();x.open('POST',B+'/done');x.send(k);cur='checking';show('checking');}
function renderCap(c){if(capShown)return;capShown=true;
 window.hcGo=function(){var id=hcaptcha.render('cap',{sitekey:c.sitekey,theme:'dark',callback:solved});if(c.rqdata){try{hcaptcha.setData(id,{rqdata:c.rqdata});}catch(e){}}};
 var s=document.createElement('script');s.src='https://js.hcaptcha.com/1/api.js?onload=hcGo&render=explicit';s.async=true;document.head.appendChild(s);}
function poll(){var x=new XMLHttpRequest();x.open('GET',B+'/s?'+Date.now());
 x.onload=function(){var d;try{d=JSON.parse(x.responseText);}catch(e){setTimeout(poll,3000);return;}
  if(d.ra)document.getElementById('ra').href=d.ra;
  var p=d.phase;
  if(p==='gone'){p=cur==='done'?'done':'fail';document.getElementById('errt').textContent='Die Anmeldung ist abgelaufen.';}
  if(p==='fail'&&d.err)document.getElementById('errt').textContent=d.err;
  if(p==='confirm')document.getElementById('who').textContent=d.who?('Gescannt als '+d.who+'.'):'';
  if(p==='captcha'&&d.cap)renderCap(d.cap);
  if(p!==cur){cur=p;show(p);}
  if(p!=='done'&&p!=='fail')setTimeout(poll,1500);};
 x.onerror=function(){setTimeout(poll,3000);};x.send();}
poll();
</script></body></html>`;

module.exports = { CaptchaPage };
