'use strict';
// Discord-Verbindung mit dem eigenen Nutzerkonto: Gateway (WebSocket) + REST.
// Verhält sich wie der Web-Client im Browser (gleiche Kennung, gleiche Abläufe),
// schickt nichts automatisch außer dem, was die App auslöst.

const { EventEmitter } = require('events');
const WebSocket = require('ws');

const API = 'https://discord.com/api/v9';
const UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/142.0.0.0 Safari/537.36';
const BROWSER_VERSION = '142.0.0.0';
// DEDUPE_USER_OBJECTS | VERSIONED_READ_STATES | CLIENT_STATE_V2
const CAPABILITIES = 16 | 4 | 1024;

function superProps(build) {
  return {
    os: 'Windows', browser: 'Chrome', device: '', system_locale: 'de',
    has_client_mods: false,
    browser_user_agent: UA, browser_version: BROWSER_VERSION, os_version: '10',
    referrer: '', referring_domain: '', referrer_current: '', referring_domain_current: '',
    release_channel: 'stable', client_build_number: build, client_event_source: null,
  };
}

// Aktuelle Build-Nummer des Web-Clients aus dessen Skripten lesen (wie andere Clients auch).
async function fetchBuildNumber(log) {
  try {
    const html = await (await fetch('https://discord.com/app', { headers: { 'User-Agent': UA } })).text();
    const srcs = [...html.matchAll(/<script[^>]+src="(\/assets\/[^"]+\.js)"/g)].map((m) => m[1]);
    for (const s of srcs.reverse().slice(0, 12)) {
      const js = await (await fetch('https://discord.com' + s, { headers: { 'User-Agent': UA } })).text();
      const m = js.match(/build_?[nN]umber["':\s,]+["']?(\d{5,7})/) || js.match(/buildNumber\D{1,6}(\d{5,7})/);
      if (m) return parseInt(m[1], 10);
    }
  } catch (e) {
    log('Build-Nummer nicht lesbar: ' + e.message);
  }
  return 0;
}

class Discord extends EventEmitter {
  constructor(opts) {
    super();
    this.token = opts.token || '';
    this.log = opts.log || console.log;
    this.build = opts.build || 0;
    this.ws = null;
    this.seq = null;
    this.sessionId = null;
    this.resumeUrl = null;
    this.hbTimer = null;
    this.hbAcked = true;
    this.ready = false;
    this.stopped = true;
    this.backoff = 2000;
    this.status = 'online';
    this.rlUntil = {};          // Route -> Zeitpunkt
  }

  props() { return superProps(this.build || 470000); }
  superHeader() { return Buffer.from(JSON.stringify(this.props())).toString('base64'); }

  // ---------------------------------------------------------------- REST
  async rest(method, path, body, opt) {
    opt = opt || {};
    const route = method + ' ' + path.replace(/\d{15,}/g, ':id');
    for (let attempt = 0; attempt < 4; attempt++) {
      const wait = (this.rlUntil[route] || 0) - Date.now();
      if (wait > 0) await new Promise((r) => setTimeout(r, wait));
      const headers = {
        'User-Agent': UA,
        'X-Super-Properties': this.superHeader(),
        'X-Discord-Locale': 'de',
        'X-Discord-Timezone': 'Europe/Berlin',
        'Accept-Language': 'de',
        Origin: 'https://discord.com',
        Referer: 'https://discord.com/channels/@me',
      };
      if (this.token && !opt.noAuth) headers.Authorization = this.token;
      if (opt.headers) Object.assign(headers, opt.headers);
      let payload;
      if (body !== undefined && body !== null) { headers['Content-Type'] = 'application/json'; payload = JSON.stringify(body); }
      const r = await fetch(API + path, { method, headers, body: payload });
      const rem = r.headers.get('x-ratelimit-remaining');
      const after = r.headers.get('x-ratelimit-reset-after');
      if (rem === '0' && after) this.rlUntil[route] = Date.now() + parseFloat(after) * 1000;
      if (r.status === 429) {
        let ra = 1;
        try { ra = (await r.json()).retry_after || 1; } catch (e) { /* egal */ }
        this.log('Discord bremst (' + route + '), warte ' + ra + ' s');
        this.rlUntil[route] = Date.now() + ra * 1000;
        continue;
      }
      const txt = await r.text();
      let data = null;
      try { data = txt ? JSON.parse(txt) : null; } catch (e) { data = txt; }
      if (r.status === 401) {
        // Nur abmelden, wenn Discord das Token selbst ablehnt – nicht bei einzelnen Endpunkten
        if (path === '/users/@me' || /unauthori[sz]ed/i.test((data && data.message) || '')) {
          const chk = path === '/users/@me' ? r : await fetch(API + '/users/@me', { headers: { Authorization: this.token, 'User-Agent': UA } }).catch(() => null);
          if (chk && chk.status === 401) this.emit('unauthorized', 'REST ' + route);
          else this.log('401 bei ' + route + ', Token selbst ist aber gültig');
        } else this.log('401 bei ' + route + ': ' + ((data && data.message) || ''));
      }
      if (!r.ok) {
        const msg = (data && data.message) ? data.message : ('HTTP ' + r.status);
        const err = new Error(msg);
        err.status = r.status;
        err.data = data;
        throw err;
      }
      return data;
    }
    throw new Error('Discord bremst zu stark, später nochmal');
  }

  // Nachricht mit Datei (multipart/form-data)
  async sendFile(chId, payload, name, data, mime) {
    const fd = new FormData();
    fd.append('payload_json', JSON.stringify(Object.assign({}, payload, { attachments: [{ id: 0, filename: name }] })));
    fd.append('files[0]', new Blob([data], { type: mime || 'application/octet-stream' }), name);
    const headers = {
      'User-Agent': UA,
      'X-Super-Properties': this.superHeader(),
      'X-Discord-Locale': 'de',
      Authorization: this.token,
      Origin: 'https://discord.com',
      Referer: 'https://discord.com/channels/@me',
    };
    const r = await fetch(API + '/channels/' + chId + '/messages', { method: 'POST', headers, body: fd });
    const txt = await r.text();
    let data2 = null;
    try { data2 = txt ? JSON.parse(txt) : null; } catch (e) { data2 = txt; }
    if (!r.ok) {
      const err = new Error((data2 && data2.message) ? data2.message : ('HTTP ' + r.status));
      err.status = r.status;
      throw err;
    }
    return data2;
  }

  // ---------------------------------------------------------------- Gateway
  start() {
    if (!this.token) return;
    this.stopped = false;
    this._connect(false);
  }

  stop() {
    this.stopped = true;
    this.ready = false;
    clearInterval(this.hbTimer);
    if (this.ws) { try { this.ws.close(1000); } catch (e) { /* egal */ } }
    this.ws = null;
    this.sessionId = null;
    this.seq = null;
  }

  send(op, d) {
    if (this.ws && this.ws.readyState === WebSocket.OPEN) this.ws.send(JSON.stringify({ op, d }));
  }

  _connect(resume) {
    const base = (resume && this.resumeUrl) ? this.resumeUrl : 'wss://gateway.discord.gg';
    const url = base + '/?encoding=json&v=9';
    this.log('Gateway: verbinde' + (resume ? ' (fortsetzen)' : ''));
    const ws = new WebSocket(url, { headers: { 'User-Agent': UA, Origin: 'https://discord.com' }, maxPayload: 256 << 20 });
    this.ws = ws;
    ws.on('message', (raw) => {
      let p;
      try { p = JSON.parse(raw.toString('utf8')); } catch (e) { return; }
      this._packet(p, resume);
    });
    ws.on('close', (code, reason) => {
      if (this.ws !== ws) return;
      clearInterval(this.hbTimer);
      this.ready = false;
      this.emit('down');
      this.log('Gateway zu (' + code + (reason && reason.length ? ' ' + reason : '') + ')');
      if (this.stopped) return;
      if (code === 4004) { this.log('Token ungültig – bitte neu anmelden'); this.stopped = true; this.emit('unauthorized', 'Gateway 4004'); return; }
      const canResume = this.sessionId && ![4007, 4009, 4010, 4011, 4012, 4013, 4014].includes(code);
      if (!canResume) { this.sessionId = null; this.seq = null; }
      setTimeout(() => { if (!this.stopped) this._connect(!!canResume); }, this.backoff);
      this.backoff = Math.min(this.backoff * 2, 60000);
    });
    ws.on('error', (e) => this.log('Gateway-Fehler: ' + e.message));
  }

  _identify() {
    this.send(2, {
      token: this.token,
      capabilities: CAPABILITIES,
      properties: this.props(),
      presence: { status: this.away ? 'invisible' : this.status, since: 0, activities: [], afk: false },
      compress: false,
      client_state: { guild_versions: {} },
    });
  }

  _packet(p, resume) {
    if (p.s !== null && p.s !== undefined) this.seq = p.s;
    switch (p.op) {
      case 10: {
        const iv = p.d.heartbeat_interval;
        clearInterval(this.hbTimer);
        this.hbAcked = true;
        setTimeout(() => this.send(1, this.seq), Math.floor(iv * Math.random()));
        this.hbTimer = setInterval(() => {
          if (!this.hbAcked) { this.log('Gateway: kein Herzschlag-Echo, neu verbinden'); try { this.ws.terminate(); } catch (e) { /* egal */ } return; }
          this.hbAcked = false;
          this.send(1, this.seq);
        }, iv);
        if (resume && this.sessionId) this.send(6, { token: this.token, session_id: this.sessionId, seq: this.seq });
        else this._identify();
        break;
      }
      case 11: this.hbAcked = true; break;
      case 1: this.send(1, this.seq); break;
      case 7: this.log('Gateway: Discord bittet um Neuverbindung'); try { this.ws.close(4000); } catch (e) { /* egal */ } break;
      case 9:
        this.log('Gateway: Sitzung ungültig' + (p.d ? ' (fortsetzbar)' : ''));
        if (!p.d) { this.sessionId = null; this.seq = null; }
        setTimeout(() => { if (p.d && this.sessionId) this.send(6, { token: this.token, session_id: this.sessionId, seq: this.seq }); else this._identify(); }, 1500 + Math.random() * 3000);
        break;
      case 0:
        if (p.t === 'READY') {
          this.sessionId = p.d.session_id;
          this.resumeUrl = p.d.resume_gateway_url || null;
          this.ready = true;
          this.backoff = 2000;
        } else if (p.t === 'RESUMED') {
          this.ready = true;
          this.backoff = 2000;
          this.log('Gateway: fortgesetzt');
        }
        this.emit('dispatch', p.t, p.d);
        break;
      default: break;
    }
  }

  setStatus(status) {
    this.status = status;
    this._presence();
  }
  setCustomStatus(text) {
    this.customStatus = text || '';
    this._presence();
  }
  // N8 nicht verbunden -> bei Discord als offline zeigen (gewählter Status bleibt gespeichert)
  setAway(on) {
    if (!!on === !!this.away) return;
    this.away = !!on;
    this._presence();
  }
  _presence() {
    if (this.away) { this.send(3, { status: 'invisible', since: 0, activities: [], afk: true }); return; }
    const activities = this.customStatus ? [{ type: 4, name: 'Custom Status', state: this.customStatus }] : [];
    this.send(3, { status: this.status || 'online', since: 0, activities, afk: false });
  }

  voiceState(guildId, channelId, mute, deaf) {
    this.send(4, { guild_id: guildId, channel_id: channelId, self_mute: !!mute, self_deaf: !!deaf, self_video: false });
  }
}

module.exports = { Discord, fetchBuildNumber, UA, API, superProps };
