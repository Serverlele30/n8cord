'use strict';
// Anmeldung per QR-Code (wie „Mit QR-Code anmelden“ auf discord.com/login):
// Der Server spricht mit remote-auth-gateway.discord.gg, das N8 zeigt den QR-Code,
// die Discord-App am Handy scannt ihn und bestätigt. Das Token bleibt auf dem Server.

const { EventEmitter } = require('events');
const crypto = require('crypto');
const WebSocket = require('ws');
const { UA } = require('./dc');

class QrLogin extends EventEmitter {
  // events: 'qr' (url), 'user' ({id, name, avatar}), 'token' (token), 'fail' (text), 'cancel'
  constructor(rest, log) {
    super();
    this.rest = rest;           // Discord-Instanz (für REST ohne Token)
    this.log = log || console.log;
    this.ws = null;
    this.timer = null;
    this.done = false;
  }

  // Wie ein echter Browser auf discord.com/login: Cookies + Fingerprint holen.
  // Ohne diese verlangt Discord beim Bestätigen am Handy schnell ein Captcha.
  async _browserSession() {
    const jar = {};
    const take = (r) => {
      const list = typeof r.headers.getSetCookie === 'function' ? r.headers.getSetCookie() : [r.headers.get('set-cookie') || ''];
      for (const c of list) { const m = /^\s*([^=;\s]+)=([^;]*)/.exec(c || ''); if (m) jar[m[1]] = m[2]; }
    };
    const cookie = () => Object.keys(jar).map((k) => k + '=' + jar[k]).join('; ');
    try {
      take(await fetch('https://discord.com/login', { headers: { 'User-Agent': UA, 'Accept-Language': 'de-DE,de;q=0.9' } }));
      const r = await fetch('https://discord.com/api/v9/experiments?with_guild_experiments=true', {
        headers: { 'User-Agent': UA, 'X-Super-Properties': this.rest.superHeader(), Referer: 'https://discord.com/login', Cookie: cookie(), 'X-Discord-Locale': 'de' },
      });
      take(r);
      const j = await r.json().catch(() => ({}));
      this.fp = j.fingerprint || '';
    } catch (e) { this.log('QR: Browser-Sitzung ging nicht (' + e.message + ')'); }
    this.cookie = cookie();
    this.log('QR: Browser-Sitzung ' + (this.fp ? 'mit' : 'ohne') + ' Fingerprint, ' + Object.keys(jar).length + ' Cookies');
  }

  start() {
    this.sessionReady = this._browserSession();
    const { publicKey, privateKey } = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
    this.priv = privateKey;
    const spki = publicKey.export({ type: 'spki', format: 'der' }).toString('base64');
    const ws = new WebSocket('wss://remote-auth-gateway.discord.gg/?v=2', {
      headers: { Origin: 'https://discord.com', 'User-Agent': UA },
    });
    this.ws = ws;
    ws.on('message', (raw) => {
      let m;
      try { m = JSON.parse(raw.toString()); } catch (e) { return; }
      this._msg(m, spki).catch((e) => this._fail('QR-Anmeldung: ' + e.message));
    });
    ws.on('close', (code) => {
      clearInterval(this.timer);
      if (this.ticket && !this.done) {
        // Gateway ist fertig, wir warten nur noch aufs Captcha – höchstens 4 Minuten
        if (!this.capTimer) this.capTimer = setTimeout(() => { if (!this.done) this._fail('Captcha nicht rechtzeitig gelöst, bitte neu anmelden'); }, 240000);
        return;
      }
      if (!this.done) this._fail('QR-Code abgelaufen (' + code + '), bitte neu laden');
    });
    ws.on('error', (e) => this.log('QR-Login-Fehler: ' + e.message));
  }

  stop() {
    this.done = true;
    clearTimeout(this.capTimer);
    clearInterval(this.timer);
    if (this.ws) { try { this.ws.close(); } catch (e) { /* egal */ } }
  }

  // Ticket gegen das Token tauschen. Verlangt Discord ein Captcha, wird es am iPhone
  // von Hand gelöst (zweiter QR-Code) und dann mit solveCaptcha() nachgereicht.
  async _exchange(cap) {
    let res;
    try {
      await this.sessionReady;
      const h = { Referer: 'https://discord.com/login', 'X-Debug-Options': 'bugReporterEnabled' };
      if (this.cookie) h.Cookie = this.cookie;
      if (this.fp) h['X-Fingerprint'] = this.fp;
      if (cap) {
        h['X-Captcha-Key'] = cap.key;
        if (cap.rqtoken) h['X-Captcha-Rqtoken'] = cap.rqtoken;
        if (cap.session) h['X-Captcha-Session-Id'] = cap.session;
      }
      res = await this.rest.rest('POST', '/users/@me/remote-auth/login', { ticket: this.ticket }, { noAuth: true, headers: h });
    } catch (e) {
      const d = e.data || {};
      if (d.captcha_key || d.captcha_sitekey) {
        this.log('QR: Captcha verlangt (' + JSON.stringify(d.captcha_key || '') + ', Dienst ' + (d.captcha_service || '?') + ')' + (cap ? ' – auch nach dem Lösen' : ''));
        if (cap && !d.captcha_sitekey) { this._fail('Captcha wurde nicht angenommen, bitte neu anmelden'); return; }
        this.captcha = { sitekey: d.captcha_sitekey, rqdata: d.captcha_rqdata || '', rqtoken: d.captcha_rqtoken || '', session: d.captcha_session_id || '', service: d.captcha_service || 'hcaptcha' };
        this.emit('captcha', this.captcha);
      } else {
        this._fail('Anmeldung abgelehnt: ' + e.message);
      }
      return;
    }
    const token = this._decrypt(res.encrypted_token).toString('utf8');
    this.done = true;
    this.emit('token', token);
    this.stop();
  }

  solveCaptcha(key) {
    if (this.done || !this.captcha) return Promise.resolve(false);
    const c = this.captcha;
    this.captcha = null;
    return this._exchange({ key, rqtoken: c.rqtoken, session: c.session }).then(() => true);
  }

  _decrypt(b64) {
    return crypto.privateDecrypt({ key: this.priv, padding: crypto.constants.RSA_PKCS1_OAEP_PADDING, oaepHash: 'sha256' },
      Buffer.from(b64, 'base64'));
  }

  _send(o) { if (this.ws && this.ws.readyState === WebSocket.OPEN) this.ws.send(JSON.stringify(o)); }

  _fail(t) {
    if (this.done) return;
    this.done = true;
    this.log(t);
    this.emit('fail', t);
    this.stop();
  }

  async _msg(m, spki) {
    switch (m.op) {
      case 'hello':
        this.timer = setInterval(() => this._send({ op: 'heartbeat' }), m.heartbeat_interval || 41250);
        this._send({ op: 'init', encoded_public_key: spki });
        break;
      case 'nonce_proof': {
        const nonce = this._decrypt(m.encrypted_nonce);
        const proof = crypto.createHash('sha256').update(nonce).digest('base64url');
        this._send({ op: 'nonce_proof', proof });
        break;
      }
      case 'pending_remote_init':
        this.emit('qr', 'https://discord.com/ra/' + m.fingerprint);
        break;
      case 'pending_ticket': {
        const s = this._decrypt(m.encrypted_user_payload).toString('utf8').split(':');
        // id:discriminator:avatar:username
        this.emit('user', { id: s[0], avatar: s[2] || '', name: s.slice(3).join(':') });
        break;
      }
      case 'pending_login':
        this.ticket = m.ticket;
        await this._exchange(null);
        break;
      case 'pending_finish': {
        // ältere Form: Token kommt direkt
        const token = this._decrypt(m.encrypted_token).toString('utf8');
        this.done = true;
        this.emit('token', token);
        this.stop();
        break;
      }
      case 'cancel':
        this._fail('Anmeldung am Handy abgebrochen');
        break;
      case 'heartbeat_ack':
        break;
      default:
        break;
    }
  }
}

module.exports = { QrLogin };
