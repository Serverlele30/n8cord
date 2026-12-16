'use strict';
// Bilder fürs N8: holt Avatare, Server-Symbole, Emoji und Anhänge, verkleinert sie
// (das N8 kann kein WebP und hat wenig Speicher) und legt sie in einen Zwischenspeicher.

const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const { UA } = require('./dc');

let sharp = null;
try { sharp = require('sharp'); } catch (e) { sharp = null; }

const ALLOWED = /^https:\/\/([a-z0-9-]+\.)*(discordapp\.com|discordapp\.net|discord\.com|cdn\.jsdelivr\.net)\//i;
const TWEMOJI = 'https://cdn.jsdelivr.net/gh/jdecked/twemoji@latest/assets/72x72/';

class Media {
  constructor(dir, log) {
    this.dir = dir;
    this.log = log || console.log;
    this.busy = 0;
    this.queue = [];
    fs.mkdirSync(dir, { recursive: true });
    if (!sharp) this.log('Hinweis: sharp fehlt – Bilder werden unverändert weitergegeben (npm install im Server-Ordner)');
    setInterval(() => this.cleanup(), 6 * 3600 * 1000).unref();
  }

  // key: e:<code> | c:<emojiId> | a:<userId>:<hash> | g:<guildId>:<hash> | u:<url>
  urlFor(key) {
    const p = key.split(':');
    switch (p[0]) {
      case 'e': return TWEMOJI + p[1].replace(/[^0-9a-f-]/g, '') + '.png';
      case 'c': return 'https://cdn.discordapp.com/emojis/' + p[1].replace(/\D/g, '') + '.png?size=64';
      case 'a': {
        const id = (p[1] || '').replace(/\D/g, '');
        const hash = (p[2] || '').replace(/[^0-9a-z_]/gi, '');
        if (!hash) {
          let n = 0;
          try { n = Number((BigInt(id || '0') >> 22n) % 6n); } catch (e) { n = 0; }
          return 'https://cdn.discordapp.com/embed/avatars/' + n + '.png';
        }
        return 'https://cdn.discordapp.com/avatars/' + id + '/' + hash + '.png?size=128';
      }
      case 'g': return 'https://cdn.discordapp.com/icons/' + p[1].replace(/\D/g, '') + '/' + (p[2] || '').replace(/[^0-9a-z_]/gi, '') + '.png?size=128';
      case 'u': {
        const u = key.slice(2);
        return ALLOWED.test(u) ? u : null;
      }
      default: return null;
    }
  }

  // opts: { w, h, round }  -> Promise<Buffer> (JPEG oder PNG)
  async get(key, opts) {
    const w = Math.max(8, Math.min(640, parseInt(opts.w, 10) || 64));
    const h = Math.max(8, Math.min(640, parseInt(opts.h, 10) || w));
    const round = !!opts.round;
    const name = crypto.createHash('sha1').update(key + '|' + w + '|' + h + '|' + (round ? 1 : 0)).digest('hex');
    const file = path.join(this.dir, name);
    try { return await fs.promises.readFile(file); } catch (e) { /* noch nicht da */ }
    const url = this.urlFor(key);
    if (!url) throw new Error('Bild nicht erlaubt');
    const data = await this._limit(() => this._make(url, w, h, round, key[0] === 'u'));
    fs.promises.writeFile(file, data).catch(() => {});
    return data;
  }

  async _limit(fn) {
    if (this.busy >= 3) await new Promise((r) => this.queue.push(r));
    this.busy++;
    try { return await fn(); } finally {
      this.busy--;
      const n = this.queue.shift();
      if (n) n();
    }
  }

  async _make(url, w, h, round, photo) {
    const r = await fetch(url, { headers: { 'User-Agent': UA } });
    if (!r.ok) throw new Error('Bild: HTTP ' + r.status);
    const len = parseInt(r.headers.get('content-length') || '0', 10);
    if (len > 25 * 1024 * 1024) throw new Error('Bild zu groß');
    const src = Buffer.from(await r.arrayBuffer());
    if (!sharp) return src;
    let img = sharp(src, { failOn: 'none', limitInputPixels: 60e6 }).rotate();
    if (round) {
      const s = Math.min(w, h);
      const mask = Buffer.from('<svg width="' + s + '" height="' + s + '"><circle cx="' + s / 2 + '" cy="' + s / 2 + '" r="' + s / 2 + '" fill="#fff"/></svg>');
      return img.resize(s, s, { fit: 'cover' }).composite([{ input: mask, blend: 'dest-in' }]).png({ compressionLevel: 9, palette: true }).toBuffer();
    }
    img = img.resize({ width: w, height: h, fit: 'inside', withoutEnlargement: true });
    if (photo) return img.flatten({ background: '#000000' }).jpeg({ quality: 72, progressive: false, mozjpeg: false }).toBuffer();
    return img.png({ compressionLevel: 9, palette: true }).toBuffer();
  }

  cleanup() {
    const limit = Date.now() - 10 * 86400 * 1000;
    fs.readdir(this.dir, (err, files) => {
      if (err) return;
      for (const f of files) {
        const p = path.join(this.dir, f);
        fs.stat(p, (e, st) => { if (!e && st.atimeMs < limit && st.mtimeMs < limit) fs.unlink(p, () => {}); });
      }
    });
  }
}

module.exports = { Media };
