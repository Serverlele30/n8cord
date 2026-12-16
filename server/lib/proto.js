'use strict';
// Verschlüsselter Kanal N8 <-> n8-discord (wie n8-msg-hub, eigene Kennung "N8D1"/"n8cord-1").
//
// Jeder Block = 4 Byte Länge (BE) + Daten.
//   Client -> Server:  "N8D1" | c_epk(32) | box_afternm(k1, nonce=0, P)
//                      k1 = box_beforenm(S_pk, c_esk), P = c_spk(32) | pair(32) | ts(8) | ver(2)
//   Server -> Client:  s_epk(32) | secretbox(k_s2c, ctr 0, "WELCOME\t<unix>\t<version>")
//   K = SHA512("n8cord-1" | X25519(e_c,e_s) | X25519(e_c,S) | X25519(c,e_s) | c_epk | s_epk)
//   k_c2s = K[0:32], k_s2c = K[32:64]; danach secretbox mit Zähler-Nonce je Richtung.
//
// Inhalt eines Blocks (nach dem Entschlüsseln), erstes Byte = Art:
//   'J' + JSON (UTF-8)                       Anfragen, Antworten, Ereignisse
//   'B' + id(4, BE) + Bytes                  Binär-Antwort (Bilder) zu Anfrage id
//   'A' + Audio-Paket (siehe voice.js)       Sprache in beide Richtungen

const net = require('net');
const crypto = require('crypto');
const nacl = require('tweetnacl');

const MAGIC = Buffer.from('N8D1');
const LABEL = Buffer.from('n8cord-1');
const MAX_FRAME = 4 << 20;

function nonce(ctr) {
  const n = Buffer.alloc(24);
  n.writeBigUInt64BE(BigInt(ctr), 16);
  return n;
}

function pairToken(word) {
  return crypto.createHash('sha512').update(String(word || '').trim().toLowerCase(), 'utf8').digest().subarray(0, 32);
}

class Session {
  constructor(kTx, kRx) { this.kTx = kTx; this.kRx = kRx; this.tx = 0; this.rx = 0; }
  seal(buf) {
    const c = nacl.secretbox(buf, nonce(this.tx++), this.kTx);
    return Buffer.from(c.buffer, c.byteOffset, c.byteLength);
  }
  open(buf) {
    const p = nacl.secretbox.open(buf, nonce(this.rx), this.kRx);
    if (!p) return null;
    this.rx++;
    return Buffer.from(p.buffer, p.byteOffset, p.byteLength);
  }
}

// Eine Verbindung zum N8
class Conn {
  constructor(server, sock) {
    this.server = server;
    this.sock = sock;
    this.buf = Buffer.alloc(0);
    this.sess = null;
    this.pk = '';
    this.closed = false;
    this.lastRx = Date.now();
    sock.setNoDelay(true);
    sock.setKeepAlive(true, 60000);
    sock.on('data', (d) => this._data(d));
    sock.on('error', () => {});
    sock.on('close', () => this._close());
  }

  _data(d) {
    this.lastRx = Date.now();
    this.buf = this.buf.length ? Buffer.concat([this.buf, d]) : d;
    while (this.buf.length >= 4) {
      const n = this.buf.readUInt32BE(0);
      if (n > MAX_FRAME) { this.close('Block zu groß'); return; }
      if (this.buf.length < 4 + n) break;
      const f = this.buf.subarray(4, 4 + n);
      this.buf = this.buf.subarray(4 + n);
      if (!this.sess) {
        if (!this._handshake(Buffer.from(f))) { this.close('Handshake abgelehnt'); return; }
      } else {
        const p = this.sess.open(f);
        if (!p) { this.close('Block nicht entschlüsselbar'); return; }
        try { this.server.onMessage(this, p); } catch (e) { this.server.log('Fehler bei Nachricht: ' + (e && e.stack || e)); }
      }
    }
  }

  _handshake(f) {
    const S = this.server;
    if (f.length < 4 + 32 + 16 + 74 || !f.subarray(0, 4).equals(MAGIC)) return false;
    const cEpk = f.subarray(4, 36);
    const k1 = nacl.box.before(cEpk, S.sk);
    // tweetnacl-js: Chiffrat = 16 Byte MAC + Daten (wie im N8 nach substr(16))
    const p = nacl.box.open.after(f.subarray(36), new Uint8Array(24), k1);
    if (!p) { S.log('Handshake nicht entschlüsselbar (falscher Server-Schlüssel in der App?)'); return false; }
    const P = Buffer.from(p);
    const cSpk = P.subarray(0, 32), pair = P.subarray(32, 64);
    const ver = P.readUInt16BE(72);
    const pkHex = cSpk.toString('hex');
    if (!S.isKnown(pkHex)) {
      if (S.pair && crypto.timingSafeEqual(pair, S.pair)) {
        S.addClient(pkHex);
        S.log('Neues Gerät gekoppelt: ' + pkHex.slice(0, 16));
      } else {
        S.log('Unbekanntes Gerät ' + pkHex.slice(0, 16) + ' (falscher Kopplungscode)');
        return false;
      }
    }
    const sEsk = crypto.randomBytes(32);
    const sEpk = Buffer.from(nacl.scalarMult.base(sEsk));
    const dh1 = nacl.scalarMult(sEsk, cEpk);
    const dh2 = nacl.scalarMult(S.sk, cEpk);
    const dh3 = nacl.scalarMult(sEsk, cSpk);
    const K = crypto.createHash('sha512').update(Buffer.concat([LABEL, dh1, dh2, dh3, cEpk, sEpk])).digest();
    this.sess = new Session(K.subarray(32, 64), K.subarray(0, 32));
    this.pk = pkHex;
    const welcome = 'WELCOME\t' + Math.floor(Date.now() / 1000) + '\t' + S.version;
    this._raw(Buffer.concat([sEpk, this.sess.seal(Buffer.from(welcome))]));
    S.log('N8 verbunden (' + pkHex.slice(0, 16) + ', App-Protokoll ' + ver + ')');
    S.onConnect(this);
    return true;
  }

  _raw(payload) {
    if (this.closed) return;
    const h = Buffer.alloc(4);
    h.writeUInt32BE(payload.length, 0);
    this.sock.write(Buffer.concat([h, payload]));
  }

  // Wie viele Bytes noch im Sendepuffer liegen (Sprache verwerfen, wenn das Netz hängt)
  backlog() { return this.sock.writableLength || 0; }

  send(buf) { if (this.sess && !this.closed) this._raw(this.sess.seal(buf)); }
  json(obj) { this.send(Buffer.concat([Buffer.from('J'), Buffer.from(JSON.stringify(obj), 'utf8')])); }
  binary(id, bytes) {
    const h = Buffer.alloc(5);
    h.write('B', 0);
    h.writeUInt32BE(id >>> 0, 1);
    this.send(Buffer.concat([h, bytes]));
  }

  close(why) {
    if (this.closed) return;
    if (why) this.server.log('Verbindung getrennt: ' + why);
    this.sock.destroy();
    this._close();
  }

  _close() {
    if (this.closed) return;
    this.closed = true;
    if (this.sess) this.server.onDisconnect(this);
  }
}

class LinkServer {
  constructor(opts) {
    this.sk = opts.sk;
    this.pk = Buffer.from(nacl.scalarMult.base(opts.sk));
    this.pair = opts.pair ? pairToken(opts.pair) : null;
    this.version = opts.version || '0';
    this.clientsFile = opts.clientsFile;
    this.log = opts.log || console.log;
    this.onMessage = () => {};
    this.onConnect = () => {};
    this.onDisconnect = () => {};
    this.known = new Set();
    try {
      for (const l of require('fs').readFileSync(this.clientsFile, 'utf8').split('\n')) if (l.trim()) this.known.add(l.trim());
    } catch (e) { /* noch keine Geräte */ }
    this.server = net.createServer((s) => new Conn(this, s));
  }
  isKnown(pk) { return this.known.has(pk); }
  addClient(pk) {
    this.known.add(pk);
    try { require('fs').writeFileSync(this.clientsFile, [...this.known].join('\n') + '\n', { mode: 0o600 }); } catch (e) { this.log('Geräteliste: ' + e.message); }
  }
  listen(host, port) {
    return new Promise((res, rej) => {
      this.server.once('error', rej);
      this.server.listen(port, host, () => res());
    });
  }
}

module.exports = { LinkServer, pairToken, Session, nonce, MAGIC, LABEL };
