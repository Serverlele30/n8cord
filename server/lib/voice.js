'use strict';
// Sprachkanal: Der Server ist der eigentliche Discord-Teilnehmer (Opus, DAVE-Verschlüsselung,
// RTP). Er mischt alle Sprecher zu einem Mono-Strom (ADPCM 16 kHz) fürs N8 und macht aus dem
// Mikrofon-Ton des N8 wieder Opus.

const { Readable } = require('stream');
const {
  joinVoiceChannel, createAudioPlayer, createAudioResource, StreamType, NoSubscriberBehavior,
  VoiceConnectionStatus, EndBehaviorType, AudioPlayerStatus,
} = require('@discordjs/voice');
const OpusScript = require('opusscript');
const audio = require('./audio');

const FRAME = 960;                // 20 ms bei 48 kHz
const MAX_USER_QUEUE = 12;        // höchstens 240 ms Rückstand je Sprecher
const MAX_OUT_QUEUE = 15;         // höchstens 300 ms Rückstand Richtung Discord

class Voice {
  constructor(dc, log) {
    this.dc = dc;
    this.log = log || console.log;
    this.conn = null;
    this.guildId = null;
    this.channelId = null;
    this.dm = false;              // Anruf in einer DM/Gruppe (guildId = Kanal-ID als Schlüssel)
    this.mute = false;
    this.deaf = false;
    this.adapter = null;          // Methoden von @discordjs/voice
    this.users = new Map();       // userId -> { dec, queue: [Int16Array], started }
    this.speaking = new Set();
    this.out = [];                // Opus-Pakete Richtung Discord
    this.enc = null;
    this.up = null;               // Upsampler fürs N8-Mikrofon
    this.upRate = 0;
    this.pcmIn = new Int16Array(0);
    this.n8 = null;               // (paket) => void  – Ton zum N8
    this.n8Rate = 16000;
    this.adState = new audio.AdpcmState();
    this.seq = 0;
    this.batch = [];
    this.sentStart = false;
    this.quietTicks = 0;
    this.status = 'aus';
    this.onChange = () => {};
    this.onSpeaking = () => {};
    this.gain = 1.0;
    this.mixTimer = null;
    this.pumpTimer = null;
  }

  // ---------------------------------------------------------------- Gateway-Anbindung
  adapterCreator() {
    return (methods) => {
      this.adapter = methods;
      return {
        sendPayload: (p) => {
          if (p && p.op === 4 && p.d) {
            p.d.self_video = false;
            if (this.dm) p.d.guild_id = null;      // DM-Anruf: Discord erwartet guild_id null
          }
          this.dc.send(p.op, p.d);
          return true;
        },
        destroy: () => { this.adapter = null; },
      };
    };
  }

  onVoiceStateUpdate(d) {
    if (!this.adapter || d.user_id !== this.dc.userId) return;
    if (this.dm && !d.guild_id) d = Object.assign({}, d, { guild_id: this.guildId });
    this.adapter.onVoiceStateUpdate(d);
  }
  // Manche Hoster sperren ausgehend Port 2053 (Cloudflare). Dann denselben Sprachserver über 443 nehmen.
  async _reachable(host, port) {
    const net = require('net');
    return new Promise((res) => {
      const s = net.connect({ host, port, timeout: 3000 });
      const done = (ok) => { s.destroy(); res(ok); };
      s.once('connect', () => done(true));
      s.once('timeout', () => done(false));
      s.once('error', () => done(false));
    });
  }
  async onVoiceServerUpdate(d) {
    if (!this.adapter) return;
    const m = /^(.+):(\d+)$/.exec(d.endpoint || '');
    if (m && !(await this._reachable(m[1], +m[2]))) {
      this.log('Sprache: Sprachserver ' + d.endpoint + ' nicht erreichbar – ausgehend TCP ' + m[2] + ' in der Firewall (netcup) freigeben');
    }
    if (!this.adapter) return;
    // Bei DM-Anrufen ist die „Server-ID“ die Kanal-ID
    if (!d.guild_id) d = Object.assign({}, d, { guild_id: d.channel_id || this.guildId });
    this.adapter.onVoiceServerUpdate(d);
  }

  // ---------------------------------------------------------------- Beitreten / Verlassen
  join(guildId, channelId, dm) {
    if (dm) guildId = channelId;
    if (this.conn && this.guildId === guildId && !!dm === this.dm) {
      this.channelId = channelId;
      this.conn.rejoin({ channelId, selfMute: this.mute, selfDeaf: this.deaf });
      this._setStatus('verbinde');
      return;
    }
    this.leave(true);
    this.dm = !!dm;
    this.guildId = guildId;
    this.channelId = channelId;
    this._setStatus('verbinde');
    const conn = joinVoiceChannel({
      channelId, guildId, adapterCreator: this.adapterCreator(),
      selfMute: this.mute, selfDeaf: this.deaf, daveEncryption: true, debug: true,
    });
    this.conn = conn;
    this.log('Sprache: trete bei (' + (dm ? 'Anruf' : 'Server ' + guildId) + ', Kanal ' + channelId + ')');
    let dbg = 0;
    conn.on('debug', (m) => { if (this.conn === conn && dbg++ < 60) this.log('Sprache-Debug: ' + String(m).slice(0, 300)); });
    clearTimeout(this.stuckTimer);
    this.stuckTimer = setTimeout(() => {
      if (this.conn === conn && conn.state.status !== VoiceConnectionStatus.Ready) {
        const st = conn.state;
        this.log('Sprache hängt nach 20 s im Zustand „' + st.status + '“' +
          (st.networking && st.networking.state ? ' (Netz: ' + st.networking.state.code + ')' : '') +
          (st.status === VoiceConnectionStatus.Signalling ? ' – Discord hat nicht geantwortet (VOICE_STATE/VOICE_SERVER fehlt)' : ''));
      }
    }, 20000);
    conn.on('stateChange', (o, n) => {
      if (this.conn !== conn) return;
      if (o.status !== n.status) this.log('Sprache: ' + o.status + ' → ' + n.status);
      if (n.networking && n.networking !== o.networking) {
        n.networking.on('close', (code) => this.log('Sprache: Sprachserver schließt die Verbindung, Code ' + code));
        n.networking.on('error', (e) => this.log('Sprache: Netzfehler ' + (e && e.message)));
      }
      if (n.status === VoiceConnectionStatus.Ready) { if (o.status !== n.status) { this._setStatus('verbunden'); this._startAudio(); } }
      else if (n.status === VoiceConnectionStatus.Disconnected) this._setStatus('getrennt');
      else if (n.status === VoiceConnectionStatus.Destroyed) this._setStatus('aus');
      else if (n.status === VoiceConnectionStatus.Signalling || n.status === VoiceConnectionStatus.Connecting) this._setStatus('verbinde');
    });
    conn.on('error', (e) => this.log('Sprache: ' + e.message));
    const rec = conn.receiver;
    rec.speaking.on('start', (uid) => this._speakStart(uid));
    rec.speaking.on('end', (uid) => this._speakEnd(uid));
  }

  leave(quiet) {
    const had = !!this.conn;
    clearInterval(this.mixTimer); this.mixTimer = null;
    clearInterval(this.pumpTimer); this.pumpTimer = null;
    for (const u of this.users.values()) { try { u.stream.destroy(); } catch (e) { /* egal */ } try { u.dec.delete(); } catch (e) { /* egal */ } }
    this.users.clear();
    this.speaking.clear();
    if (this.player) { try { this.player.stop(true); } catch (e) { /* egal */ } this.player = null; }
    if (this.readable) { try { this.readable.destroy(); } catch (e) { /* egal */ } this.readable = null; }
    if (this.enc) { try { this.enc.delete(); } catch (e) { /* egal */ } this.enc = null; }
    this.subConn = null;
    if (this.conn) { try { this.conn.destroy(); } catch (e) { /* egal */ } }
    else if (this.guildId && had) this.dc.voiceState(this.dm ? null : this.guildId, null, false, false);
    this.conn = null;
    this.out = [];
    this.guildId = null;
    this.channelId = null;
    this.dm = false;
    if (!quiet) this._setStatus('aus');
  }

  setMute(m) {
    this.mute = !!m;
    if (this.mute) { this.out = []; this.pcmIn = new Int16Array(0); }
    if (this.conn) this.conn.rejoin({ channelId: this.channelId, selfMute: this.mute, selfDeaf: this.deaf });
    this.onChange();
  }

  setDeaf(d) {
    this.deaf = !!d;
    if (this.deaf) this.mute = true;
    if (this.conn) this.conn.rejoin({ channelId: this.channelId, selfMute: this.mute, selfDeaf: this.deaf });
    this.onChange();
  }

  _setStatus(s) {
    if (this.status === s) return;
    this.status = s;
    this.log('Sprache: ' + s);
    this.onChange();
  }

  // ---------------------------------------------------------------- Empfangen (Discord -> N8)
  _speakStart(uid) {
    if (uid === this.dc.userId) return;
    this.speaking.add(uid);
    this.onSpeaking(uid, true);
    if (this.users.has(uid)) return;
    const stream = this.conn.receiver.subscribe(uid, { end: { behavior: EndBehaviorType.AfterSilence, duration: 1000 } });
    const u = { dec: new OpusScript(48000, 2, OpusScript.Application.VOIP), queue: [], started: false, stream };
    this.users.set(uid, u);
    stream.on('data', (pkt) => {
      if (this.deaf || !this.n8) return;
      let pcm;
      try { pcm = u.dec.decode(pkt); } catch (e) { return; }
      const s = new Int16Array(pcm.buffer, pcm.byteOffset, pcm.length >> 1);
      u.queue.push(Int16Array.from(s));
      if (u.queue.length > MAX_USER_QUEUE) u.queue.splice(0, u.queue.length - MAX_USER_QUEUE + 2);
    });
    const done = () => {
      if (this.users.get(uid) !== u) return;
      this.users.delete(uid);
      try { u.dec.delete(); } catch (e) { /* egal */ }
    };
    stream.on('end', done);
    stream.on('close', done);
    stream.on('error', done);
  }

  _speakEnd(uid) {
    if (this.speaking.delete(uid)) this.onSpeaking(uid, false);
  }

  // N8 meldet sich für Ton an (rate 8000/16000) oder ab (null)
  attach(sendFn, rate) {
    this.n8 = sendFn;
    this.n8Rate = rate === 8000 ? 8000 : 16000;
    this.adState = new audio.AdpcmState();
    this.sentStart = false;
  }

  _startAudio() {
    if (!this.mixTimer) this.mixTimer = setInterval(() => this._mix(), 20);
    if (!this.player) {
      this.player = createAudioPlayer({ behaviors: { noSubscriber: NoSubscriberBehavior.Play, maxMissedFrames: 50 } });
      this.player.on('error', (e) => this.log('Sprache (Senden): ' + e.message));
      this.player.on('stateChange', (o, n) => {
        if (n.status === AudioPlayerStatus.Idle && this.conn) this._newResource();
      });
      this._newResource();
    }
    if (this.subConn !== this.conn) { this.subConn = this.conn; this.conn.subscribe(this.player); }   // subscribe löst selbst stateChange aus
    if (!this.pumpTimer) this.pumpTimer = setInterval(() => this._pump(), 20);
  }

  _newResource() {
    if (this.readable) { try { this.readable.destroy(); } catch (e) { /* egal */ } }
    this.readable = new Readable({ objectMode: true, read() {} });
    this.player.play(createAudioResource(this.readable, { inputType: StreamType.Opus, silencePaddingFrames: 5 }));
    this.player.pause(true);
  }

  _mix() {
    if (!this.n8 || this.deaf) { for (const u of this.users.values()) u.queue.length = 0; return; }
    const mix = new Int32Array(FRAME * 2);
    let any = false;
    for (const u of this.users.values()) {
      // kleiner Vorpuffer gegen Aussetzer, wenn jemand zu sprechen beginnt
      if (!u.started) { if (u.queue.length < 2) continue; u.started = true; }
      const f = u.queue.shift();
      if (!f) { u.started = false; continue; }
      any = true;
      for (let i = 0; i < f.length && i < mix.length; i++) mix[i] += f[i];
    }
    if (!any) {
      this.quietTicks++;
      if (this.batch.length) this._flush(false);
      if (this.sentStart && this.quietTicks === 3) {
        // Ende signalisieren: N8 darf den Puffer leeren
        this.n8(Buffer.concat([Buffer.from('A'), audio.encodePacket(this.adState, new Int16Array(0), this.n8Rate, this.seq++, 2)]));
        this.sentStart = false;
      }
      return;
    }
    this.quietTicks = 0;
    const g = this.gain;
    const st = new Int16Array(FRAME * 2);
    for (let i = 0; i < st.length; i++) {
      const v = mix[i] * g;
      st[i] = v > 32767 ? 32767 : v < -32768 ? -32768 : v;
    }
    this.batch.push(audio.downmix48(st, this.n8Rate));
    if (this.batch.length >= 2) this._flush(true);
  }

  _flush() {
    const n = this.batch.reduce((a, b) => a + b.length, 0);
    const pcm = new Int16Array(n);
    let o = 0;
    for (const b of this.batch) { pcm.set(b, o); o += b.length; }
    this.batch = [];
    const flags = this.sentStart ? 0 : 1;
    this.sentStart = true;
    this.n8(Buffer.concat([Buffer.from('A'), audio.encodePacket(this.adState, pcm, this.n8Rate, this.seq++, flags)]));
  }

  // ---------------------------------------------------------------- Senden (N8 -> Discord)
  feed(buf) {
    if (this.mute || !this.conn) return;
    const p = audio.decodePacket(buf);
    if (!p || (p.rate !== 8000 && p.rate !== 16000)) return;
    if (!this.up || this.upRate !== p.rate || (p.flags & 1)) { this.up = new audio.Upsampler(p.rate); this.upRate = p.rate; }
    if (!this.enc) {
      this.enc = new OpusScript(48000, 2, OpusScript.Application.VOIP);
      try { this.enc.encoderCTL(4002, 48000); } catch (e) { /* Bitrate optional */ }
    }
    const st = this.up.push(p.pcm);
    // an vorhandene Reste hängen und in 20-ms-Stücke schneiden
    const all = new Int16Array(this.pcmIn.length + st.length);
    all.set(this.pcmIn, 0);
    all.set(st, this.pcmIn.length);
    let off = 0;
    while (all.length - off >= FRAME * 2) {
      const frame = all.subarray(off, off + FRAME * 2);
      off += FRAME * 2;
      try {
        const buf2 = Buffer.from(frame.buffer, frame.byteOffset, frame.byteLength);
        this.out.push(Buffer.from(this.enc.encode(buf2, FRAME)));
      } catch (e) { this.log('Opus: ' + e.message); }
    }
    this.pcmIn = all.slice(off);
    if (this.out.length > MAX_OUT_QUEUE) this.out.splice(0, this.out.length - MAX_OUT_QUEUE + 3);
  }

  _pump() {
    if (!this.player || !this.readable) return;
    if (this.out.length > 0) {
      if (this.player.state.status === AudioPlayerStatus.Paused || this.player.state.status === AudioPlayerStatus.AutoPaused) {
        if (this.out.length < 3) return;   // kleiner Vorpuffer
        this.player.unpause();
      }
      if (this.readable.readableLength < 2) this.readable.push(this.out.shift());
      this.idle = 0;
    } else if (this.player.state.status === AudioPlayerStatus.Playing) {
      if (this.readable.readableLength === 0 && ++this.idle >= 5) { this.player.pause(true); this.idle = 0; }
    }
  }

  info() {
    return { status: this.status, guild: this.dm ? null : this.guildId, dm: this.dm, channel: this.channelId, mute: this.mute, deaf: this.deaf, speaking: [...this.speaking] };
  }
}

module.exports = { Voice };
