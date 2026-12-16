#!/usr/bin/env node
'use strict';
// n8-discord – Brücke zwischen dem Discord-Client auf dem Nokia N8 und Discord.
//
//   node bridge.js                 Dienst starten
//   node bridge.js --token         Token von Hand eintragen (wird abgefragt)
//   node bridge.js --logout        Token löschen
//   node bridge.js --check         Abhängigkeiten prüfen (Sprache, DAVE, Bilder)
//
// Einstellungen über Umgebungsvariablen (siehe n8-discord.service).

const fs = require('fs');
const path = require('path');
const nacl = require('tweetnacl');

const VERSION = '0.4.4';
const HERE = __dirname;
const STATE_DIR = process.env.N8CORD_STATE || '/var/lib/n8-discord';
const PORT = parseInt(process.env.N8CORD_PORT || '8571', 10);
const HOST = process.env.N8CORD_HOST || '0.0.0.0';
const KEY_FILE = process.env.N8CORD_KEY || path.join(HERE, 'keys', 'server.key');
const PAIR_FILE = process.env.N8CORD_PAIR || path.join(HERE, 'keys', 'pair.txt');
const TOKEN_FILE = path.join(STATE_DIR, 'token');

function log(t) { console.log(new Date().toISOString().slice(11, 19) + ' ' + t); }

fs.mkdirSync(STATE_DIR, { recursive: true, mode: 0o700 });

// ------------------------------------------------------------------ Kommandozeile
const arg = process.argv[2] || '';
if (arg === '--token') {
  process.stdout.write('Discord-Token einfügen und Enter drücken:\n');
  let buf = '';
  process.stdin.on('data', async (d) => {
    buf += d.toString();
    if (!buf.includes('\n')) return;
    process.stdin.pause();
    // Was beim Kopieren gern mitkommt: "authorization:", Anführungszeichen, Leerzeichen, Zeilenumbrüche
    let t = buf.replace(/[\r\n]/g, ' ').trim().replace(/^authorization\s*:?\s*/i, '').replace(/^bearer\s+/i, '').replace(/^["']+|["']+$/g, '').replace(/\s+/g, '');
    if (t.length < 50 || !/^[A-Za-z0-9_\-.]+$/.test(t)) {
      console.log('Das sieht nicht wie ein Token aus (' + t.length + ' Zeichen). Nichts gespeichert.');
      process.exit(1);
    }
    console.log('Prüfe das Token bei Discord (' + t.length + ' Zeichen, ' + (t.split('.').length) + ' Teile) …');
    try {
      const { UA } = require('./lib/dc');
      const r = await fetch('https://discord.com/api/v9/users/@me', { headers: { Authorization: t, 'User-Agent': UA } });
      const j = await r.json().catch(() => ({}));
      if (r.status === 401) { console.log('Discord sagt: Token ungültig (401). Nichts gespeichert. Ganzen Wert hinter "authorization" kopieren und darauf achten, dass er nicht abgeschnitten ist.'); process.exit(1); }
      if (!r.ok) { console.log('Discord antwortet ' + r.status + ' (' + (j.message || '') + ') – speichere trotzdem.'); }
      else console.log('Gültig: ' + (j.global_name || j.username) + ' (@' + j.username + ')');
    } catch (e) {
      console.log('Konnte Discord nicht fragen (' + e.message + ') – speichere trotzdem.');
    }
    fs.writeFileSync(TOKEN_FILE, t, { mode: 0o600 });
    console.log('Gespeichert.');
    process.exit(0);
  });
  return;
}
if (arg === '--logout') {
  try { fs.unlinkSync(TOKEN_FILE); } catch (e) { /* war nicht da */ }
  console.log('Token gelöscht. Jetzt: systemctl restart n8-discord');
  process.exit(0);
}
if (arg === '--check') {
  const v = require('@discordjs/voice');
  console.log(v.generateDependencyReport());
  try { require('sharp'); console.log('sharp (Bilder): ok'); } catch (e) { console.log('sharp (Bilder): FEHLT'); }
  try { require('@snazzah/davey'); console.log('davey (DAVE-Verschlüsselung): ok'); } catch (e) { console.log('davey: FEHLT – ohne DAVE keine Sprachkanäle'); }
  process.exit(0);
}

// ------------------------------------------------------------------ Teile
const { LinkServer } = require('./lib/proto');
const { Discord, fetchBuildNumber } = require('./lib/dc');
const { QrLogin } = require('./lib/qrlogin');
const { CaptchaPage } = require('./lib/captcha');
const CAP_PORT = parseInt(process.env.N8CORD_CAPTCHA_PORT || '8572', 10);
const capPage = new CaptchaPage(CAP_PORT, (t) => log(t));
// Adresse, unter der das iPhone die Captcha-Seite erreicht: eingestellt, sonst die Server-Adresse,
// über die das N8 gerade verbunden ist
function captchaBase() {
  if (process.env.N8CORD_CAPTCHA_URL) return process.env.N8CORD_CAPTCHA_URL.replace(/\/$/, '');
  let ip = client && client.sock ? String(client.sock.localAddress || '') : '';
  ip = ip.replace(/^::ffff:/, '');
  if (!ip || ip === '127.0.0.1' || ip === '::1') ip = '45.129.183.3';
  if (ip.includes(':')) ip = '[' + ip + ']';
  return 'http://' + ip + ':' + CAP_PORT;
}
const { State, snowTime, cmpId, colorHex, P } = require('./lib/state');
const { Media } = require('./lib/media');
const { Voice } = require('./lib/voice');
const R = require('./lib/render');

const sk = fs.readFileSync(KEY_FILE);
if (sk.length !== 32) { log('Server-Schlüssel ' + KEY_FILE + ' ist kaputt (32 Byte erwartet)'); process.exit(1); }
const pair = fs.existsSync(PAIR_FILE) ? fs.readFileSync(PAIR_FILE, 'utf8').trim() : '';

const link = new LinkServer({ sk, pair, version: VERSION, clientsFile: path.join(STATE_DIR, 'geraete.txt'), log });
const dc = new Discord({ log, build: parseInt(process.env.N8CORD_BUILD || '0', 10) });
const st = new State();
const media = new Media(path.join(STATE_DIR, 'bilder'), log);
const voice = new Voice(dc, log);

let EMOJI_CATS = null;
const uploads = new Map();   // Datei-Uploads vom N8: id -> { ch, name, buf, got, ... }
let nextUpload = 1;   // aufbereitete Emoji-Liste (aus lib/emoji-data.json)
let client = null;          // aktuell verbundenes N8
let focus = { g: null, ch: null };
let qr = null;
let voiceGoneTimer = null;
// Ist das N8 weg (App zu, Handy offline), steht man bei Discord nach kurzer Zeit als offline da.
const AWAY_MS = 90000;
let awayTimer = setTimeout(() => { if (!client) { dc.setAway(true); log('N8 nicht verbunden – bei Discord offline'); } }, AWAY_MS);
const unreadTimers = new Map();

function ev(e, d) { if (client) client.json({ t: 'ev', e, d }); }

// ------------------------------------------------------------------ Anmeldung
function loadToken() {
  try { return fs.readFileSync(TOKEN_FILE, 'utf8').trim(); } catch (e) { return ''; }
}

function startDiscord() {
  dc.token = loadToken();
  if (!dc.token) { log('Kein Discord-Token – Anmeldung über die App (QR-Code) oder --token'); return; }
  dc.start();
}

dc.on('unauthorized', (why) => {
  log('Discord lehnt das Token ab (' + (why || '?') + ') – abgemeldet');
  dc.stop();
  try { fs.unlinkSync(TOKEN_FILE); } catch (e) { /* egal */ }
  dc.token = '';
  st.reset();
  ev('login', { ok: false, needLogin: true, error: 'Discord hat die Anmeldung beendet. Bitte neu anmelden.' });
});

async function qrPng(url, scale) {
  const QR = require('qrcode');
  const png = await QR.toBuffer(url, { errorCorrectionLevel: 'L', margin: 2, scale, color: { dark: '#000000', light: '#ffffff' } });
  return png.toString('base64');
}

// QR-Anmeldung: Das N8 zeigt EINEN Code für die iPhone-Kamera. Er öffnet die Anmeldeseite der
// Brücke; dort geht es per Knopf in die Discord-App, und ein Captcha erscheint auf derselben Seite.
// Ersatzweise kann das N8 den Discord-Code (für „QR-Code scannen“ in der Discord-App) zeigen.
function startQr() {
  if (qr) qr.stop();
  const q = new QrLogin(dc, log);
  qr = q;
  const pageUrl = captchaBase() + capPage.session();
  q.on('qr', async (url) => {
    capPage.setRa(url);
    try {
      ev('qr', { png: await qrPng(pageUrl, 6), alt: await qrPng(url, 7) });
    } catch (e) { ev('login', { ok: false, error: 'QR-Code: ' + e.message }); }
  });
  q.on('user', (u) => {
    capPage.setPhase('confirm', { who: u.name });
    ev('qruser', { name: u.name, av: 'a:' + u.id + ':' + u.avatar });
  });
  // Captcha verlangt: erscheint auf der Anmeldeseite am iPhone
  q.on('captcha', (cap) => {
    if (cap.service && cap.service !== 'hcaptcha') log('Captcha-Dienst ' + cap.service + ' – versuche es trotzdem');
    capPage.offer(cap, (key) => {
      log('Captcha am iPhone gelöst – melde an');
      ev('qrstate', { s: 'prüfe' });
      q.solveCaptcha(key).catch((e) => ev('login', { ok: false, error: 'Captcha: ' + e.message }));
    });
    log('Captcha wartet auf der Anmeldeseite (' + pageUrl.replace(/\/l\/.*/, '') + ')');
    ev('qrstate', { s: 'captcha' });
  });
  q.on('token', (t) => {
    fs.writeFileSync(TOKEN_FILE, t, { mode: 0o600 });
    log('QR-Anmeldung erfolgreich');
    capPage.done();
    qr = null;
    dc.stop();
    startDiscord();
  });
  q.on('fail', (t) => { capPage.fail(t); if (qr === q) qr = null; ev('login', { ok: false, error: t }); });
  q.start();
}

// ------------------------------------------------------------------ Gateway-Ereignisse
dc.on('down', () => ev('gw', { up: false }));

dc.on('dispatch', (t, d) => {
  try { onDispatch(t, d); } catch (e) { log('Fehler bei ' + t + ': ' + (e && e.stack || e)); }
});

function onDispatch(t, d) {
  switch (t) {
    case 'READY':
      st.ready(d);
      dc.userId = st.me.id;
      if (d.user_settings && d.user_settings.custom_status && d.user_settings.custom_status.text) dc.customStatus = d.user_settings.custom_status.text;
      log('Angemeldet als ' + (st.me.global || st.me.username) + ' (' + st.guilds.size + ' Server, ' + [...st.channels.values()].filter((c) => !c.guildId).length + ' DMs)');
      ev('login', { ok: true, me: meInfo() });
      ev('gw', { up: true });
      ev('home', homeData());
      break;
    case 'READY_SUPPLEMENTAL':
      st.supplemental(d);
      ev('homechg', {});
      break;
    case 'PRESENCE_UPDATE': {
      const uid = d.user && d.user.id;
      if (d.user && d.user.username) st.addUser(d.user);
      if (uid) st.setActivity(uid, d.activities);
      if (uid && uid !== st.me.id && st.setPresence(uid, d.status)) ev('presence', { u: uid, s: st.presence(uid) });
      break;
    }
    case 'RESUMED':
      ev('gw', { up: true });
      break;
    case 'GUILD_CREATE':
      st.addGuild(d);
      ev('homechg', {});
      break;
    case 'GUILD_UPDATE': st.addGuild(d); ev('homechg', {}); break;
    case 'GUILD_DELETE': if (!d.unavailable) { st.removeGuild(d.id); ev('homechg', {}); } break;
    case 'GUILD_EMOJIS_UPDATE': { const G = st.guilds.get(d.guild_id); if (G) st.setEmojis(G, d.emojis); break; }
    case 'GUILD_ROLE_CREATE': case 'GUILD_ROLE_UPDATE': st.addRole(d.guild_id, d.role); break;
    case 'GUILD_ROLE_DELETE': { const G = st.guilds.get(d.guild_id); if (G) G.roles.delete(d.role_id); break; }
    case 'GUILD_MEMBER_UPDATE': st.addMember(d.guild_id, d); if (d.user && d.user.id === st.me.id) ev('chanchg', { g: d.guild_id }); break;
    case 'CHANNEL_CREATE': case 'CHANNEL_UPDATE':
      st.addChannel(d, d.guild_id);
      ev(d.guild_id ? 'chanchg' : 'homechg', { g: d.guild_id || null });
      break;
    case 'THREAD_CREATE': case 'THREAD_UPDATE': st.addChannel(d, d.guild_id); break;
    case 'THREAD_DELETE': st.removeChannel(d.id); break;
    case 'THREAD_LIST_SYNC': for (const t of d.threads || []) st.addChannel(t, d.guild_id); break;
    case 'CHANNEL_DELETE': st.removeChannel(d.id); ev(d.guild_id ? 'chanchg' : 'homechg', { g: d.guild_id || null }); break;
    case 'CHANNEL_RECIPIENT_ADD': case 'CHANNEL_RECIPIENT_REMOVE': break;
    case 'USER_UPDATE': st.addUser(d); break;
    case 'USER_GUILD_SETTINGS_UPDATE': st.guildSettings(d); break;
    case 'RELATIONSHIP_ADD':
    case 'RELATIONSHIP_UPDATE':
      if (d.user) st.addUser(d.user);
      st.relationships.set(d.id, { type: d.type, nickname: d.nickname || '' });
      if (t === 'RELATIONSHIP_ADD' && d.type === 3) ev('notify', { title: 'Freundschaftsanfrage', text: (st.userName(d.id) || 'Jemand') + ' möchte dein Freund sein', ch: '', g: null, dm: false, friend: true });
      ev('friends', {});
      break;
    case 'RELATIONSHIP_REMOVE': st.relationships.delete(d.id); ev('friends', {}); break;
    case 'MESSAGE_CREATE': onMessage(d); break;
    case 'MESSAGE_UPDATE':
      if (d.channel_id === focus.ch && d.author) ev('msgupd', { m: msgOut(d) });
      else if (d.channel_id === focus.ch) refetchMessage(d.channel_id, d.id);
      break;
    case 'MESSAGE_DELETE': if (d.channel_id === focus.ch) ev('msgdel', { ch: d.channel_id, id: d.id }); break;
    case 'MESSAGE_DELETE_BULK': if (d.channel_id === focus.ch) for (const id of d.ids) ev('msgdel', { ch: d.channel_id, id }); break;
    case 'MESSAGE_REACTION_ADD': case 'MESSAGE_REACTION_REMOVE': case 'MESSAGE_REACTION_REMOVE_ALL':
      if (d.channel_id === focus.ch) refetchMessage(d.channel_id, d.message_id);
      break;
    case 'MESSAGE_ACK': {
      st.read.set(d.channel_id, { last: d.message_id, mentions: d.mention_count || 0 });
      unreadChanged(d.channel_id);
      break;
    }
    case 'TYPING_START':
      if (d.channel_id === focus.ch && d.user_id !== st.me.id) {
        if (d.member) st.addMember(d.guild_id, d.member);
        ev('typing', { ch: d.channel_id, n: st.userName(d.user_id, d.guild_id) || 'Jemand' });
      }
      break;
    case 'VOICE_STATE_UPDATE':
      st.voiceState(d);
      voice.onVoiceStateUpdate(d);
      if (d.user_id === st.me.id && !d.channel_id && voice.conn && voice.status === 'verbunden') {
        log('Sprache: von Discord getrennt (anderes Gerät oder Kanal gelöscht)');
        voice.leave();
      }
      ev('vstate', { g: d.guild_id || null });
      if (!d.guild_id && voice.dm) voiceEvent();
      break;
    case 'VOICE_SERVER_UPDATE': log('Sprache: Server-Zuweisung ' + (d.endpoint || '(keiner)')); voice.onVoiceServerUpdate(d).catch((e) => log('Sprache: ' + e.message)); break;
    case 'CALL_CREATE':
    case 'CALL_UPDATE': {
      for (const v of d.voice_states || []) st.voiceState(Object.assign({}, v, { guild_id: null }));
      const before = st.calls.get(d.channel_id);
      const wasRinging = before && before.ringing.indexOf(st.me.id) >= 0;
      st.calls.set(d.channel_id, { ringing: (d.ringing || []).slice() });
      const ringing = (d.ringing || []).indexOf(st.me.id) >= 0;
      if (ringing !== wasRinging || t === 'CALL_CREATE') callEvent(d.channel_id);
      if (ringing && !wasRinging) log('Eingehender Anruf in ' + (st.channelName(d.channel_id) || d.channel_id));
      break;
    }
    case 'CALL_DELETE':
      st.calls.delete(d.channel_id);
      for (const [uid, v] of st.dmVoice) if (v.ch === d.channel_id) st.dmVoice.delete(uid);
      callEvent(d.channel_id);
      break;
    default: break;
  }
}

function meInfo() {
  return { id: st.me.id, n: st.me.global || st.me.username, u: st.me.username, av: st.avatarKey(st.me.id), status: dc.status, cs: dc.customStatus || '' };
}

// ------------------------------------------------------------------ Nachrichten
function ctxFor(gid) {
  return {
    me: st.me ? st.me.id : '',
    users: (id) => st.userName(id, gid),
    channels: (id) => st.channelName(id),
    roles: (id) => {
      const G = gid && st.guilds.get(gid);
      const r = G && G.roles.get(id);
      return r ? { name: r.name, color: colorHex(r.color) } : null;
    },
  };
}

const SYSTEM = {
  1: 'hat jemanden hinzugefügt', 2: 'hat jemanden entfernt', 3: 'hat angerufen', 4: 'hat den Namen geändert',
  5: 'hat das Symbol geändert', 6: 'hat eine Nachricht angeheftet', 7: 'ist dem Server beigetreten', 8: 'hat den Server geboostet',
  9: 'hat den Server geboostet', 10: 'hat den Server geboostet', 11: 'hat den Server geboostet', 18: 'hat einen Thread gestartet',
  24: 'AutoMod', 46: 'Umfrage beendet',
};

function msgOut(m) {
  const gid = m.guild_id || (st.channels.get(m.channel_id) || {}).guildId || null;
  if (m.author) st.addUser(m.author);
  if (m.member && m.author) st.addMember(gid, Object.assign({ user: m.author }, m.member));
  for (const u of m.mentions || []) { st.addUser(u); if (u.member) st.addMember(gid, Object.assign({ user: u }, u.member)); }
  const ctx = ctxFor(gid);
  const aid = m.author ? m.author.id : '0';
  const o = {
    id: m.id, ch: m.channel_id,
    a: { id: aid, n: st.userName(aid, gid) || (m.author && m.author.username) || '?', av: st.avatarKey(aid), bot: !!(m.author && m.author.bot) },
    t: m.timestamp ? Date.parse(m.timestamp) : snowTime(m.id),
    ed: !!m.edited_timestamp,
    h: R.render(m.content || '', ctx),
    me: aid === (st.me && st.me.id),
    pin: !!m.pinned,
    mn: mentionsMe(m, gid),
  };
  if (m.type && m.type !== 0 && m.type !== 19 && m.type !== 20 && m.type !== 23) {
    o.sys = SYSTEM[m.type] || 'Systemnachricht';
  }
  if (m.referenced_message) {
    const r = m.referenced_message;
    o.rp = { id: r.id, n: r.author ? (st.userName(r.author.id, gid) || r.author.username) : '', x: (R.plain(r.content, ctx) || (r.attachments && r.attachments.length ? 'Anhang' : '')).slice(0, 120) };
  } else if (m.message_reference && m.type === 19) {
    o.rp = { id: m.message_reference.message_id, n: '', x: 'Ursprüngliche Nachricht gelöscht' };
  }
  const at = [];
  for (const a of m.attachments || []) {
    const img = /^image\//.test(a.content_type || '') || /\.(png|jpe?g|gif|webp|bmp)$/i.test(a.filename || '');
    at.push({ k: 'u:' + (a.proxy_url || a.url), w: a.width || 0, h: a.height || 0, img, n: a.filename || '', sz: a.size || 0, url: a.url, vid: /^video\//.test(a.content_type || '') });
  }
  if (at.length) o.at = at;
  const em = [];
  for (const e of m.embeds || []) {
    if (e.type === 'image' || e.type === 'gifv') {
      const t = e.thumbnail || e.image;
      if (t && (t.proxy_url || t.url)) em.push({ img: 'u:' + (t.proxy_url || t.url), w: t.width || 0, h: t.height || 0, u: e.url || '' });
      continue;
    }
    const x = { ti: e.title || '', d: e.description ? R.render(e.description.slice(0, 600), ctx) : '', c: e.color ? colorHex(e.color) : '', u: e.url || '' };
    if (e.author && e.author.name) x.au = e.author.name;
    if (e.provider && e.provider.name) x.pr = e.provider.name;
    const t = e.image || e.thumbnail;
    if (t && (t.proxy_url || t.url)) { x.img = 'u:' + (t.proxy_url || t.url); x.w = t.width || 0; x.h = t.height || 0; }
    if (e.fields && e.fields.length) x.f = e.fields.slice(0, 6).map((f) => ({ n: f.name, v: R.render(String(f.value).slice(0, 300), ctx) }));
    if (x.ti || x.d || x.img || x.f) em.push(x);
  }
  if (em.length) o.em = em;
  if (m.sticker_items && m.sticker_items.length) o.stk = m.sticker_items.map((s) => s.format_type === 1 || s.format_type === 2 ? { n: s.name, k: 'u:https://media.discordapp.net/stickers/' + s.id + '.png?size=160' } : { n: s.name });
  if (m.reactions && m.reactions.length) {
    o.rx = m.reactions.map((r) => ({
      e: '<img src="img:' + (r.emoji.id ? 'c:' + r.emoji.id : 'e:' + R.emojiCode(r.emoji.name || '?')) + '" width="18" height="18">',
      raw: r.emoji.id ? r.emoji.name + ':' + r.emoji.id : r.emoji.name,
      n: r.count, me: !!r.me,
    }));
  }
  if (m.poll && m.poll.question) o.poll = { q: m.poll.question.text || '', a: (m.poll.answers || []).map((x) => (x.poll_media && x.poll_media.text) || '') };
  return o;
}

// Nachricht mit Ort (für Erwähnungen/Suche)
function annot(o) {
  const c = st.channels.get(o.ch);
  if (c) {
    o.cn = c.guildId ? '#' + (c.name || '') : st.channelName(c.id);
    o.g = c.guildId || '';
    const G = c.guildId ? st.guilds.get(c.guildId) : null;
    o.gn = G ? G.name : 'Direktnachricht';
  }
  return o;
}

function mentionsMe(m, gid) {
  if (!st.me) return false;
  if ((m.mentions || []).some((u) => u.id === st.me.id)) return true;
  if (m.mention_everyone) return true;
  if (gid && m.mention_roles && m.mention_roles.length) {
    const G = st.guilds.get(gid);
    const me = G && G.members.get(st.me.id);
    if (me && m.mention_roles.some((r) => me.roles.includes(r))) return true;
  }
  return false;
}

function onMessage(m) {
  const ch = st.channels.get(m.channel_id) || st.addChannel({ id: m.channel_id, type: m.guild_id ? 0 : 1, guild_id: m.guild_id }, m.guild_id);
  ch.lastMsg = m.id;
  const mine = m.author && st.me && m.author.id === st.me.id;
  const gid = m.guild_id || ch.guildId;
  if (mine) {
    st.read.set(m.channel_id, { last: m.id, mentions: 0 });
  } else {
    const isDm = !gid;
    const mn = mentionsMe(m, gid);
    if (isDm || mn) {
      const r = st.read.get(m.channel_id) || { last: '0', mentions: 0 };
      r.mentions = (r.mentions || 0) + 1;
      st.read.set(m.channel_id, r);
    }
    const muted = st.mutedChannels.has(m.channel_id) || (gid && st.mutedGuilds.has(gid) && !mn);
    if ((isDm || mn) && !muted) {
      const ctx = ctxFor(gid);
      const who = st.userName(m.author.id, gid) || m.author.username;
      let text = R.plain(m.content, ctx);
      if (!text && m.attachments && m.attachments.length) text = '📎 ' + (m.attachments[0].filename || 'Anhang');
      if (!text && m.sticker_items && m.sticker_items.length) text = 'Sticker: ' + m.sticker_items[0].name;
      const G = gid && st.guilds.get(gid);
      const title = isDm ? who : who + ' (#' + st.channelName(m.channel_id) + ', ' + (G ? G.name : '') + ')';
      ev('notify', { title, text: text.slice(0, 200), ch: m.channel_id, g: gid || null, av: st.avatarKey(m.author.id), dm: isDm });
    }
  }
  if (m.channel_id === focus.ch) ev('msg', { m: msgOut(m) });
  unreadChanged(m.channel_id);
}

async function refetchMessage(chId, id) {
  try {
    const list = await dc.rest('GET', '/channels/' + chId + '/messages?limit=1&around=' + id);
    const m = (list || []).find((x) => x.id === id);
    if (m && chId === focus.ch) ev('msgupd', { m: msgOut(m) });
  } catch (e) { /* egal */ }
}

function unreadChanged(chId) {
  if (unreadTimers.has(chId)) return;
  unreadTimers.set(chId, setTimeout(() => {
    unreadTimers.delete(chId);
    const c = st.channels.get(chId);
    if (!c) return;
    const d = { ch: chId, g: c.guildId || null, unread: st.isUnread(c), mentions: st.mentions(chId) };
    if (c.guildId) Object.assign(d, { gU: st.guildUnread(c.guildId) });
    ev('unread', d);
  }, 700));
}

// ------------------------------------------------------------------ Listen fürs N8
function homeData() {
  const guilds = [];
  const seen = new Set();
  const add = (id) => {
    const G = st.guilds.get(id);
    if (!G || seen.has(id) || !G.name) return;
    seen.add(id);
    const u = st.guildUnread(id);
    guilds.push({ id, n: G.name, ic: G.icon ? 'g:' + id + ':' + G.icon : '', ini: initials(G.name), u: u.unread, m: u.mentions, mut: st.mutedGuilds.has(id) });
  };
  for (const id of st.guildOrder) add(id);
  for (const id of st.guilds.keys()) add(id);
  const dms = [];
  for (const c of st.channels.values()) {
    if (c.guildId || (c.type !== 1 && c.type !== 3)) continue;
    const other = c.type === 1 ? c.recipients[0] : null;
    dms.push({
      id: c.id, n: st.channelName(c.id), grp: c.type === 3, uid: other || '', ps: other ? st.presence(other) : '',
      av: other ? st.avatarKey(other) : (c.icon ? 'u:https://cdn.discordapp.com/channel-icons/' + c.id + '/' + c.icon + '.png?size=64' : ''),
      t: c.lastMsg ? snowTime(c.lastMsg) : 0, u: st.isUnread(c), m: st.mentions(c.id), mut: st.mutedChannels.has(c.id),
      _k: c.lastMsg || c.id,
    });
  }
  dms.sort((a, b) => cmpId(b._k, a._k));
  for (const d of dms) delete d._k;
  return { me: st.me ? meInfo() : null, guilds, dms: dms.slice(0, 80) };
}

function initials(name) {
  return (name || '?').split(/\s+/).filter(Boolean).slice(0, 3).map((w) => [...w][0]).join('').slice(0, 4);
}

function channelList(gid) {
  const G = st.guilds.get(gid);
  if (!G) throw new Error('Server unbekannt');
  const all = [...st.channels.values()].filter((c) => c.guildId === gid);
  const cats = all.filter((c) => c.type === 4).sort((a, b) => a.pos - b.pos || cmpId(a.id, b.id));
  const items = all.filter((c) => [0, 2, 5, 13, 15].includes(c.type) && st.canView(c));
  const sortFn = (a, b) => {
    const va = (a.type === 2 || a.type === 13) ? 1 : 0, vb = (b.type === 2 || b.type === 13) ? 1 : 0;
    return va - vb || a.pos - b.pos || cmpId(a.id, b.id);
  };
  const out = [];
  const pushCh = (c, cat) => {
    const voiceCh = c.type === 2 || c.type === 13;
    const x = { id: c.id, n: c.name || '', ty: c.type, cat: cat || '', u: !voiceCh && st.isUnread(c), m: st.mentions(c.id), mut: st.mutedChannels.has(c.id) };
    if (voiceCh) {
      const p = st.perms(c);
      x.vm = st.voiceMembers(gid, c.id);
      x.can = (p & P.CONNECT) !== 0n;
    } else {
      x.ro = (st.perms(c) & P.SEND) === 0n;
      // aktive Threads dieses Kanals (bei Foren: die Beiträge)
      x.th = [...st.channels.values()].filter((t) => st.isThread(t) && t.parent === c.id && !t.archived).length;
      if (c.topic) x.top = R.plain(c.topic, ctxFor(gid)).slice(0, 140);
    }
    out.push(x);
  };
  items.filter((c) => !c.parent || !st.channels.has(c.parent)).sort(sortFn).forEach((c) => pushCh(c, ''));
  for (const cat of cats) {
    items.filter((c) => c.parent === cat.id).sort(sortFn).forEach((c) => pushCh(c, cat.name || ''));
  }
  return { g: gid, n: G.name, ic: G.icon ? 'g:' + gid + ':' + G.icon : '', list: out };
}

// ------------------------------------------------------------------ Sprache
voice.onChange = () => voiceEvent();
voice.onSpeaking = (uid, on) => ev('speaking', { u: uid, sp: on });   // kein Schlüssel "on" (in Qt 4.7 reserviert)

function voiceInfo() {
  const i = voice.info();
  const c = i.channel ? st.channels.get(i.channel) : null;
  const G = i.guild ? st.guilds.get(i.guild) : null;
  return Object.assign(i, {
    cn: i.dm ? st.channelName(i.channel) : (c ? c.name : ''),
    gn: i.dm ? 'Anruf' : (G ? G.name : ''),
    members: i.channel ? st.voiceMembers(i.dm ? null : i.guild, i.channel) : [],
  });
}
function voiceEvent() { ev('voice', voiceInfo()); }

// Anruf-Zustand einer DM/Gruppe an das N8 melden
function callEvent(chId) {
  const call = st.calls.get(chId);
  const c = st.channels.get(chId);
  let other = null;
  if (c && c.recipients && c.recipients.length) other = c.recipients[0];
  ev('call', {
    ch: chId,
    n: st.channelName(chId) || 'Anruf',
    av: other ? st.avatarKey(other) : '',
    active: !!call,
    ringing: !!(call && call.ringing.indexOf(st.me.id) >= 0),
    members: st.voiceMembers(null, chId),
    mine: voice.dm && voice.channelId === chId,
  });
  if (voice.dm && voice.channelId === chId) voiceEvent();
}

// ------------------------------------------------------------------ Anfragen vom N8
const handlers = {
  async hello(a, conn) {
    voice.attach((pkt) => { if (client === conn && conn.backlog() < 24000) conn.send(pkt); }, a.rate);
    return { v: VERSION, login: !!(dc.token && st.me), pending: !!(dc.token && !st.me), me: st.me ? meInfo() : null, gw: dc.ready };
  },
  async home() { if (!st.me) throw new Error('nicht angemeldet'); return homeData(); },
  async channels(a) {
    focus.g = a.g;
    // Tippen-Hinweise für diesen Server abonnieren (wie der Web-Client)
    dc.send(14, { guild_id: a.g, typing: true, activities: false, threads: false });
    return channelList(a.g);
  },
  async focus(a) { focus.ch = a.ch || null; if (a.g !== undefined) focus.g = a.g; return {}; },
  async messages(a) {
    focus.ch = a.ch;
    let q = '?limit=' + Math.min(50, a.n || 30);
    if (a.before) q += '&before=' + a.before;
    const list = await dc.rest('GET', '/channels/' + a.ch + '/messages' + q);
    let c = st.channels.get(a.ch);
    if (!c && !a.before) {
      // z. B. archivierter Thread: Kanal nachladen, damit Name und Rechte stimmen
      try { c = st.addChannel(await dc.rest('GET', '/channels/' + a.ch)); } catch (e) { /* egal */ }
    }
    const info = c ? { n: st.channelName(a.ch), g: c.guildId, ty: c.type, top: c.topic ? R.plain(c.topic, ctxFor(c.guildId)).slice(0, 200) : '', ro: c.guildId ? (st.perms(c) & P.SEND) === 0n : false, th: st.isThread(c), par: st.isThread(c) ? c.parent : null, att: c.guildId ? (st.perms(c) & P.ATTACH) !== 0n : true, mut: st.mutedChannels.has(a.ch), pinp: c.guildId ? (st.perms(c) & P.MANAGE_MESSAGES) !== 0n || (st.perms(c) & P.PIN) !== 0n : true } : {};
    if (c && st.isThread(c) && c.parent) { const par = st.channels.get(c.parent); if (par) info.pn = par.name; }
    return { ch: a.ch, info, msgs: (list || []).map(msgOut).reverse(), more: (list || []).length >= Math.min(50, a.n || 30) };
  },
  async send(a) {
    const body = { content: String(a.text || '').slice(0, 2000), nonce: String((BigInt(Date.now() - 1420070400000) << 22n)), tts: false, flags: 0 };
    if (a.reply) body.message_reference = { channel_id: a.ch, message_id: a.reply, fail_if_not_exists: false };
    if (a.reply && a.noping) body.allowed_mentions = { parse: ['users', 'roles', 'everyone'], replied_user: false };
    const m = await dc.rest('POST', '/channels/' + a.ch + '/messages', body);
    return { m: msgOut(m) };
  },
  async edit(a) { const m = await dc.rest('PATCH', '/channels/' + a.ch + '/messages/' + a.id, { content: String(a.text || '').slice(0, 2000) }); return { m: msgOut(m) }; },
  async del(a) { await dc.rest('DELETE', '/channels/' + a.ch + '/messages/' + a.id); return {}; },
  async typing(a) { await dc.rest('POST', '/channels/' + a.ch + '/typing'); return {}; },
  // Suche: DMs, Freunde (neue DM) und Textkanäle aller Server
  async find(a) {
    const q = String(a.q || '').toLowerCase().trim();
    if (!q) return { list: [] };
    const norm = (x) => String(x || '').toLowerCase();
    const hit = (x) => norm(x).includes(q);
    const out = [];
    const dmWith = new Map();
    for (const c of st.channels.values()) {
      if (c.guildId || (c.type !== 1 && c.type !== 3)) continue;
      if (c.type === 1 && c.recipients[0]) dmWith.set(c.recipients[0], c.id);
      const n = st.channelName(c.id);
      if (!hit(n)) continue;
      const other = c.type === 1 ? c.recipients[0] : null;
      out.push({ k: 'dm', id: c.id, n, sub: c.type === 3 ? 'Gruppe' : 'Direktnachricht', av: other ? st.avatarKey(other) : '', u: st.isUnread(c), t: c.lastMsg ? snowTime(c.lastMsg) : 0 });
    }
    for (const [uid, r] of st.relationships) {
      if (r.type !== 1 || dmWith.has(uid)) continue;
      const u = st.users.get(uid);
      if (!u) continue;
      if (!hit(r.nickname) && !hit(u.global) && !hit(u.username)) continue;
      out.push({ k: 'friend', id: uid, n: r.nickname || u.global || u.username, sub: 'Freund · neue Unterhaltung', av: st.avatarKey(uid), u: false, t: 0 });
    }
    for (const c of st.channels.values()) {
      if (!c.guildId || !st.isText(c) || !hit(c.name) || !st.canView(c)) continue;
      const G = st.guilds.get(c.guildId);
      out.push({ k: 'ch', id: c.id, g: c.guildId, n: c.name, sub: G ? G.name : '', av: '', u: st.isUnread(c), t: c.lastMsg ? snowTime(c.lastMsg) : 0 });
    }
    const rank = (x) => (norm(x.n).startsWith(q) ? 0 : 1);
    out.sort((x, y) => rank(x) - rank(y) || (y.u - x.u) || (y.t - x.t));
    return { list: out.slice(0, 40) };
  },
  // ---------------------------------------------------------------- 0.4.0
  async profile(a) {
    const uid = String(a.u || '');
    let p = null;
    try { p = await dc.rest('GET', '/users/' + uid + '/profile?with_mutual_guilds=true' + (a.g ? '&guild_id=' + a.g : '')); } catch (e) { log('Profil: ' + e.message); }
    const u = (p && p.user) || {};
    if (u.id) st.addUser(u);
    const out = {
      id: uid, n: st.userName(uid, a.g || null) || u.global_name || u.username || '?', u: u.username || (st.users.get(uid) || {}).username || '',
      av: st.avatarKey(uid), ps: uid === st.me.id ? dc.status : st.presence(uid), cs: uid === st.me.id ? (dc.customStatus || '') : (st.activity.get(uid) || ''),
      bio: p && p.user_profile && p.user_profile.bio ? R.render(p.user_profile.bio.slice(0, 600), ctxFor(a.g || null)) : '',
      pr: (p && p.user_profile && p.user_profile.pronouns) || '',
      bc: u.accent_color ? colorHex(u.accent_color) : (u.banner_color || ''),
      since: snowTime(uid), bot: !!u.bot, me: uid === st.me.id,
      rel: (st.relationships.get(uid) || {}).type || 0,
      mg: p && p.mutual_guilds ? p.mutual_guilds.map((x) => (st.guilds.get(x.id) || {}).name).filter(Boolean).slice(0, 8) : [],
      roles: [],
    };
    if (a.g && p && p.guild_member) {
      const G = st.guilds.get(a.g);
      if (G) out.roles = (p.guild_member.roles || []).map((r) => G.roles.get(r)).filter(Boolean).sort((x, y) => y.position - x.position).map((r) => ({ n: r.name, c: r.color ? colorHex(r.color) : '#b5bac1' })).slice(0, 10);
      if (p.guild_member.joined_at) out.joined = Date.parse(p.guild_member.joined_at);
    }
    for (const [cid, c] of st.channels) if (c.type === 1 && c.recipients[0] === uid) out.dm = cid;
    return out;
  },
  async pins(a) {
    let list = [];
    try {
      const r = await dc.rest('GET', '/channels/' + a.ch + '/messages/pins?limit=50');
      list = (r.items || []).map((x) => x.message);
    } catch (e) {
      list = await dc.rest('GET', '/channels/' + a.ch + '/pins');
    }
    return { list: list.map(msgOut) };
  },
  async pin(a) {
    const m = a.add ? 'PUT' : 'DELETE';
    try { await dc.rest(m, '/channels/' + a.ch + '/messages/pins/' + a.id); } catch (e) { await dc.rest(m, '/channels/' + a.ch + '/pins/' + a.id); }
    return {};
  },
  async search(a) {
    const q = encodeURIComponent(String(a.q || '').slice(0, 200));
    const c = st.channels.get(a.ch);
    const gid = a.g || (c && c.guildId);
    const url = gid ? '/guilds/' + gid + '/messages/search?content=' + q + (a.all ? '' : '&channel_id=' + a.ch) : '/channels/' + a.ch + '/messages/search?content=' + q;
    let r = await dc.rest('GET', url + '&offset=' + (a.off | 0));
    if (r && r.code === 110000) throw new Error('Discord baut den Suchindex noch auf – gleich nochmal versuchen');
    const list = [];
    for (const grp of (r && r.messages) || []) { const m = grp[0]; if (m) list.push(annot(msgOut(m))); }
    return { list, total: (r && r.total_results) || list.length };
  },
  async mentions(a) {
    const r = await dc.rest('GET', '/users/@me/mentions?limit=25&roles=true&everyone=true' + (a.before ? '&before=' + a.before : ''));
    return { list: (r || []).map((m) => annot(msgOut(m))) };
  },
  async friends() {
    const list = [];
    for (const [uid, r] of st.relationships) {
      if (r.type !== 1 && r.type !== 3 && r.type !== 4) continue;
      const u = st.users.get(uid) || {};
      list.push({ id: uid, n: r.nickname || st.userName(uid) || u.username || '?', u: u.username || '', av: st.avatarKey(uid), ps: st.presence(uid), cs: st.activity.get(uid) || '', ty: r.type });
    }
    const ord = (x) => (x.ty === 3 ? 0 : x.ty === 4 ? 1 : x.ps === 'offline' ? 3 : 2);
    list.sort((x, y) => ord(x) - ord(y) || x.n.localeCompare(y.n));
    return { list };
  },
  async 'friend.accept'(a) { await dc.rest('PUT', '/users/@me/relationships/' + a.u, {}); return {}; },
  async 'friend.remove'(a) { await dc.rest('DELETE', '/users/@me/relationships/' + a.u); st.relationships.delete(a.u); return {}; },
  async 'friend.add'(a) {
    const name = String(a.name || '').trim().replace(/^@/, '');
    if (!name) throw new Error('Kein Name');
    await dc.rest('POST', '/users/@me/relationships', { username: name, discriminator: null });
    return {};
  },
  async mute(a) {
    const on = !!(a.v !== undefined ? a.v : a.on);
    if (a.ch) {
      const c = st.channels.get(a.ch);
      const gid = (c && c.guildId) || '@me';
      await dc.rest('PATCH', '/users/@me/guilds/' + gid + '/settings', { channel_overrides: { [a.ch]: { muted: on, mute_config: on ? { selected_time_window: -1, end_time: null } : null } } });
      if (on) st.mutedChannels.add(a.ch); else st.mutedChannels.delete(a.ch);
    } else if (a.g) {
      await dc.rest('PATCH', '/users/@me/guilds/' + a.g + '/settings', { muted: on, mute_config: on ? { selected_time_window: -1, end_time: null } : null });
      if (on) st.mutedGuilds.add(a.g); else st.mutedGuilds.delete(a.g);
    }
    ev('homechg', {});
    return {};
  },
  async readall(a) {
    const rs = [];
    for (const c of st.channels.values()) {
      if (a.g ? c.guildId !== a.g : c.guildId) continue;
      if (!c.lastMsg || !st.isUnread(c)) continue;
      rs.push({ channel_id: c.id, message_id: c.lastMsg, read_state_type: 0 });
      st.read.set(c.id, { last: c.lastMsg, mentions: 0 });
    }
    for (let i = 0; i < rs.length; i += 100) await dc.rest('POST', '/read-states/ack-bulk', { read_states: rs.slice(i, i + 100) });
    for (const x of rs) unreadChanged(x.channel_id);
    ev('homechg', {});
    return { n: rs.length };
  },
  async customstatus(a) {
    const text = String(a.text || '').slice(0, 128);
    dc.setCustomStatus(text);
    dc.rest('PATCH', '/users/@me/settings', { custom_status: text ? { text } : null }).catch(() => {});
    return { cs: text };
  },
  async 'thread.create'(a) {
    const c = st.channels.get(a.ch);
    if (!c) throw new Error('Kanal unbekannt');
    const name = String(a.name || '').trim().slice(0, 100);
    if (!name) throw new Error('Titel fehlt');
    let th;
    if (c.type === 15 || c.type === 16) {
      th = await dc.rest('POST', '/channels/' + c.id + '/threads', { name, auto_archive_duration: 1440, message: { content: String(a.text || name).slice(0, 2000) } });
    } else {
      th = await dc.rest('POST', '/channels/' + c.id + '/threads', { name, type: 11, auto_archive_duration: 1440 });
      if (a.text) await dc.rest('POST', '/channels/' + th.id + '/messages', { content: String(a.text).slice(0, 2000), nonce: String(Date.now()) });
    }
    st.addChannel(th, c.guildId);
    return { id: th.id, n: th.name, g: c.guildId };
  },
  // DM mit einem Freund öffnen (legt sie bei Discord an, falls es sie noch nicht gibt)
  async 'dm.open'(a) {
    const c = await dc.rest('POST', '/users/@me/channels', { recipients: [String(a.u)] });
    st.addChannel(c, null);
    return { id: c.id, n: st.channelName(c.id) };
  },
  // Datei hochladen: erst anmelden, dann kommen 'U'-Blöcke, dann up.end
  async 'up.start'(a) {
    const size = a.size | 0;
    if (size <= 0 || size > 10 * 1024 * 1024) throw new Error('Datei zu groß');
    for (const [k, v] of uploads) if (Date.now() - v.t > 600000) uploads.delete(k);
    const id = nextUpload++;
    uploads.set(id, { ch: String(a.ch), name: String(a.name || 'datei').replace(/[\\/:*?"<>|]/g, '_').slice(0, 100), buf: Buffer.alloc(size), got: 0, t: Date.now() });
    return { u: id };
  },
  async 'up.end'(a) {
    const u = uploads.get(a.u | 0);
    if (!u) throw new Error('Upload unbekannt');
    if (u.got < u.buf.length) throw new Error('Datei unvollständig (' + u.got + '/' + u.buf.length + ')');
    uploads.delete(a.u | 0);
    const ext = (u.name.split('.').pop() || '').toLowerCase();
    const mime = { jpg: 'image/jpeg', jpeg: 'image/jpeg', png: 'image/png', gif: 'image/gif', mp3: 'audio/mpeg', mp4: 'video/mp4', txt: 'text/plain', pdf: 'application/pdf' }[ext];
    const payload = { content: String(a.text || '').slice(0, 2000), nonce: String((BigInt(Date.now() - 1420070400000) << 22n)), tts: false, flags: 0 };
    if (a.reply) payload.message_reference = { channel_id: u.ch, message_id: a.reply, fail_if_not_exists: false };
    log('Sende Datei ' + u.name + ' (' + u.buf.length + ' Byte) nach ' + u.ch);
    const m = await dc.sendFile(u.ch, payload, u.name, u.buf, mime);
    return { m: msgOut(m) };
  },
  async 'up.cancel'(a) { uploads.delete(a.u | 0); return {}; },
  // Threads eines Kanals bzw. Beiträge eines Forums (neueste zuerst)
  async threads(a) {
    const c = st.channels.get(a.ch);
    if (!c) throw new Error('Kanal unbekannt');
    const gid = c.guildId;
    const seen = new Map();
    const add = (t, first) => {
      if (!t || seen.has(t.id)) return;
      const ch = st.addChannel(t, gid);
      const last = t.last_message_id || ch.lastMsg;
      seen.set(t.id, {
        id: t.id, n: ch.name || 'Thread', cnt: ch.count || 0,
        t: last ? snowTime(last) : (ch.archTs || snowTime(t.id)),
        arch: !!ch.archived, lock: !!ch.locked,
        by: ch.ownerId ? st.userName(ch.ownerId, gid) : '',
        u: st.isUnread(ch), m: st.mentions(t.id),
        x: first ? R.plain(first.content || '', ctxFor(gid)).slice(0, 160) : '',
      });
    };
    let more = false;
    try {
      const q = '?archived=true&sort_by=last_message_time&sort_order=desc&limit=25&offset=' + (a.off || 0);
      const r = await dc.rest('GET', '/channels/' + a.ch + '/threads/search' + q);
      const firsts = new Map();
      for (const m of (r && r.first_messages) || []) firsts.set(m.channel_id, m);
      for (const t of (r && r.threads) || []) add(t, firsts.get(t.id));
      more = !!(r && r.has_more);
    } catch (e) {
      log('threads/search ' + a.ch + ': ' + e.message + ' – nehme aktive + archivierte Liste');
      if (!a.off) for (const t of st.channels.values()) if (st.isThread(t) && t.parent === a.ch && !t.archived) add({ id: t.id, name: t.name, last_message_id: t.lastMsg });
      try {
        const r = await dc.rest('GET', '/channels/' + a.ch + '/threads/archived/public?limit=25' + (a.before ? '&before=' + encodeURIComponent(a.before) : ''));
        for (const t of (r && r.threads) || []) add(t);
        more = !!(r && r.has_more);
      } catch (e2) { /* keine Rechte */ }
    }
    const list = [...seen.values()].sort((x, y) => y.t - x.t);
    return { ch: a.ch, n: c.name || '', forum: c.type === 15 || c.type === 16, list, more };
  },
  // Emoji-Auswahl: Unicode-Gruppen (einmal laden, App merkt sie sich) und die Emojis des Servers
  async emojis(a) {
    const out = {};
    if (a.uni) {
      if (!EMOJI_CATS) {
        const raw = require('./lib/emoji-data.json');
        EMOJI_CATS = raw.map((g) => ({ n: g.n, e: g.e.map((x) => x[0]).join(' '), k: g.e.map((x) => R.emojiCode(x[0])).join(' '), w: g.e.map((x) => x[1]).join(' ') }));
      }
      out.cats = EMOJI_CATS;
    }
    const G = a.g ? st.guilds.get(a.g) : null;
    out.custom = G ? G.emojis.map((e) => ({ n: e.n, id: e.id, a: e.a })) : [];
    out.gn = G ? G.name : '';
    return out;
  },
  async react(a) {
    const e = encodeURIComponent(a.e);
    await dc.rest(a.add ? 'PUT' : 'DELETE', '/channels/' + a.ch + '/messages/' + a.id + '/reactions/' + e + '/@me' + (a.add ? '?location=Message&type=0' : '?location=Message&burst=false'));
    return {};
  },
  async ack(a) {
    const c = st.channels.get(a.ch);
    const id = a.id || (c && c.lastMsg);
    if (!id) return {};
    const r = st.read.get(a.ch);
    if (r && cmpId(r.last, id) >= 0 && !r.mentions) return {};
    await dc.rest('POST', '/channels/' + a.ch + '/messages/' + id + '/ack', { token: null });
    st.read.set(a.ch, { last: id, mentions: 0 });
    unreadChanged(a.ch);
    return {};
  },
  async img(a, conn, id) {
    const data = await media.get(a.k, a);
    conn.binary(id, data);
    return undefined;   // Antwort ist der Binärblock
  },
  async status(a) {
    if (!['online', 'idle', 'dnd', 'invisible'].includes(a.s)) throw new Error('Status unbekannt');
    dc.setStatus(a.s);
    dc.rest('PATCH', '/users/@me/settings', { status: a.s }).catch(() => {});
    return { s: a.s };
  },
  async 'login.qr'() { if (dc.token && st.me) return { already: true }; startQr(); return {}; },
  // Token direkt aus der App (verschlüsselte Verbindung). Wird erst bei Discord geprüft.
  async 'login.token'(a) {
    const t = String(a.t || '').replace(/[\r\n]/g, ' ').trim().replace(/^authorization\s*:?\s*/i, '').replace(/^["']+|["']+$/g, '').replace(/\s+/g, '');
    if (t.length < 50 || !/^[A-Za-z0-9_\-.]+$/.test(t)) throw new Error('Das sieht nicht wie ein Token aus (' + t.length + ' Zeichen)');
    const r = await fetch('https://discord.com/api/v9/users/@me', { headers: { Authorization: t, 'User-Agent': require('./lib/dc').UA } });
    if (r.status === 401) throw new Error('Discord sagt: Token ungültig');
    if (!r.ok) throw new Error('Discord antwortet ' + r.status);
    const u = await r.json();
    fs.writeFileSync(TOKEN_FILE, t, { mode: 0o600 });
    log('Token aus der App gespeichert (' + (u.username || '?') + ')');
    if (qr) { qr.stop(); qr = null; }
    dc.stop();
    startDiscord();
    return { n: u.global_name || u.username };
  },
  async 'login.cancel'() { if (qr) { qr.stop(); qr = null; } return {}; },
  async logout() {
    voice.leave();
    dc.stop();
    try { await dc.rest('POST', '/auth/logout', { provider: null, voip_provider: null }); } catch (e) { /* egal */ }
    try { fs.unlinkSync(TOKEN_FILE); } catch (e) { /* egal */ }
    dc.token = '';
    st.reset();
    return {};
  },
  async 'voice.join'(a) {
    const c = st.channels.get(a.ch);
    if (!c || !c.guildId) throw new Error('Sprachkanal unbekannt');
    if ((st.perms(c) & P.CONNECT) === 0n) throw new Error('Kein Zutritt zu diesem Sprachkanal');
    voice.join(c.guildId, c.id);
    return voice.info();
  },
  async 'voice.leave'() { voice.leave(); return {}; },
  async 'voice.mute'(a) { voice.setMute(!!a.v); return voice.info(); },
  async 'voice.deaf'(a) { voice.setDeaf(!!a.v); if (!a.v && a.unmute) voice.setMute(false); return voice.info(); },
  async 'voice.gain'(a) { voice.gain = Math.max(0.2, Math.min(4, +a.v || 1)); return {}; },
  async 'voice.info'() { return voiceInfo(); },
  async 'voice.members'(a) { const c = st.channels.get(a.ch); return { list: c ? st.voiceMembers(c.guildId || null, c.id) : [] }; },
  // Anruf in einer DM/Gruppe starten oder annehmen (experimentell)
  async 'call.join'(a) {
    const c = st.channels.get(a.ch);
    if (!c || (c.type !== 1 && c.type !== 3)) throw new Error('Anrufe gehen nur in Direktnachrichten');
    const running = st.calls.has(c.id);
    voice.join(null, c.id, true);
    if (!running && a.ring !== false) {
      // Discord klingelt beim Gegenüber, sobald wir im Anruf sind – zur Sicherheit ausdrücklich klingeln
      setTimeout(() => { dc.rest('POST', '/channels/' + c.id + '/call/ring', { recipients: null }).catch((e) => log('Klingeln fehlgeschlagen: ' + e.message)); }, 1500);
    }
    return voiceInfo();
  },
  async 'call.decline'(a) {
    try { await dc.rest('POST', '/channels/' + a.ch + '/call/stop-ringing', { recipients: [st.me.id] }); } catch (e) { log('Ablehnen fehlgeschlagen: ' + e.message); }
    const call = st.calls.get(a.ch);
    if (call) call.ringing = call.ringing.filter((x) => x !== st.me.id);
    callEvent(a.ch);
    return {};
  },
  async 'call.state'(a) { const call = st.calls.get(a.ch); return { active: !!call, members: st.voiceMembers(null, a.ch) }; },
};

link.onConnect = (conn) => {
  if (client && client !== conn) client.close('neue Verbindung vom N8');
  client = conn;
  clearTimeout(voiceGoneTimer);
  clearTimeout(awayTimer);
  if (dc.away) { dc.setAway(false); log('N8 wieder da – Status ' + dc.status); }
};

link.onDisconnect = (conn) => {
  if (client !== conn) return;
  client = null;
  voice.n8 = null;
  clearTimeout(awayTimer);
  awayTimer = setTimeout(() => { if (!client && !voice.conn) { dc.setAway(true); log('N8 nicht verbunden – bei Discord offline'); } }, AWAY_MS);
  if (voice.conn) {
    log('N8 getrennt – Sprachkanal bleibt 60 s offen');
    voiceGoneTimer = setTimeout(() => { if (!client) { log('N8 nicht zurück – verlasse Sprachkanal'); voice.leave(); dc.setAway(true); } }, 60000);
  }
};

link.onMessage = (conn, buf) => {
  const kind = buf[0];
  if (kind === 0x41) { if (conn === client) voice.feed(buf.subarray(1)); return; }   // 'A'
  if (kind === 0x55 && buf.length >= 9) {                                              // 'U' Datei-Teil
    const u = uploads.get(buf.readUInt32BE(1));
    const off = buf.readUInt32BE(5);
    const part = buf.subarray(9);
    if (u && off + part.length <= u.buf.length) { part.copy(u.buf, off); u.got += part.length; u.t = Date.now(); }
    return;
  }
  if (kind !== 0x4a) return;                                                          // 'J'
  let msg;
  try { msg = JSON.parse(buf.subarray(1).toString('utf8')); } catch (e) { return; }
  if (msg.t === 'ping') { conn.json({ t: 'pong', n: msg.n }); return; }
  if (msg.t !== 'req') return;
  const h = handlers[msg.m];
  if (!h) { conn.json({ t: 'res', id: msg.id, ok: false, err: 'unbekannt: ' + msg.m }); return; }
  Promise.resolve().then(() => h(msg.a || {}, conn, msg.id)).then((r) => {
    if (r !== undefined) conn.json({ t: 'res', id: msg.id, ok: true, d: r });
  }).catch((e) => {
    if (msg.m !== 'img') log(msg.m + ': ' + e.message);
    conn.json({ t: 'res', id: msg.id, ok: false, err: e.message || String(e) });
  });
};

// Verbindungen ohne Lebenszeichen schließen (N8 pingt jede Minute)
setInterval(() => {
  if (client && Date.now() - client.lastRx > 200000) client.close('kein Lebenszeichen');
}, 30000).unref();

// ------------------------------------------------------------------ Start
(async () => {
  log('n8-discord ' + VERSION + ' – Server-Schlüssel ' + Buffer.from(nacl.scalarMult.base(sk)).toString('hex').slice(0, 16) + '…, Kopplung ' + (pair ? 'an' : 'AUS'));
  await link.listen(HOST, PORT);
  log('Lausche auf ' + HOST + ':' + PORT);
  if (!dc.build) {
    dc.build = await fetchBuildNumber(log);
    log('Discord-Build ' + (dc.build || 'unbekannt (nehme Standard)'));
  }
  startDiscord();
})().catch((e) => { log('Start fehlgeschlagen: ' + e.message); process.exit(1); });

process.on('SIGTERM', () => { voice.leave(); dc.stop(); setTimeout(() => process.exit(0), 300); });
process.on('unhandledRejection', (e) => log('Unbehandelt: ' + (e && e.stack || e)));
