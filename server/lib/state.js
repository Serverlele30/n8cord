'use strict';
// Was der Server über das Discord-Konto weiß: Server (Gilden), Kanäle, Rollen, Nutzer,
// Lesestand, Sprachkanäle. Gefüllt aus READY und den laufenden Gateway-Ereignissen.

const P = {
  ADMIN: 1n << 3n,
  VIEW: 1n << 10n,
  SEND: 1n << 11n,
  HISTORY: 1n << 16n,
  CONNECT: 1n << 20n,
  SPEAK: 1n << 21n,
  ATTACH: 1n << 15n,
  SEND_THREADS: 1n << 38n,
  MANAGE_MESSAGES: 1n << 13n,
  PIN: 1n << 51n,
  CREATE_THREADS: 1n << 35n,
};
const ALL = (1n << 53n) - 1n;
const THREAD_TYPES = [10, 11, 12];

function big(x) { try { return BigInt(x || 0); } catch (e) { return 0n; } }
function snowTime(id) { try { return Number((BigInt(id) >> 22n) + 1420070400000n); } catch (e) { return 0; } }
function cmpId(a, b) { const x = big(a), y = big(b); return x > y ? 1 : x < y ? -1 : 0; }
function colorHex(c) { return c ? '#' + c.toString(16).padStart(6, '0') : ''; }

class State {
  constructor() { this.reset(); }

  reset() {
    this.me = null;
    this.users = new Map();
    this.guilds = new Map();
    this.channels = new Map();
    this.read = new Map();
    this.guildOrder = [];
    this.mutedGuilds = new Set();
    this.mutedChannels = new Set();
    this.relationships = new Map();
    this.presences = new Map();   // userId -> online | idle | dnd | offline
    this.activity = new Map();    // userId -> eigener Status-Text
    this.dmVoice = new Map();     // Anrufe in DMs: userId -> {ch, mute, deaf}
    this.calls = new Map();       // channelId -> {ringing:[ids]}
  }

  // ---------------------------------------------------------------- Nutzer
  addUser(u) {
    if (!u || !u.id) return null;
    const old = this.users.get(u.id) || {};
    const n = {
      id: u.id,
      username: u.username || old.username || '',
      global: u.global_name !== undefined ? u.global_name : old.global,
      avatar: u.avatar !== undefined ? u.avatar : old.avatar,
      bot: u.bot || old.bot || false,
    };
    this.users.set(u.id, n);
    return n;
  }
  userName(id, guildId) {
    if (guildId) {
      const g = this.guilds.get(guildId);
      const m = g && g.members.get(id);
      if (m && m.nick) return m.nick;
    }
    const u = this.users.get(id);
    if (!u) return '';
    const rel = this.relationships.get(id);
    if (rel && rel.nickname) return rel.nickname;
    return u.global || u.username || '';
  }
  // Status anderer Nutzer (Freunde, DM-Partner, gemeinsame Server)
  setPresence(uid, status) {
    if (!uid) return false;
    const s = status === 'invisible' ? 'offline' : (status || 'offline');
    if (this.presences.get(uid) === s) return false;
    this.presences.set(uid, s);
    return true;
  }
  presence(uid) { return this.presences.get(uid) || 'offline'; }
  _presList(list) {
    for (const p of list || []) {
      if (!p) continue;
      const uid = p.user_id || (p.user && p.user.id);
      this.setPresence(uid, p.status);
      this.setActivity(uid, p.activities);
    }
  }
  setActivity(uid, acts) {
    if (!uid || !acts) return;
    const cs = acts.find((a) => a && a.type === 4);
    const pl = acts.find((a) => a && (a.type === 0 || a.type === 2));
    const t = cs && cs.state ? cs.state : (pl ? (pl.type === 2 ? 'Hört ' : 'Spielt ') + (pl.details && pl.type === 2 ? pl.details : pl.name) : '');
    if (t) this.activity.set(uid, t); else this.activity.delete(uid);
  }

  avatarKey(id) {
    const u = this.users.get(id);
    return 'a:' + id + ':' + ((u && u.avatar) || '');
  }

  // ---------------------------------------------------------------- READY
  ready(d) {
    this.reset();
    this.me = this.addUser(d.user);
    this._presList(d.presences);
    for (const u of d.users || []) this.addUser(u);
    for (const r of d.relationships || []) {
      if (r.user) this.addUser(r.user);
      this.relationships.set(r.id || (r.user && r.user.id), { type: r.type, nickname: r.nickname || '' });
    }
    (d.guilds || []).forEach((g, i) => {
      const mine = (d.merged_members && d.merged_members[i]) || [];
      this.addGuild(g, mine.find((m) => m.user_id === this.me.id) || null);
    });
    for (const c of d.private_channels || []) this.addChannel(c, null);
    const rs = Array.isArray(d.read_state) ? d.read_state : ((d.read_state && d.read_state.entries) || []);
    for (const r of rs) {
      if (r.read_state_type && r.read_state_type !== 0) continue;
      this.read.set(r.id, { last: r.last_message_id || '0', mentions: r.mention_count || 0 });
    }
    const ugs = Array.isArray(d.user_guild_settings) ? d.user_guild_settings : ((d.user_guild_settings && d.user_guild_settings.entries) || []);
    for (const s of ugs) this.guildSettings(s);
    const us = d.user_settings || {};
    let order = [];
    if (Array.isArray(us.guild_folders) && us.guild_folders.length) {
      for (const f of us.guild_folders) order = order.concat(f.guild_ids || []);
    } else if (Array.isArray(us.guild_positions)) order = us.guild_positions.slice();
    this.guildOrder = order;
    if (us.status) this.statusSetting = us.status;
  }

  supplemental(d) {
    const mp = d.merged_presences || {};
    this._presList(mp.friends);
    for (const list of mp.guilds || []) this._presList(list);
    for (const g of d.guilds || []) {
      const G = this.guilds.get(g.id);
      if (!G) continue;
      for (const v of g.voice_states || []) this.voiceState(Object.assign({ guild_id: g.id }, v));
    }
  }

  guildSettings(s) {
    const muted = (x) => x && x.muted && (!x.mute_config || !x.mute_config.end_time || Date.parse(x.mute_config.end_time) > Date.now());
    if (s.guild_id) {
      if (muted(s)) this.mutedGuilds.add(s.guild_id); else this.mutedGuilds.delete(s.guild_id);
    }
    for (const o of s.channel_overrides || []) {
      if (muted(o)) this.mutedChannels.add(o.channel_id); else this.mutedChannels.delete(o.channel_id);
    }
  }

  // ---------------------------------------------------------------- Gilden
  addGuild(g, myMember) {
    if (!g || !g.id) return;
    if (g.unavailable) {
      if (!this.guilds.has(g.id)) this.guilds.set(g.id, this._emptyGuild(g.id));
      return;
    }
    const pr = g.properties || g;
    const G = this.guilds.get(g.id) || this._emptyGuild(g.id);
    G.name = pr.name || G.name;
    G.icon = pr.icon !== undefined ? pr.icon : G.icon;
    G.ownerId = pr.owner_id || G.ownerId;
    G.available = true;
    this.guilds.set(g.id, G);   // vor den Sprachzuständen, die schlagen die Gilde nach
    if (g.emojis) this.setEmojis(G, g.emojis);
    for (const r of g.roles || []) this.addRole(g.id, r, G);
    for (const c of g.channels || []) this.addChannel(c, g.id);
    for (const t of g.threads || []) this.addChannel(t, g.id);
    for (const m of g.members || []) this.addMember(g.id, m, G);
    if (myMember) this.addMember(g.id, Object.assign({ user: { id: this.me.id } }, myMember), G);
    for (const v of g.voice_states || []) this.voiceState(Object.assign({ guild_id: g.id }, v));
  }

  _emptyGuild(id) {
    return { id, name: '', icon: null, ownerId: null, roles: new Map(), members: new Map(), voice: new Map(), emojis: [], available: false };
  }

  setEmojis(G, list) {
    G.emojis = (list || []).filter((e) => e && e.id && e.available !== false)
      .map((e) => ({ id: e.id, n: e.name, a: !!e.animated }));
  }

  removeGuild(id) {
    const G = this.guilds.get(id);
    if (!G) return;
    for (const [cid, c] of this.channels) if (c.guildId === id) this.channels.delete(cid);
    this.guilds.delete(id);
  }

  addRole(gid, r, G) {
    G = G || this.guilds.get(gid);
    if (!G) return;
    G.roles.set(r.id, { id: r.id, name: r.name, color: r.color || 0, perm: big(r.permissions), pos: r.position || 0 });
  }

  addMember(gid, m, G) {
    G = G || this.guilds.get(gid);
    if (!G || !m) return;
    const uid = m.user ? m.user.id : m.user_id;
    if (!uid) return;
    if (m.user && m.user.username) this.addUser(m.user);
    const old = G.members.get(uid) || {};
    G.members.set(uid, { nick: m.nick !== undefined ? m.nick : old.nick, roles: m.roles || old.roles || [] });
  }

  // ---------------------------------------------------------------- Kanäle
  addChannel(c, gid) {
    if (!c || !c.id) return;
    const old = this.channels.get(c.id) || {};
    const ch = {
      id: c.id,
      type: c.type,
      guildId: c.guild_id || gid || old.guildId || null,
      name: c.name !== undefined ? c.name : old.name,
      parent: c.parent_id !== undefined ? c.parent_id : old.parent,
      pos: c.position !== undefined ? c.position : (old.pos || 0),
      overwrites: c.permission_overwrites || old.overwrites || [],
      lastMsg: c.last_message_id !== undefined ? c.last_message_id : old.lastMsg,
      topic: c.topic !== undefined ? c.topic : old.topic,
      icon: c.icon !== undefined ? c.icon : old.icon,
      nsfw: c.nsfw,
      recipients: old.recipients || [],
      // Threads / Forum-Beiträge
      archived: c.thread_metadata ? !!c.thread_metadata.archived : old.archived,
      locked: c.thread_metadata ? !!c.thread_metadata.locked : old.locked,
      archTs: c.thread_metadata && c.thread_metadata.archive_timestamp ? Date.parse(c.thread_metadata.archive_timestamp) : old.archTs,
      count: c.message_count !== undefined ? c.message_count : old.count,
      ownerId: c.owner_id || old.ownerId,
    };
    if (c.recipients) { ch.recipients = c.recipients.map((u) => { this.addUser(u); return u.id; }); }
    if (c.recipient_ids) ch.recipients = c.recipient_ids.slice();
    this.channels.set(c.id, ch);
    return ch;
  }

  removeChannel(id) { this.channels.delete(id); }

  channelName(id) {
    const c = this.channels.get(id);
    if (!c) return '';
    if (c.name) return c.name;
    if (c.type === 1 || c.type === 3) return c.recipients.map((u) => this.userName(u)).filter(Boolean).join(', ') || 'Unbenannt';
    return '';
  }

  // ---------------------------------------------------------------- Rechte
  basePerms(G) {
    if (!G || !this.me) return ALL;
    if (G.ownerId === this.me.id) return ALL;
    const every = G.roles.get(G.id);
    let p = every ? every.perm : 0n;
    const m = G.members.get(this.me.id);
    if (!m) return null;   // eigene Rollen unbekannt -> nichts verstecken
    for (const rid of m.roles) { const r = G.roles.get(rid); if (r) p |= r.perm; }
    if (p & P.ADMIN) return ALL;
    return p;
  }

  isThread(ch) { return !!ch && THREAD_TYPES.includes(ch.type); }

  perms(ch) {
    if (!ch.guildId) return ALL;
    if (this.isThread(ch)) {
      // Threads erben die Rechte des Elternkanals; Schreiben braucht dort SEND_THREADS
      const par = this.channels.get(ch.parent);
      let p = par ? this.perms(par) : ALL;
      if (p !== ALL) p = (p & P.SEND_THREADS) ? (p | P.SEND) : (p & ~P.SEND);
      if (ch.locked && p !== ALL) p &= ~P.SEND;
      return p;
    }
    const G = this.guilds.get(ch.guildId);
    let p = this.basePerms(G);
    if (p === null) return ALL;
    if (p === ALL) return ALL;
    const m = G.members.get(this.me.id);
    const ow = ch.overwrites || [];
    const every = ow.find((o) => o.id === G.id);
    if (every) p = (p & ~big(every.deny)) | big(every.allow);
    let allow = 0n, deny = 0n;
    for (const o of ow) {
      if (o.type === 0 || o.type === 'role') {
        if (o.id !== G.id && m.roles.includes(o.id)) { allow |= big(o.allow); deny |= big(o.deny); }
      }
    }
    p = (p & ~deny) | allow;
    const mine = ow.find((o) => (o.type === 1 || o.type === 'member') && o.id === this.me.id);
    if (mine) p = (p & ~big(mine.deny)) | big(mine.allow);
    return p;
  }

  canView(ch) { return (this.perms(ch) & P.VIEW) !== 0n; }

  // ---------------------------------------------------------------- Ungelesen
  isUnread(ch) {
    if (!ch || !ch.lastMsg) return false;
    if (this.mutedChannels.has(ch.id)) return false;
    const r = this.read.get(ch.id);
    if (!r) return false;   // ohne Lesestand gilt der Kanal als gelesen (wie bei neuen Servern)
    return cmpId(ch.lastMsg, r.last) > 0;
  }
  mentions(chId) { const r = this.read.get(chId); return r ? r.mentions : 0; }

  isText(c) { return c.type === 0 || c.type === 5; }

  guildUnread(gid) {
    let unread = false, mentions = 0;
    const muted = this.mutedGuilds.has(gid);
    for (const c of this.channels.values()) {
      if (c.guildId !== gid || !this.isText(c)) continue;
      if (!this.canView(c)) continue;
      mentions += this.mentions(c.id);
      if (!muted && this.isUnread(c)) unread = true;
    }
    return { unread, mentions };
  }

  // ---------------------------------------------------------------- Sprache
  voiceState(v) {
    if (v && !v.guild_id && v.user_id) {           // Anruf in DM/Gruppe
      if (!v.channel_id) this.dmVoice.delete(v.user_id);
      else this.dmVoice.set(v.user_id, { ch: v.channel_id, mute: !!(v.self_mute || v.mute), deaf: !!(v.self_deaf || v.deaf), stream: !!v.self_stream, video: !!v.self_video });
      if (v.member && v.member.user) this.addUser(v.member.user);
      return;
    }
    if (!v || !v.guild_id) return;
    const G = this.guilds.get(v.guild_id);
    if (!G) return;
    if (v.member) this.addMember(v.guild_id, v.member, G);
    if (!v.channel_id) { G.voice.delete(v.user_id); return; }
    G.voice.set(v.user_id, {
      ch: v.channel_id,
      mute: !!(v.self_mute || v.mute),
      deaf: !!(v.self_deaf || v.deaf),
      stream: !!v.self_stream,
      video: !!v.self_video,
    });
  }

  voiceMembers(gid, chId) {
    const G = gid ? this.guilds.get(gid) : null;
    const out = [];
    const src = G ? G.voice : (gid ? null : this.dmVoice);
    if (!src) return out;
    for (const [uid, v] of src) {
      if (v.ch !== chId) continue;
      out.push({ id: uid, n: this.userName(uid, gid) || 'Unbekannt', av: this.avatarKey(uid), ps: this.presence(uid), mute: v.mute, deaf: v.deaf, live: v.stream || v.video });
    }
    out.sort((a, b) => a.n.localeCompare(b.n));
    return out;
  }
}

module.exports = { State, P, ALL, THREAD_TYPES, big, snowTime, cmpId, colorHex };
